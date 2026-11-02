import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toby_tv/features/auth/domain/auth_models.dart';
import 'package:toby_tv/features/messaging/application/message_controller.dart';
import 'package:toby_tv/features/messaging/domain/message_models.dart';
import 'package:toby_tv/features/social_media/domain/social_media_asset.dart';

import 'message_test_repository.dart';

void main() {
  late FakeMessageRepository repository;
  late ProviderContainer container;

  setUp(() {
    repository = FakeMessageRepository();
    container = ProviderContainer(
      overrides: [
        messagingOwnerProvider.overrideWithValue('owner-a'),
        messageRepositoryProvider.overrideWithValue(repository),
      ],
    );
  });

  tearDown(() => container.dispose());

  test(
    'initial realtime connection performs one deduplicated unread reconciliation',
    () async {
      final unreadGate = Completer<int>();
      repository.unreadGate = unreadGate;
      container.listen(messageRealtimeProvider, (_, _) {});
      await Future<void>.delayed(Duration.zero);

      expect(repository.unreadCalls, 1);
      final realtime = container.read(messageRealtimeProvider.notifier);
      final first = realtime.reconcile();
      final second = realtime.reconcile();
      expect(repository.unreadCalls, 1);

      unreadGate.complete(4);
      await Future.wait([first, second]);
      expect(container.read(messageRealtimeProvider).totalUnreadCount, 4);
    },
  );

  test(
    'conversation list loads lazily and overlapping pages deduplicate',
    () async {
      repository.onConversations = (cursor) async => cursor == null
          ? ConversationPage(
              items: [
                ConversationSummary(
                  id: 'conversation-b',
                  peer: peer(),
                  latestMessage: message('m1'),
                  updatedAt: DateTime.utc(2026, 9, 4),
                ),
              ],
              nextCursor: 'next',
            )
          : ConversationPage(
              items: [
                ConversationSummary(
                  id: 'conversation-b',
                  peer: peer(),
                  latestMessage: message('m1'),
                  updatedAt: DateTime.utc(2026, 9, 4),
                ),
                ConversationSummary(
                  id: 'conversation-c',
                  peer: peer('peer-c'),
                  latestMessage: message('m2'),
                  updatedAt: DateTime.utc(2026, 9, 3),
                ),
              ],
            );
      container.listen(messagesProvider, (_, _) {});
      expect(repository.conversationCalls, 0);
      final controller = container.read(messagesProvider.notifier);
      await controller.refresh();
      await Future.wait([controller.loadMore(), controller.loadMore()]);
      expect(repository.conversationCalls, 2);
      expect(container.read(messagesProvider).items, hasLength(2));
    },
  );

  test(
    'history retains loaded messages while older page loads and deduplicates',
    () async {
      final gate = Completer<MessageHistoryPage>();
      repository.onHistory = (id, cursor) async => cursor == null
          ? MessageHistoryPage(
              peer: peer(id),
              canSend: true,
              items: [message('new')],
              nextCursor: 'older',
            )
          : gate.future;
      final provider = privateConversationProvider('peer-b');
      container.listen(provider, (_, _) {});
      final controller = container.read(provider.notifier);
      await controller.refresh();
      final loading = controller.loadOlder();
      await Future<void>.delayed(Duration.zero);
      expect(container.read(provider).items.map((item) => item.id), ['new']);
      gate.complete(
        MessageHistoryPage(
          peer: peer(),
          canSend: true,
          items: [message('new'), message('old')],
        ),
      );
      await loading;
      expect(container.read(provider).items.map((item) => item.id), [
        'new',
        'old',
      ]);
    },
  );

  test(
    'one send is confirmed once and rapid duplicate taps share one request',
    () async {
      final gate = Completer<PrivateTextMessage>();
      repository.onSend = (_, _, _) => gate.future;
      final provider = privateConversationProvider('peer-b');
      container.listen(provider, (_, _) {});
      final controller = container.read(provider.notifier);
      await controller.refresh();
      final first = controller.send('Hello');
      final second = controller.send('Hello');
      expect(repository.sendCalls, 1);
      expect(container.read(provider).sending, true);
      final pending = container.read(provider).items.single;
      expect(pending.body, 'Hello');
      expect(pending.deliveryState, PrivateMessageDeliveryState.pending);
      expect(pending.id, startsWith('local-'));
      gate.complete(message('confirmed', body: 'Hello', isMine: true));
      expect((await first)!.id, 'confirmed');
      expect((await second)!.id, 'confirmed');
      expect(container.read(provider).items, hasLength(1));
    },
  );

  test(
    'failed send preserves idempotency operation for retry and loaded history',
    () async {
      var fail = true;
      repository.onSend = (_, _, body) async {
        if (fail) throw StateError('offline');
        return message('confirmed', body: body, isMine: true);
      };
      final provider = privateConversationProvider('peer-b');
      container.listen(provider, (_, _) {});
      final controller = container.read(provider.notifier);
      repository.onHistory = (id, _) async => MessageHistoryPage(
        peer: peer(id),
        canSend: true,
        items: [message('existing')],
      );
      await controller.refresh();
      expect(await controller.send('Retry me'), isNull);
      final operation = repository.operations.single;
      expect(container.read(provider).items, hasLength(2));
      expect(
        container.read(provider).items.first.deliveryState,
        PrivateMessageDeliveryState.failed,
      );
      fail = false;
      expect((await controller.send('Retry me'))!.id, 'confirmed');
      expect(repository.operations.last, operation);
    },
  );

  test(
    'media send deduplicates rapid taps and preserves its operation for retry',
    () async {
      final asset = _gif('gif-retry');
      var fail = true;
      repository.onSendMedia = (_, _, media) async {
        if (fail) throw StateError('offline');
        return message(
          'confirmed-gif',
          body: '',
          type: PrivateMessageType.gif,
          media: media,
          isMine: true,
        );
      };
      final provider = privateConversationProvider('peer-b');
      container.listen(provider, (_, _) {});
      final controller = container.read(provider.notifier);
      await controller.refresh();
      expect(await controller.sendMedia(asset), isNull);
      final operation = repository.operations.single;
      fail = false;
      final first = controller.sendMedia(asset);
      final second = controller.sendMedia(asset);
      expect((await first)?.id, 'confirmed-gif');
      expect((await second)?.id, 'confirmed-gif');
      expect(repository.operations.last, operation);
      expect(container.read(provider).items, hasLength(1));
    },
  );

  test(
    'approved IMAGE finalization deduplicates and reuses its operation on retry',
    () async {
      var fail = true;
      repository.onSendImage = (_, _, uploadId) async {
        if (fail) throw StateError('offline');
        return message(
          'confirmed-image',
          body: '',
          type: PrivateMessageType.image,
          image: PrivateMessageImageAsset(
            uploadId: uploadId,
            previewRef: 'https://cdn.example.test/photo.png?v=1',
            mediaRef: 'https://cdn.example.test/photo.png?v=1',
            width: 1200,
            height: 900,
          ),
          isMine: true,
        );
      };
      final provider = privateConversationProvider('peer-b');
      container.listen(provider, (_, _) {});
      final controller = container.read(provider.notifier);
      await controller.refresh();
      expect(await controller.sendImage('upload-1'), isNull);
      final operation = repository.operations.single;
      fail = false;
      final first = controller.sendImage('upload-1');
      final second = controller.sendImage('upload-1');
      expect((await first)?.type, PrivateMessageType.image);
      expect((await second)?.id, 'confirmed-image');
      expect(repository.operations.last, operation);
      expect(container.read(provider).items, hasLength(1));
    },
  );

  test('permission failure disables sending without erasing history', () async {
    repository.onHistory = (id, _) async => MessageHistoryPage(
      peer: peer(id),
      canSend: true,
      items: [message('existing')],
    );
    repository.onSend = (_, _, _) async => throw const AuthApiException(
      code: 'MESSAGING_UNAVAILABLE',
      message: 'Unavailable',
      statusCode: 403,
    );
    final provider = privateConversationProvider('peer-b');
    container.listen(provider, (_, _) {});
    final controller = container.read(provider.notifier);
    await controller.refresh();
    await controller.send('Hello');
    final state = container.read(provider);
    expect(state.canSend, false);
    expect(state.items, hasLength(2));
    expect(state.items.any((message) => message.id == 'existing'), isTrue);
    expect(
      state.items
          .singleWhere((message) => message.id.startsWith('local-'))
          .deliveryState,
      PrivateMessageDeliveryState.failed,
    );
  });

  test(
    'account switch clears state and stale completion cannot cross identity',
    () async {
      final gate = Completer<MessageHistoryPage>();
      repository.onHistory = (_, _) => gate.future;
      final provider = privateConversationProvider('peer-b');
      container.listen(provider, (_, _) {});
      final pending = container.read(provider.notifier).refresh();
      container.updateOverrides([
        messagingOwnerProvider.overrideWithValue('owner-b'),
        messageRepositoryProvider.overrideWithValue(repository),
      ]);
      expect(container.read(provider).items, isEmpty);
      gate.complete(
        MessageHistoryPage(
          peer: peer(),
          canSend: true,
          items: [message('old-account')],
        ),
      );
      await pending;
      expect(container.read(provider).items, isEmpty);
    },
  );

  test(
    'realtime event updates closed conversation unread state once',
    () async {
      repository.onConversations = (_) async => ConversationPage(
        items: [
          ConversationSummary(
            id: 'conversation-peer-b',
            peer: peer(),
            latestMessage: message('old'),
            updatedAt: DateTime.utc(2026, 9, 4, 12),
          ),
        ],
      );
      container.listen(messageRealtimeProvider, (_, _) {});
      container.listen(messagesProvider, (_, _) {});
      await container.read(messagesProvider.notifier).refresh();
      await Future<void>.delayed(Duration.zero);
      repository.realtime.add(
        realtimeEvent(
          'new',
          createdAt: DateTime.utc(2026, 9, 4, 12, 1),
          unread: 1,
        ),
      );
      await Future<void>.delayed(Duration.zero);
      final state = container.read(messagesProvider);
      expect(state.items.single.latestMessage.id, 'new');
      expect(state.items.single.unreadCount, 1);
      expect(container.read(messageRealtimeProvider).totalUnreadCount, 1);
      expect(repository.deliveryCalls, 1);
    },
  );

  test(
    'duplicate and out-of-order realtime events preserve one ordered bubble',
    () async {
      final provider = privateConversationProvider('peer-b');
      container.listen(messageRealtimeProvider, (_, _) {});
      container.listen(provider, (_, _) {});
      await container.read(provider.notifier).refresh();
      await Future<void>.delayed(Duration.zero);
      repository.realtime.add(
        realtimeEvent('new', createdAt: DateTime.utc(2026, 9, 4, 12, 2)),
      );
      repository.realtime.add(
        realtimeEvent('new', createdAt: DateTime.utc(2026, 9, 4, 12, 2)),
      );
      repository.realtime.add(
        realtimeEvent('old', createdAt: DateTime.utc(2026, 9, 4, 12, 1)),
      );
      await Future<void>.delayed(Duration.zero);
      expect(container.read(provider).items.map((item) => item.id), [
        'new',
        'old',
      ]);
      expect(repository.readCalls, greaterThanOrEqualTo(1));
    },
  );

  test(
    'account switch ignores an event queued for the previous owner',
    () async {
      container.listen(messageRealtimeProvider, (_, _) {});
      await Future<void>.delayed(Duration.zero);
      final nextRepository = FakeMessageRepository();
      container.updateOverrides([
        messagingOwnerProvider.overrideWithValue('owner-b'),
        messageRepositoryProvider.overrideWithValue(nextRepository),
      ]);
      repository.realtime.add(realtimeEvent('old-owner'));
      await Future<void>.delayed(Duration.zero);
      expect(container.read(messageRealtimeProvider).event, isNull);
      expect(container.read(messageRealtimeProvider).totalUnreadCount, 0);
    },
  );

  test(
    'reconnect triggers bounded authoritative list reconciliation',
    () async {
      container.listen(messageRealtimeProvider, (_, _) {});
      container.listen(messagesProvider, (_, _) {});
      await Future<void>.delayed(Duration.zero);
      final before = repository.conversationCalls;
      final realtime = container.read(messageRealtimeProvider.notifier);
      realtime.pause();
      realtime.resume();
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);
      expect(repository.conversationCalls, greaterThan(before));
    },
  );

  test(
    'HTTP list reconciliation acknowledges the newest synchronized incoming message',
    () async {
      final incoming = message(
        'latest-incoming',
        createdAt: DateTime.utc(2026, 9, 4, 12, 3),
      );
      repository.onConversations = (_) async => ConversationPage(
        items: [
          ConversationSummary(
            id: 'conversation-peer-b',
            peer: peer(),
            latestMessage: incoming,
            updatedAt: incoming.createdAt,
            unreadCount: 1,
            deliveryCandidateMessageId: incoming.id,
          ),
        ],
      );
      container.listen(messageRealtimeProvider, (_, _) {});
      container.listen(messagesProvider, (_, _) {});
      await container.read(messagesProvider.notifier).refresh();
      await Future<void>.delayed(Duration.zero);
      expect(repository.deliveryCalls, 1);
      expect(repository.readCalls, 0);
    },
  );

  test('history and realtime receipt cursors merge monotonically', () async {
    final m1 = message(
      'm1',
      isMine: true,
      createdAt: DateTime.utc(2026, 9, 4, 12, 1),
    );
    final m2 = message(
      'm2',
      isMine: true,
      createdAt: DateTime.utc(2026, 9, 4, 12, 2),
    );
    final m3 = message(
      'm3',
      isMine: true,
      createdAt: DateTime.utc(2026, 9, 4, 12, 3),
    );
    repository.onHistory = (id, _) async => MessageHistoryPage(
      peer: peer(id),
      canSend: true,
      items: [m3, m2, m1],
      receipt: ConversationReceiptState(
        deliveredThrough: receiptCursor(m2),
        readThrough: receiptCursor(m1),
      ),
    );
    final provider = privateConversationProvider('peer-b');
    container.listen(messageRealtimeProvider, (_, _) {});
    container.listen(provider, (_, _) {});
    await container.read(provider.notifier).refresh();
    var receipt = container.read(provider).peerReceipt;
    expect(receipt.statusFor(m1), PrivateMessageReceiptStatus.read);
    expect(receipt.statusFor(m2), PrivateMessageReceiptStatus.delivered);
    expect(receipt.statusFor(m3), PrivateMessageReceiptStatus.sent);

    await Future<void>.delayed(Duration.zero);
    repository.realtime.add(
      receiptEvent(
        ConversationReceiptState(
          deliveredThrough: receiptCursor(m3),
          readThrough: receiptCursor(m3),
        ),
      ),
    );
    await Future<void>.delayed(Duration.zero);
    repository.realtime.add(
      receiptEvent(
        ConversationReceiptState(
          deliveredThrough: receiptCursor(m1),
          readThrough: receiptCursor(m1),
        ),
      ),
    );
    await Future<void>.delayed(Duration.zero);
    receipt = container.read(provider).peerReceipt;
    expect(receipt.statusFor(m3), PrivateMessageReceiptStatus.read);
  });

  test('account switch ignores a stale receipt event', () async {
    final provider = privateConversationProvider('peer-b');
    container.listen(messageRealtimeProvider, (_, _) {});
    container.listen(provider, (_, _) {});
    await container.read(provider.notifier).refresh();
    await Future<void>.delayed(Duration.zero);
    final nextRepository = FakeMessageRepository();
    container.updateOverrides([
      messagingOwnerProvider.overrideWithValue('owner-b'),
      messageRepositoryProvider.overrideWithValue(nextRepository),
    ]);
    repository.realtime.add(
      receiptEvent(
        ConversationReceiptState(
          readThrough: receiptCursor(message('old-owner', isMine: true)),
        ),
      ),
    );
    await Future<void>.delayed(Duration.zero);
    expect(container.read(provider).peerReceipt.readThrough, isNull);
  });

  test(
    'realtime edit reaction and delete events merge only the matching message',
    () async {
      final original = message('action-target', body: 'Before');
      final untouched = message('untouched', body: 'Keep');
      repository.onHistory = (id, _) async => MessageHistoryPage(
        peer: peer(id),
        canSend: true,
        items: [original, untouched],
      );
      final provider = privateConversationProvider('peer-b');
      container.listen(messageRealtimeProvider, (_, _) {});
      container.listen(provider, (_, _) {});
      await container.read(provider.notifier).refresh();
      await Future<void>.delayed(Duration.zero);

      repository.realtime.add(
        mutationEvent(
          MessageRealtimeEventType.messageUpdated,
          message: original.copyWith(
            body: 'After',
            editedAt: DateTime.utc(2026, 9, 4, 12, 1),
          ),
        ),
      );
      await Future<void>.delayed(Duration.zero);
      expect(container.read(provider).items.first.body, 'After');

      repository.realtime.add(
        mutationEvent(
          MessageRealtimeEventType.reactionUpdated,
          reactions: const [
            PrivateMessageReactionSummary(
              reaction: '👍',
              count: 2,
              reactedByViewer: false,
            ),
          ],
        ),
      );
      await Future<void>.delayed(Duration.zero);
      expect(container.read(provider).items.first.reactions.single.count, 2);

      repository.realtime.add(
        mutationEvent(
          MessageRealtimeEventType.messageDeleted,
          message: original.copyWith(body: '', deletedForEveryone: true),
        ),
      );
      await Future<void>.delayed(Duration.zero);
      final state = container.read(provider);
      expect(state.items.first.deletedForEveryone, true);
      expect(state.items.last.body, 'Keep');
    },
  );

  test(
    'forward retry reuses its idempotency operation and rapid taps deduplicate',
    () async {
      var fail = true;
      repository.onHistory = (id, _) async => MessageHistoryPage(
        peer: peer(id),
        canSend: true,
        items: [message('forward-source')],
      );
      repository.onForward = (messageId, recipient, operation) async {
        if (fail) throw StateError('response lost');
        return message(messageId).copyWith(forwarded: true);
      };
      final provider = privateConversationProvider('peer-b');
      container.listen(provider, (_, _) {});
      final controller = container.read(provider.notifier);
      await controller.refresh();
      expect(await controller.forward('forward-source', 'peer-c'), false);
      final operation = repository.forwardOperations.single;
      fail = false;
      final first = controller.forward('forward-source', 'peer-c');
      final second = controller.forward('forward-source', 'peer-c');
      expect(await first, true);
      expect(await second, true);
      expect(repository.forwardOperations, [operation, operation]);
    },
  );
}

MessageRealtimeEvent realtimeEvent(
  String id, {
  DateTime? createdAt,
  int unread = 1,
}) => MessageRealtimeEvent(
  conversationId: 'conversation-peer-b',
  peer: peer(),
  message: message(id, createdAt: createdAt),
  conversationUnreadCount: unread,
  totalUnreadCount: unread,
  notification: {
    'id': 'notification-$id',
    'type': 'MESSAGE_RECEIVED',
    'title': 'New message',
    'body': 'sent you a message.',
    'read': false,
    'createdAt': (createdAt ?? DateTime.utc(2026, 9, 4, 12)).toIso8601String(),
    'actor': {
      'publicProfileId': 'peer-b',
      'displayName': 'Bola',
      'avatarRef': null,
    },
    'action': {'kind': 'PRIVATE_CONVERSATION', 'publicProfileId': 'peer-b'},
  },
);

MessageRealtimeEvent receiptEvent(ConversationReceiptState receipt) =>
    MessageRealtimeEvent(
      type: MessageRealtimeEventType.receiptUpdated,
      conversationId: 'conversation-peer-b',
      peer: peer(),
      receipt: receipt,
    );

MessageRealtimeEvent mutationEvent(
  MessageRealtimeEventType type, {
  PrivateTextMessage? message,
  List<PrivateMessageReactionSummary> reactions = const [],
}) => MessageRealtimeEvent(
  type: type,
  conversationId: 'conversation-peer-b',
  peer: peer(),
  messageId: 'action-target',
  message: message,
  reactions: reactions,
);

MessageReceiptCursor receiptCursor(PrivateTextMessage message) =>
    MessageReceiptCursor(
      messageId: message.id,
      messageCreatedAt: message.createdAt,
      acknowledgedAt: DateTime.utc(2026, 9, 4, 13),
    );

SocialMediaAsset _gif(String id) => SocialMediaAsset(
  type: SocialMediaAssetType.gif,
  source: SocialMediaSource.tenor,
  mediaId: id,
  previewRef: 'https://invalid.example.test/$id-preview.gif',
  mediaRef: 'https://invalid.example.test/$id.gif',
  width: 320,
  height: 180,
  altText: 'Reaction GIF',
);
