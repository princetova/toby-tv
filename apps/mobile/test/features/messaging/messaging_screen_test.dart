import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toby_tv/app/theme/app_theme.dart';
import 'package:toby_tv/features/auth/domain/auth_models.dart';
import 'package:toby_tv/features/chat_requests/application/chat_request_controller.dart';
import 'package:toby_tv/features/chat_requests/domain/chat_request_models.dart';
import 'package:toby_tv/features/chat_requests/presentation/chat_relationship_actions.dart';
import 'package:toby_tv/features/messaging/application/message_controller.dart';
import 'package:toby_tv/features/messaging/data/message_image_download.dart';
import 'package:toby_tv/features/messaging/data/message_image_upload.dart';
import 'package:toby_tv/features/messaging/domain/message_models.dart';
import 'package:toby_tv/features/messaging/presentation/messages_screen.dart';
import 'package:toby_tv/features/messaging/presentation/private_conversation_screen.dart';
import 'package:toby_tv/features/profile/presentation/more_sheet.dart';
import 'package:toby_tv/features/social_media/application/social_media_picker_controller.dart';
import 'package:toby_tv/features/social_media/data/social_media_repository.dart';
import 'package:toby_tv/features/social_media/domain/social_media_asset.dart';

import '../chat_requests/chat_request_test_repository.dart';
import 'message_test_repository.dart';

void main() {
  testWidgets(
    'three rapid sends publish locally before any API acknowledgement',
    (tester) async {
      final gates = <Completer<PrivateTextMessage>>[];
      final repository = FakeMessageRepository()
        ..onSend = (_, operation, body) {
          final gate = Completer<PrivateTextMessage>();
          gates.add(gate);
          return gate.future;
        };
      await _pumpConversation(tester, repository);
      final composer = find.byKey(const ValueKey('message-composer'));
      for (var index = 0; index < 3; index++) {
        await tester.enterText(composer, 'Rapid $index');
        await tester.pump();
        final send = find.byKey(const ValueKey('send-message'));
        expect(tester.widget<IconButton>(send).onPressed, isNotNull);
        await tester.tap(send);
        await tester.pump(const Duration(milliseconds: 16));
        expect(tester.widget<TextField>(composer).controller!.text, isEmpty);
        expect(find.text('Rapid $index').hitTestable(), findsOneWidget);
        expect(tester.widget<TextField>(composer).focusNode!.hasFocus, isTrue);
      }
      expect(repository.sendCalls, 3);
      await tester.enterText(composer, 'Keep this draft');
      // Network replies may arrive out of order; each replaces only its bubble.
      for (final index in [2, 0, 1]) {
        gates[index].complete(
          message('rapid-$index', body: 'Rapid $index', isMine: true),
        );
        await tester.pump(const Duration(milliseconds: 16));
      }
      await tester.pumpAndSettle();
      for (var index = 0; index < 3; index++) {
        expect(find.text('Rapid $index'), findsOneWidget);
      }
      expect(
        tester.widget<TextField>(composer).controller!.text,
        'Keep this draft',
      );
      expect(repository.historyCalls, 1);
    },
  );

  testWidgets('failed acknowledgement does not lock the next draft', (
    tester,
  ) async {
    final repository = FakeMessageRepository()
      ..onSend = (_, _, _) async => throw StateError('offline');
    await _pumpConversation(tester, repository);
    final composer = find.byKey(const ValueKey('message-composer'));
    await tester.enterText(composer, 'Try this');
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('send-message')));
    await tester.pumpAndSettle();
    await tester.enterText(composer, 'Still typing');
    expect(tester.widget<TextField>(composer).controller!.text, 'Still typing');
    expect(tester.widget<TextField>(composer).enabled, isTrue);
  });

  testWidgets(
    'composer accepts the next draft while acknowledgement is pending',
    (tester) async {
      final gates = <Completer<PrivateTextMessage>>[];
      final repository = FakeMessageRepository()
        ..onSend = (_, operation, body) {
          final gate = Completer<PrivateTextMessage>();
          gates.add(gate);
          return gate.future;
        };
      await _pumpConversation(tester, repository);
      final composer = find.byKey(const ValueKey('message-composer'));
      final field = tester.widget<TextField>(composer);
      for (var index = 0; index < 3; index++) {
        await tester.enterText(composer, 'Message $index');
        await tester.pump();
        await tester.tap(find.byKey(const ValueKey('send-message')));
        await tester.pump(const Duration(milliseconds: 16));
        expect(find.text('Message $index'), findsOneWidget);
        expect(tester.widget<TextField>(composer).enabled, isTrue);
        expect(
          tester.widget<TextField>(composer).controller,
          same(field.controller),
        );
        expect(
          tester.widget<TextField>(composer).focusNode,
          same(field.focusNode),
        );
        await tester.enterText(composer, 'Next draft $index');
        gates[index].complete(
          message('ack-$index', body: 'Message $index', isMine: true),
        );
        await tester.pumpAndSettle();
        expect(field.controller!.text, 'Next draft $index');
      }
      expect(repository.sendCalls, 3);
      expect(repository.operations.toSet().length, 3);
      expect(find.byType(PrivateConversationScreen), findsOneWidget);
    },
  );

  testWidgets(
    'connected profile shows Message and opens canonical conversation',
    (tester) async {
      final chat = FakeChatRequests()
        ..onRelationship = (id) async =>
            relation(id, RelationshipKind.connected);
      final messages = FakeMessageRepository();
      await tester.pumpWidget(
        _scope(
          messages,
          MaterialApp(
            theme: AppTheme.dark,
            home: Scaffold(
              body: ChatRelationshipActions(publicProfileId: 'peer-b'),
            ),
          ),
          chat: chat,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Connected'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('open-private-message')),
        findsOneWidget,
      );
      await tester.tap(find.text('Message'));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('private-message-history')),
        findsOneWidget,
      );
      expect(messages.historyCalls, 1);
    },
  );

  testWidgets(
    'non-connected and restricted profiles expose no Message action',
    (tester) async {
      for (final kind in [RelationshipKind.none, RelationshipKind.restricted]) {
        final chat = FakeChatRequests()
          ..onRelationship = (id) async => relation(id, kind);
        await tester.pumpWidget(
          _scope(
            FakeMessageRepository(),
            MaterialApp(
              theme: AppTheme.dark,
              home: Scaffold(
                body: ChatRelationshipActions(publicProfileId: 'peer-b'),
              ),
            ),
            chat: chat,
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Message'), findsNothing);
      }
    },
  );

  testWidgets('conversation list renders and opens one conversation', (
    tester,
  ) async {
    final repository = FakeMessageRepository()
      ..onConversations = (_) async => ConversationPage(
        items: [
          ConversationSummary(
            id: 'conversation-b',
            peer: peer(),
            latestMessage: message('latest', body: 'Movie night?'),
            updatedAt: DateTime.utc(2026, 9, 4, 12),
          ),
        ],
      );
    await tester.pumpWidget(
      _scope(
        repository,
        MaterialApp(theme: AppTheme.dark, home: const MessagesScreen()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Bola'), findsOneWidget);
    expect(find.text('Movie night?'), findsOneWidget);
    await tester.tap(find.text('Bola'));
    await tester.pumpAndSettle();
    expect(repository.historyCalls, 1);
  });

  testWidgets('conversation refresh retains existing rows while loading', (
    tester,
  ) async {
    final refresh = Completer<ConversationPage>();
    var requests = 0;
    final repository = FakeMessageRepository()
      ..onConversations = (_) {
        requests++;
        if (requests > 1) return refresh.future;
        return Future.value(
          ConversationPage(
            items: [
              ConversationSummary(
                id: 'conversation-b',
                peer: peer(),
                latestMessage: message('latest', body: 'Movie night?'),
                updatedAt: DateTime.utc(2026, 9, 4, 12),
              ),
            ],
          ),
        );
      };
    await tester.pumpWidget(
      _scope(
        repository,
        MaterialApp(theme: AppTheme.dark, home: const MessagesScreen()),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Refresh messages'));
    await tester.pump();
    expect(find.text('Movie night?'), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsOneWidget);

    refresh.complete(
      ConversationPage(
        items: [
          ConversationSummary(
            id: 'conversation-b',
            peer: peer(),
            latestMessage: message('newest', body: 'Still on?'),
            updatedAt: DateTime.utc(2026, 9, 4, 12, 1),
          ),
        ],
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Still on?'), findsOneWidget);
    expect(requests, 2);
  });

  testWidgets('rapid conversation taps push only one thread', (tester) async {
    final repository = FakeMessageRepository()
      ..onConversations = (_) async => ConversationPage(
        items: [
          ConversationSummary(
            id: 'conversation-b',
            peer: peer(),
            latestMessage: message('latest'),
            updatedAt: DateTime.utc(2026, 9, 4, 12),
          ),
        ],
      );
    await tester.pumpWidget(
      _scope(
        repository,
        MaterialApp(theme: AppTheme.dark, home: const MessagesScreen()),
      ),
    );
    await tester.pumpAndSettle();

    final row = find.byKey(const ValueKey('conversation-b'));
    final tile = tester.widget<ListTile>(
      find.descendant(of: row, matching: find.byType(ListTile)),
    );
    tile.onTap!();
    tile.onTap!();
    await tester.pumpAndSettle();

    expect(find.byType(PrivateConversationScreen), findsOneWidget);
    expect(repository.historyCalls, 1);
  });

  testWidgets('conversation list lazily builds off-screen rows', (
    tester,
  ) async {
    final repository = FakeMessageRepository()
      ..onConversations = (_) async => ConversationPage(
        items: List.generate(
          80,
          (index) => ConversationSummary(
            id: 'conversation-$index',
            peer: MessagePeer(
              publicProfileId: 'peer-$index',
              displayName: 'Viewer $index',
            ),
            latestMessage: message(
              'latest-$index',
              body: 'Message $index',
              createdAt: DateTime.utc(
                2026,
                9,
                4,
                12,
              ).add(Duration(minutes: index)),
            ),
            updatedAt: DateTime.utc(
              2026,
              9,
              4,
              12,
            ).add(Duration(minutes: index)),
          ),
        ),
      );
    await tester.pumpWidget(
      _scope(
        repository,
        MaterialApp(theme: AppTheme.dark, home: const MessagesScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('conversation-0')), findsOneWidget);
    expect(find.byKey(const ValueKey('conversation-79')), findsNothing);
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('conversation-79')),
      500,
      scrollable: find
          .descendant(
            of: find.byKey(const ValueKey('messages-list')),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    expect(find.byKey(const ValueKey('conversation-79')), findsOneWidget);
  });

  testWidgets('confirmed Send appears once and clears draft', (tester) async {
    final repository = FakeMessageRepository();
    await _pumpConversation(tester, repository);
    await tester.enterText(
      find.byKey(const ValueKey('message-composer')),
      'Hello Bola',
    );
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('send-message')));
    await tester.pumpAndSettle();
    expect(find.text('Hello Bola'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('message-receipt-message-1')),
      findsOneWidget,
    );
    expect(
      tester
          .widget<TextField>(find.byKey(const ValueKey('message-composer')))
          .controller!
          .text,
      isEmpty,
    );
    expect(repository.sendCalls, 1);
  });

  testWidgets(
    'message media action reuses picker and sends one confirmed GIF',
    (tester) async {
      final repository = FakeMessageRepository();
      final socialMedia = _MessagingSocialMediaRepository(
        gifs: SocialMediaPage(items: [_gif('chat-gif')]),
      );
      await _pumpConversation(tester, repository, socialMedia: socialMedia);
      await tester.tap(find.byKey(const ValueKey('message-media-picker')));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('choose-message-gif-sticker')),
      );
      await tester.pumpAndSettle();
      expect(find.text('Choose media'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('social-media-chat-gif')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('selected-message-media-chat-gif')),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const ValueKey('send-message')));
      await tester.pumpAndSettle();
      expect(repository.sentMedia.single.mediaId, 'chat-gif');
      expect(
        find.byKey(const ValueKey('private-message-media-message-1')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('selected-message-media-chat-gif')),
        findsNothing,
      );
    },
  );

  testWidgets('shared picker sends one TOBY TV Sticker message', (
    tester,
  ) async {
    final repository = FakeMessageRepository();
    final socialMedia = _MessagingSocialMediaRepository(
      packs: const SocialMediaPage(
        items: [
          StickerPack(id: 'movie-night', name: 'Movie Night', stickerCount: 1),
        ],
      ),
      stickerItems: SocialMediaPage(items: [_sticker('peak')]),
    );
    await _pumpConversation(tester, repository, socialMedia: socialMedia);
    await tester.tap(find.byKey(const ValueKey('message-media-picker')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('choose-message-gif-sticker')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Stickers'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('social-media-peak')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('send-message')));
    await tester.pumpAndSettle();
    expect(repository.sentMedia.single.type, SocialMediaAssetType.sticker);
    expect(
      find.byKey(const ValueKey('private-message-media-message-1')),
      findsOneWidget,
    );
  });

  testWidgets('failed media send retains selected media for retry', (
    tester,
  ) async {
    final repository = FakeMessageRepository()
      ..onSendMedia = (_, _, _) async => throw StateError('offline');
    final socialMedia = _MessagingSocialMediaRepository(
      gifs: SocialMediaPage(items: [_gif('retry-gif')]),
    );
    await _pumpConversation(tester, repository, socialMedia: socialMedia);
    await tester.tap(find.byKey(const ValueKey('message-media-picker')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('choose-message-gif-sticker')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('social-media-retry-gif')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('send-message')));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('selected-message-media-retry-gif')),
      findsOneWidget,
    );
    expect(find.textContaining('Message not sent'), findsOneWidget);
  });

  testWidgets('media history and list preview stay bounded and URL-free', (
    tester,
  ) async {
    final gifMessage = message(
      'history-gif',
      body: '',
      type: PrivateMessageType.gif,
      media: _gif('history'),
      createdAt: DateTime.utc(2026, 9, 4, 12),
    );
    final repository = FakeMessageRepository()
      ..onConversations = (_) async => ConversationPage(
        items: [
          ConversationSummary(
            id: 'conversation-b',
            peer: peer(),
            latestMessage: gifMessage,
            updatedAt: gifMessage.createdAt,
          ),
        ],
      );
    await tester.pumpWidget(
      _scope(
        repository,
        MaterialApp(theme: AppTheme.dark, home: const MessagesScreen()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('GIF'), findsOneWidget);
    expect(find.textContaining('invalid.example.test'), findsNothing);
  });

  testWidgets('media bubbles retain Sent Delivered Read receipt semantics', (
    tester,
  ) async {
    final ownGif = message(
      'own-gif',
      body: '',
      type: PrivateMessageType.gif,
      media: _gif('receipt-gif'),
      isMine: true,
      createdAt: DateTime.utc(2026, 9, 4, 12, 6),
    );
    final repository = FakeMessageRepository()
      ..onHistory = (id, _) async => MessageHistoryPage(
        peer: peer(id),
        canSend: true,
        items: [ownGif],
        receipt: ConversationReceiptState(
          deliveredThrough: _receiptCursor(ownGif),
        ),
      );
    await _pumpConversation(tester, repository);
    expect(
      find.byKey(const ValueKey('private-message-media-own-gif')),
      findsOneWidget,
    );
    expect(find.text('Delivered'), findsOneWidget);
    repository.realtime.add(
      MessageRealtimeEvent(
        type: MessageRealtimeEventType.receiptUpdated,
        conversationId: 'conversation-peer-b',
        peer: peer(),
        receipt: ConversationReceiptState(
          deliveredThrough: _receiptCursor(ownGif),
          readThrough: _receiptCursor(ownGif),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
    expect(find.text('Read'), findsOneWidget);
  });

  testWidgets('duplicate realtime media events render one message bubble', (
    tester,
  ) async {
    final repository = FakeMessageRepository();
    await _pumpConversation(tester, repository);
    final incoming = message(
      'realtime-gif',
      body: '',
      type: PrivateMessageType.gif,
      media: _gif('realtime'),
      createdAt: DateTime.utc(2026, 9, 4, 12, 5),
    );
    final event = MessageRealtimeEvent(
      conversationId: 'conversation-peer-b',
      peer: peer(),
      message: incoming,
      conversationUnreadCount: 1,
      totalUnreadCount: 1,
    );
    repository.realtime.add(event);
    repository.realtime.add(event);
    await tester.pump();
    await tester.pump();
    expect(
      find.byKey(const ValueKey('private-message-media-realtime-gif')),
      findsOneWidget,
    );
  });

  testWidgets(
    'own message bubbles derive Sent Delivered and Read from cursors',
    (tester) async {
      final m1 = message(
        'm1',
        body: 'First',
        isMine: true,
        createdAt: DateTime.utc(2026, 9, 4, 12, 1),
      );
      final m2 = message(
        'm2',
        body: 'Second',
        isMine: true,
        createdAt: DateTime.utc(2026, 9, 4, 12, 2),
      );
      final m3 = message(
        'm3',
        body: 'Third',
        isMine: true,
        createdAt: DateTime.utc(2026, 9, 4, 12, 3),
      );
      final repository = FakeMessageRepository()
        ..onHistory = (id, _) async => MessageHistoryPage(
          peer: peer(id),
          canSend: true,
          items: [m3, m2, m1],
          receipt: ConversationReceiptState(
            deliveredThrough: _receiptCursor(m2),
            readThrough: _receiptCursor(m1),
          ),
        );
      await _pumpConversation(tester, repository);
      expect(find.text('Sent'), findsOneWidget);
      expect(find.text('Delivered'), findsOneWidget);
      expect(find.text('Read'), findsOneWidget);
    },
  );

  testWidgets(
    'visible conversation reads realtime arrival without a separate delivery ack',
    (tester) async {
      final repository = FakeMessageRepository();
      await tester.pumpWidget(
        _scope(
          repository,
          MaterialApp(
            theme: AppTheme.dark,
            home: const PrivateConversationScreen(publicProfileId: 'peer-b'),
          ),
        ),
      );
      await tester.pump();
      await tester.pump();
      repository.realtime.add(
        MessageRealtimeEvent(
          conversationId: 'conversation-peer-b',
          peer: peer(),
          message: message(
            'incoming',
            body: 'Visible now',
            createdAt: DateTime.utc(2026, 9, 4, 12, 4),
          ),
          conversationUnreadCount: 1,
          totalUnreadCount: 1,
          notification: const {
            'id': 'notification-incoming',
            'type': 'MESSAGE_RECEIVED',
            'title': 'New message',
            'body': 'sent you a message.',
            'read': false,
            'createdAt': '2026-09-04T12:04:00.000Z',
            'actor': {
              'publicProfileId': 'peer-b',
              'displayName': 'Bola',
              'avatarRef': null,
            },
            'action': {
              'kind': 'PRIVATE_CONVERSATION',
              'publicProfileId': 'peer-b',
            },
          },
        ),
      );
      await tester.pump();
      await tester.pump();
      expect(find.text('Visible now'), findsOneWidget);
      expect(repository.readCalls, 1);
      expect(repository.deliveryCalls, 0);
    },
  );

  testWidgets('realtime receipt advances one own bubble from Sent to Read', (
    tester,
  ) async {
    final own = message(
      'own-message',
      body: 'Track me',
      isMine: true,
      createdAt: DateTime.utc(2026, 9, 4, 12, 5),
    );
    final repository = FakeMessageRepository()
      ..onHistory = (id, _) async =>
          MessageHistoryPage(peer: peer(id), canSend: true, items: [own]);
    await tester.pumpWidget(
      _scope(
        repository,
        MaterialApp(
          theme: AppTheme.dark,
          home: const PrivateConversationScreen(publicProfileId: 'peer-b'),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
    expect(find.text('Sent'), findsOneWidget);

    final cursor = _receiptCursor(own);
    repository.realtime.add(
      MessageRealtimeEvent(
        type: MessageRealtimeEventType.receiptUpdated,
        conversationId: 'conversation-peer-b',
        peer: peer(),
        receipt: ConversationReceiptState(deliveredThrough: cursor),
      ),
    );
    await tester.pump();
    expect(find.text('Delivered'), findsOneWidget);

    repository.realtime.add(
      MessageRealtimeEvent(
        type: MessageRealtimeEventType.receiptUpdated,
        conversationId: 'conversation-peer-b',
        peer: peer(),
        receipt: ConversationReceiptState(
          deliveredThrough: cursor,
          readThrough: cursor,
        ),
      ),
    );
    await tester.pump();
    expect(find.text('Read'), findsOneWidget);
  });

  testWidgets('failed Send preserves draft and loaded messages', (
    tester,
  ) async {
    final repository = FakeMessageRepository();
    repository.onHistory = (id, _) async => MessageHistoryPage(
      peer: peer(id),
      canSend: true,
      items: [message('existing', body: 'Existing')],
    );
    repository.onSend = (_, _, _) async => throw StateError('offline');
    await _pumpConversation(tester, repository);
    await tester.enterText(
      find.byKey(const ValueKey('message-composer')),
      'Keep this draft',
    );
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('send-message')));
    await tester.pumpAndSettle();
    expect(find.text('Existing'), findsOneWidget);
    expect(find.text('Keep this draft'), findsOneWidget);
    expect(find.byKey(const ValueKey('message-retry-action')), findsOneWidget);
  });

  testWidgets('restricted history stays visible and composer is unavailable', (
    tester,
  ) async {
    final repository = FakeMessageRepository()
      ..onHistory = (id, _) async => MessageHistoryPage(
        peer: peer(id),
        canSend: false,
        items: [message('historical', body: 'Historical message')],
      );
    await _pumpConversation(tester, repository);
    expect(find.text('Historical message'), findsOneWidget);
    expect(find.byKey(const ValueKey('messaging-restricted')), findsOneWidget);
    expect(find.byKey(const ValueKey('message-composer')), findsNothing);
  });

  testWidgets('account switch clears an old private draft', (tester) async {
    final repository = FakeMessageRepository();
    final socialMedia = _MessagingSocialMediaRepository(
      gifs: SocialMediaPage(items: [_gif('private-draft-gif')]),
    );
    final container = ProviderContainer(
      overrides: [
        messagingOwnerProvider.overrideWithValue('owner-a'),
        messageRepositoryProvider.overrideWithValue(repository),
        socialMediaRepositoryProvider.overrideWithValue(socialMedia),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: AppTheme.dark,
          home: const PrivateConversationScreen(publicProfileId: 'peer-b'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('message-composer')),
      'Private draft',
    );
    await tester.tap(find.byKey(const ValueKey('message-media-picker')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('choose-message-gif-sticker')));
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const ValueKey('social-media-private-draft-gif')),
    );
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('selected-message-media-private-draft-gif')),
      findsOneWidget,
    );
    container.updateOverrides([
      messagingOwnerProvider.overrideWithValue('owner-b'),
      messageRepositoryProvider.overrideWithValue(repository),
      socialMediaRepositoryProvider.overrideWithValue(socialMedia),
    ]);
    await tester.pumpAndSettle();
    expect(find.text('Private draft'), findsNothing);
    expect(
      find.byKey(const ValueKey('selected-message-media-private-draft-gif')),
      findsNothing,
    );
  });

  testWidgets('account switch clears a selected private photo', (tester) async {
    final repository = FakeMessageRepository();
    final imagePicker = _MessageImagePicker();
    final imageUpload = _MessageImageUpload();
    final container = ProviderContainer(
      overrides: [
        messagingOwnerProvider.overrideWithValue('owner-a'),
        messageRepositoryProvider.overrideWithValue(repository),
        privateMessageImagePickerProvider.overrideWithValue(imagePicker),
        messageImageUploadRepositoryProvider.overrideWithValue(imageUpload),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: AppTheme.dark,
          home: const PrivateConversationScreen(publicProfileId: 'peer-b'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('message-media-picker')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('choose-message-photo')));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('selected-message-image')),
      findsOneWidget,
    );

    container.updateOverrides([
      messagingOwnerProvider.overrideWithValue('owner-b'),
      messageRepositoryProvider.overrideWithValue(repository),
      privateMessageImagePickerProvider.overrideWithValue(imagePicker),
      messageImageUploadRepositoryProvider.overrideWithValue(imageUpload),
    ]);
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('selected-message-image')), findsNothing);
    expect(repository.sentImageUploads, isEmpty);
  });

  testWidgets('recipient switch clears a selected private photo', (
    tester,
  ) async {
    final repository = FakeMessageRepository();
    var recipient = 'peer-b';
    late StateSetter changeRecipient;
    await tester.pumpWidget(
      _scope(
        repository,
        MaterialApp(
          theme: AppTheme.dark,
          home: StatefulBuilder(
            builder: (context, setState) {
              changeRecipient = setState;
              return PrivateConversationScreen(publicProfileId: recipient);
            },
          ),
        ),
        imagePicker: _MessageImagePicker(),
        imageUpload: _MessageImageUpload(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('message-media-picker')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('choose-message-photo')));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('selected-message-image')),
      findsOneWidget,
    );

    changeRecipient(() => recipient = 'peer-c');
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('selected-message-image')), findsNothing);
    expect(repository.sentImageUploads, isEmpty);
  });

  testWidgets('disposing composer during an in-flight send is safe', (
    tester,
  ) async {
    final gate = Completer<PrivateTextMessage>();
    final repository = FakeMessageRepository()
      ..onSend = (_, _, _) => gate.future;
    await _pumpConversation(tester, repository);
    await tester.enterText(
      find.byKey(const ValueKey('message-composer')),
      'Leaving now',
    );
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('send-message')));
    await tester.pump();
    await tester.pumpWidget(const MaterialApp(home: SizedBox.shrink()));
    gate.complete(message('late', body: 'Leaving now', isMine: true));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'Photo selection shows bounded preview, real progress and sends once',
    (tester) async {
      final repository = FakeMessageRepository();
      final upload = _MessageImageUpload()..gate = Completer<void>();
      await _pumpConversation(
        tester,
        repository,
        imagePicker: _MessageImagePicker(),
        imageUpload: upload,
      );
      await tester.tap(find.byKey(const ValueKey('message-media-picker')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('choose-message-photo')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('selected-message-image')),
        findsOneWidget,
      );
      expect(
        tester.getSize(find.byKey(const ValueKey('selected-message-image'))),
        const Size(88, 104),
      );
      await tester.tap(find.byKey(const ValueKey('send-message')));
      await tester.pump();
      expect(
        find.byKey(const ValueKey('pending-message-images-bubble')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('pending-message-images-state')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('message-image-upload-progress')),
        findsOneWidget,
      );
      expect(upload.progress, [0.34]);
      await tester.enterText(
        find.byKey(const ValueKey('message-composer')),
        'Draft during upload',
      );
      expect(find.text('Draft during upload'), findsOneWidget);
      upload.gate!.complete();
      await tester.pumpAndSettle();
      expect(repository.sentImageUploads, ['approved-upload']);
      expect(
        find.byKey(const ValueKey('selected-message-image')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('private-message-image-message-1')),
        findsOneWidget,
      );
      final imageFrame = tester
          .widgetList<Container>(
            find.ancestor(
              of: find.byKey(const ValueKey('private-message-image-message-1')),
              matching: find.byType(Container),
            ),
          )
          .singleWhere(
            (container) =>
                container.padding == const EdgeInsets.fromLTRB(3, 3, 3, 7),
          );
      expect((imageFrame.decoration! as BoxDecoration).color, Colors.black);
      final networkImage = tester.widget<Image>(
        find.descendant(
          of: find.byKey(const ValueKey('private-message-image-message-1')),
          matching: find.byType(Image),
        ),
      );
      expect(networkImage.image, isA<ResizeImage>());
      expect(
        (networkImage.image as ResizeImage).width,
        (280 * tester.view.devicePixelRatio).round(),
      );
      expect(find.text('Sent'), findsOneWidget);
    },
  );

  testWidgets('multiple selected photos send as one gallery message', (
    tester,
  ) async {
    final upload = _MessageImageUpload();
    final repository = FakeMessageRepository();
    await _pumpConversation(
      tester,
      repository,
      imagePicker: _MultiMessageImagePicker(4),
      imageUpload: upload,
    );

    await tester.tap(find.byKey(const ValueKey('message-media-picker')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('choose-message-photo')));
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('selected-message-images')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('remove-message-image-3')),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const ValueKey('send-message')));
    await tester.pumpAndSettle();

    expect(repository.sendCalls, 1);
    expect(repository.sentImageUploads, hasLength(4));
    await tester.enterText(
      find.byKey(const ValueKey('message-composer')),
      'Next draft after gallery',
    );
    expect(
      tester
          .widget<TextField>(find.byKey(const ValueKey('message-composer')))
          .enabled,
      isTrue,
    );
    expect(find.text('Next draft after gallery'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('private-message-gallery-message-1')),
      findsOneWidget,
    );
    await tester.tap(
      find.byKey(const ValueKey('private-message-gallery-message-1')),
    );
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('private-message-gallery-viewer')),
      findsOneWidget,
    );
    expect(find.text('1 / 4'), findsOneWidget);
  });

  testWidgets(
    'failed preparation retains the group and prevents partial upload',
    (tester) async {
      final upload = _MessageImageUpload();
      final repository = FakeMessageRepository();
      await _pumpConversation(
        tester,
        repository,
        imagePicker: _FailedPreparationPicker(),
        imageUpload: upload,
      );
      await tester.tap(find.byKey(const ValueKey('message-media-picker')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('choose-message-photo')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('send-message')));
      await tester.pumpAndSettle();
      expect(upload.uploadCalls, 0);
      expect(repository.sendCalls, 0);
      expect(
        find.byKey(const ValueKey('remove-message-image-1')),
        findsOneWidget,
      );
      await tester.enterText(
        find.byKey(const ValueKey('message-composer')),
        'Still usable',
      );
      expect(find.text('Still usable'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('remove-message-image-1')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('send-message')));
      await tester.pumpAndSettle();
      expect(upload.uploadCalls, 1);
      expect(repository.sendCalls, 1);
    },
  );

  testWidgets('failed upload retains the selected photo for retry', (
    tester,
  ) async {
    final upload = _MessageImageUpload()..fail = true;
    final repository = FakeMessageRepository();
    await _pumpConversation(
      tester,
      repository,
      imagePicker: _MessageImagePicker(),
      imageUpload: upload,
    );
    await tester.tap(find.byKey(const ValueKey('message-media-picker')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('choose-message-photo')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('send-message')));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('selected-message-image')),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('message-image-error')), findsOneWidget);
    expect(repository.sentImageUploads, isEmpty);
    upload.fail = false;
    await tester.tap(find.byKey(const ValueKey('send-message')));
    await tester.pumpAndSettle();
    expect(repository.sentImageUploads, ['approved-upload-2']);
  });

  testWidgets(
    'cancel during image upload creates no message and is lifecycle safe',
    (tester) async {
      final upload = _MessageImageUpload()..gate = Completer<void>();
      final repository = FakeMessageRepository();
      await _pumpConversation(
        tester,
        repository,
        imagePicker: _MessageImagePicker(),
        imageUpload: upload,
      );
      await tester.tap(find.byKey(const ValueKey('message-media-picker')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('choose-message-photo')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('send-message')));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('remove-message-image')));
      await tester.pump();
      upload.gate!.complete();
      await tester.pumpAndSettle();
      expect(repository.sentImageUploads, isEmpty);
      expect(
        find.byKey(const ValueKey('selected-message-image')),
        findsNothing,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'blocked final IMAGE commit leaves a truthful failed local bubble',
    (tester) async {
      final repository = FakeMessageRepository()
        ..onSendImage = (_, _, _) async => throw const AuthApiException(
          code: 'MESSAGING_UNAVAILABLE',
          message: 'Unavailable',
          statusCode: 403,
        );
      await _pumpConversation(
        tester,
        repository,
        imagePicker: _MessageImagePicker(),
        imageUpload: _MessageImageUpload(),
      );
      await tester.tap(find.byKey(const ValueKey('message-media-picker')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('choose-message-photo')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('send-message')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('messaging-restricted')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('pending-message-images-bubble')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('pending-message-images-retry')),
        findsOneWidget,
      );
      expect(
        tester
            .widget<TextButton>(
              find.byKey(const ValueKey('pending-message-images-retry')),
            )
            .onPressed,
        isNull,
      );
      expect(
        find.byKey(const ValueKey('private-message-image-message-1')),
        findsNothing,
      );
      expect(repository.sentImageUploads, ['approved-upload']);
    },
  );

  testWidgets(
    'composer focus follows keyboard resize and promptly anchors the latest message',
    (tester) async {
      final repository = FakeMessageRepository()
        ..onHistory = (id, _) async => MessageHistoryPage(
          peer: peer(id),
          canSend: true,
          items: _newestFirstMessages('focus', 30),
        );
      await _pumpConversation(tester, repository);
      final scroll = _historyController(tester);
      scroll.jumpTo(scroll.position.maxScrollExtent);
      await tester.pump();

      await tester.tap(find.byKey(const ValueKey('message-composer')));
      tester.view.viewInsets = const FakeViewPadding(bottom: 280);
      addTearDown(tester.view.resetViewInsets);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 190));

      expect(
        scroll.position.pixels,
        closeTo(scroll.position.minScrollExtent, 1),
      );
      await tester.pumpAndSettle();
      final latest = tester.getRect(find.byKey(const ValueKey('focus-29')));
      final composer = tester.getRect(
        find.byKey(const ValueKey('message-composer')),
      );
      expect(latest.bottom, lessThanOrEqualTo(composer.top));
      expect(composer.top - latest.bottom, lessThan(48));
      final scaffold = tester.widget<Scaffold>(find.byType(Scaffold).first);
      expect(scaffold.backgroundColor, const Color(0xFF020304));
    },
  );

  testWidgets('confirmed outgoing message remains visible near latest', (
    tester,
  ) async {
    final repository = FakeMessageRepository()
      ..onHistory = (id, _) async => MessageHistoryPage(
        peer: peer(id),
        canSend: true,
        items: _newestFirstMessages('outgoing', 24),
      );
    await _pumpConversation(tester, repository);
    final scroll = _historyController(tester);
    expect(scroll.position.pixels, closeTo(scroll.position.minScrollExtent, 1));

    await tester.enterText(
      find.byKey(const ValueKey('message-composer')),
      'Newest outgoing',
    );
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('send-message')));
    await tester.pumpAndSettle();

    expect(find.text('Newest outgoing'), findsOneWidget);
    expect(scroll.position.pixels, closeTo(scroll.position.minScrollExtent, 1));
  });

  testWidgets('keyboard resize frames stay anchored and dismissal is stable', (
    tester,
  ) async {
    final repository = FakeMessageRepository()
      ..onHistory = (id, _) async => MessageHistoryPage(
        peer: peer(id),
        canSend: true,
        items: _newestFirstMessages('keyboard-frame', 30),
      );
    await _pumpConversation(tester, repository);
    final scroll = _historyController(tester);

    await tester.tap(find.byKey(const ValueKey('message-composer')));
    for (final inset in [120.0, 220.0, 280.0]) {
      tester.view.viewInsets = FakeViewPadding(bottom: inset);
      await tester.pump();
      await tester.pump();
      expect(
        scroll.position.pixels,
        closeTo(scroll.position.minScrollExtent, 1),
      );
    }

    tester.view.viewInsets = FakeViewPadding.zero;
    addTearDown(tester.view.resetViewInsets);
    await tester.pumpAndSettle();

    expect(scroll.position.pixels, greaterThanOrEqualTo(0));
    expect(
      scroll.position.pixels - scroll.position.minScrollExtent,
      lessThanOrEqualTo(1),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('long histories lazily build only visible message rows', (
    tester,
  ) async {
    final repository = FakeMessageRepository()
      ..onHistory = (id, _) async => MessageHistoryPage(
        peer: peer(id),
        canSend: true,
        items: _newestFirstMessages('lazy-history', 180),
      );

    await _pumpConversation(tester, repository);

    final builtMessages = find.textContaining('lazy-history ').evaluate();
    expect(builtMessages, isNotEmpty);
    expect(builtMessages.length, lessThan(40));
    expect(find.text('lazy-history 179'), findsOneWidget);
    expect(find.text('lazy-history 0'), findsNothing);
  });

  testWidgets('realtime arrival scrolls only when already near latest', (
    tester,
  ) async {
    final repository = FakeMessageRepository()
      ..onHistory = (id, _) async => MessageHistoryPage(
        peer: peer(id),
        canSend: true,
        items: _newestFirstMessages('realtime-scroll', 30),
      );
    await _pumpConversation(tester, repository);
    final scroll = _historyController(tester);

    repository.realtime.add(
      MessageRealtimeEvent(
        conversationId: 'conversation-peer-b',
        peer: peer(),
        message: message(
          'near-latest',
          body: 'Reveal me',
          createdAt: DateTime.utc(2026, 9, 4, 13),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(scroll.position.pixels, closeTo(scroll.position.minScrollExtent, 1));

    scroll.jumpTo(scroll.position.minScrollExtent + 300);
    await tester.pump();
    final readingPosition = scroll.position.pixels;
    repository.realtime.add(
      MessageRealtimeEvent(
        conversationId: 'conversation-peer-b',
        peer: peer(),
        message: message(
          'while-reading',
          body: 'Do not yank',
          createdAt: DateTime.utc(2026, 9, 4, 13, 1),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(scroll.position.pixels, closeTo(readingPosition, 1));
    expect(
      scroll.position.pixels - scroll.position.minScrollExtent,
      greaterThanOrEqualTo(300),
    );
  });

  testWidgets('loading older history preserves the visual scroll anchor', (
    tester,
  ) async {
    final repository = FakeMessageRepository()
      ..onHistory = (id, cursor) async => MessageHistoryPage(
        peer: peer(id),
        canSend: true,
        items: cursor == null
            ? _newestFirstMessages('current', 24, minuteOffset: 20)
            : _newestFirstMessages('older', 12),
        nextCursor: cursor == null ? 'older-page' : null,
      );
    await _pumpConversation(tester, repository);
    final scroll = _historyController(tester);
    scroll.jumpTo(scroll.position.maxScrollExtent);
    await tester.pump();
    final loadOlder = tester
        .widget<TextButton>(
          find.widgetWithText(TextButton, 'Load older messages'),
        )
        .onPressed!;
    scroll.jumpTo(180);
    await tester.pump();
    final oldPixels = scroll.position.pixels;
    final oldMaxExtent = scroll.position.maxScrollExtent;

    loadOlder();
    await tester.pumpAndSettle();

    final insertedExtent = scroll.position.maxScrollExtent - oldMaxExtent;
    expect(insertedExtent, greaterThanOrEqualTo(0));
    expect(scroll.position.pixels, closeTo(oldPixels, 1));
    expect(repository.historyCalls, 2);
  });

  testWidgets('attachment choices appear on the first rendered frame', (
    tester,
  ) async {
    final repository = FakeMessageRepository();
    await _pumpConversation(tester, repository);

    await tester.tap(find.byKey(const ValueKey('message-media-picker')));
    await tester.pump();

    expect(find.byKey(const ValueKey('choose-message-photo')), findsOneWidget);
    expect(
      find.byKey(const ValueKey('choose-message-gif-sticker')),
      findsOneWidget,
    );
  });

  testWidgets('attachment choices do not dismiss an active keyboard', (
    tester,
  ) async {
    final repository = FakeMessageRepository();
    await _pumpConversation(tester, repository);
    final composer = tester.widget<TextField>(
      find.byKey(const ValueKey('message-composer')),
    );

    await tester.tap(find.byKey(const ValueKey('message-composer')));
    tester.view.viewInsets = const FakeViewPadding(bottom: 280);
    addTearDown(tester.view.resetViewInsets);
    await tester.pump();
    expect(composer.focusNode!.hasFocus, isTrue);

    await tester.tap(find.byKey(const ValueKey('message-media-picker')));
    await tester.pump();

    expect(find.byKey(const ValueKey('choose-message-photo')), findsOneWidget);
    expect(composer.focusNode!.hasFocus, isTrue);
  });

  testWidgets('selected media and keyboard keep latest history stable', (
    tester,
  ) async {
    final repository = FakeMessageRepository()
      ..onHistory = (id, _) async => MessageHistoryPage(
        peer: peer(id),
        canSend: true,
        items: _newestFirstMessages('media-focus', 24),
      );
    await _pumpConversation(
      tester,
      repository,
      socialMedia: _MessagingSocialMediaRepository(
        gifs: SocialMediaPage(items: [_gif('keyboard-gif')]),
      ),
    );
    await tester.tap(find.byKey(const ValueKey('message-media-picker')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('choose-message-gif-sticker')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('social-media-keyboard-gif')));
    await tester.pumpAndSettle();

    final scroll = _historyController(tester);
    scroll.jumpTo(scroll.position.maxScrollExtent);
    await tester.tap(find.byKey(const ValueKey('message-composer')));
    tester.view.viewInsets = const FakeViewPadding(bottom: 260);
    addTearDown(tester.view.resetViewInsets);
    await tester.pump();
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('selected-message-media-keyboard-gif')),
      findsOneWidget,
    );
    expect(scroll.position.pixels, closeTo(scroll.position.minScrollExtent, 1));
  });

  testWidgets('pending focus scroll is cancelled safely on dispose', (
    tester,
  ) async {
    final repository = FakeMessageRepository()
      ..onHistory = (id, _) async => MessageHistoryPage(
        peer: peer(id),
        canSend: true,
        items: _newestFirstMessages('dispose-scroll', 20),
      );
    await _pumpConversation(tester, repository);
    await tester.tap(find.byKey(const ValueKey('message-composer')));
    await tester.pump();
    await tester.pumpWidget(const MaterialApp(home: SizedBox.shrink()));
    await tester.pump(const Duration(milliseconds: 400));

    expect(tester.takeException(), isNull);
  });

  testWidgets('narrow 200% text and reduced motion remain usable', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final repository = FakeMessageRepository()
      ..onHistory = (id, _) async => MessageHistoryPage(
        peer: const MessagePeer(
          publicProfileId: 'peer-b',
          displayName: 'A very long viewer display name',
        ),
        canSend: true,
        items: [
          message(
            'long-message',
            body:
                'A deliberately long private message that must wrap safely on a narrow phone.',
          ),
        ],
      );
    await tester.pumpWidget(
      _scope(
        repository,
        MaterialApp(
          theme: AppTheme.dark,
          home: MediaQuery(
            data: const MediaQueryData(
              textScaler: TextScaler.linear(2),
              disableAnimations: true,
            ),
            child: const PrivateConversationScreen(publicProfileId: 'peer-b'),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('message-composer')), findsOneWidget);
    expect(find.textContaining('deliberately long'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('long press exposes context-sensitive own and received actions', (
    tester,
  ) async {
    final own = message(
      'own-action',
      body: 'Mine',
      isMine: true,
      createdAt: DateTime.now(),
    );
    final received = message('received-action', body: 'Theirs');
    final repository = FakeMessageRepository()
      ..onHistory = (id, _) async => MessageHistoryPage(
        peer: peer(id),
        canSend: true,
        items: [own, received],
      );
    await _pumpConversation(tester, repository);

    await tester.longPress(find.byKey(const ValueKey('own-action')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('message-action-edit')), findsOneWidget);
    expect(find.byKey(const ValueKey('message-action-info')), findsOneWidget);
    expect(
      find.byKey(const ValueKey('message-action-forward')),
      findsOneWidget,
    );
    await _dismissBottomSheet(tester);

    await tester.longPress(find.byKey(const ValueKey('received-action')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('message-action-edit')), findsNothing);
    expect(find.byKey(const ValueKey('message-action-info')), findsNothing);
    expect(find.byKey(const ValueKey('message-action-reply')), findsOneWidget);
  });

  testWidgets('quick reaction toggles once and updates only its message', (
    tester,
  ) async {
    final repository = FakeMessageRepository()
      ..onHistory = (id, _) async => MessageHistoryPage(
        peer: peer(id),
        canSend: true,
        items: [message('react-target')],
      );
    await _pumpConversation(tester, repository);
    await tester.longPress(find.byKey(const ValueKey('react-target')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('react-❤️')));
    await tester.pumpAndSettle();
    expect(find.text('❤️ 1'), findsOneWidget);
    expect(repository.reactionCalls, 1);

    await tester.longPress(find.byKey(const ValueKey('react-target')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('react-❤️')));
    await tester.pumpAndSettle();
    expect(find.text('❤️ 1'), findsNothing);
    expect(repository.reactionCalls, 2);
  });

  testWidgets('reply preview sends one referenced message and renders quote', (
    tester,
  ) async {
    final repository = FakeMessageRepository()
      ..onHistory = (id, _) async => MessageHistoryPage(
        peer: peer(id),
        canSend: true,
        items: [message('reply-target', body: 'Original text')],
      );
    await _pumpConversation(tester, repository);
    await tester.longPress(find.byKey(const ValueKey('reply-target')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('message-action-reply')));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('replying-message-banner')),
      findsOneWidget,
    );
    await tester.enterText(
      find.byKey(const ValueKey('message-composer')),
      'Reply body',
    );
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('send-message')));
    await tester.pumpAndSettle();
    expect(repository.sendCalls, 1);
    expect(
      find.byKey(const ValueKey('reply-quote-reply-target')),
      findsOneWidget,
    );
    expect(find.text('Reply body'), findsOneWidget);
    expect(find.byKey(const ValueKey('replying-message-banner')), findsNothing);
  });

  testWidgets(
    'eligible edit supports cancel and confirmed save while expired edit is hidden',
    (tester) async {
      final recent = message(
        'edit-recent',
        body: 'Before',
        isMine: true,
        createdAt: DateTime.now(),
      );
      final expired = message(
        'edit-expired',
        body: 'Old',
        isMine: true,
        createdAt: DateTime.now().subtract(const Duration(seconds: 61)),
      );
      final repository = FakeMessageRepository()
        ..onHistory = (id, _) async => MessageHistoryPage(
          peer: peer(id),
          canSend: true,
          items: [recent, expired],
        );
      await _pumpConversation(tester, repository);
      await tester.longPress(find.byKey(const ValueKey('edit-expired')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('message-action-edit')), findsNothing);
      await _dismissBottomSheet(tester);

      await tester.longPress(find.byKey(const ValueKey('edit-recent')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('message-action-edit')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('editing-message-banner')),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const ValueKey('cancel-composer-context')));
      await tester.pumpAndSettle();
      expect(repository.editCalls, 0);

      await tester.longPress(find.byKey(const ValueKey('edit-recent')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('message-action-edit')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('message-composer')),
        'After',
      );
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('send-message')));
      await tester.pumpAndSettle();
      expect(repository.editCalls, 1);
      expect(find.text('After'), findsOneWidget);
      expect(find.text('Edited'), findsOneWidget);
    },
  );

  testWidgets(
    'message info, forward, personal pin and star remain local and bounded',
    (tester) async {
      final own = message(
        'manage-message',
        body: 'Manage me',
        isMine: true,
        createdAt: DateTime.now(),
      );
      final repository = FakeMessageRepository()
        ..forwardTargetItems = [peer('peer-c')]
        ..onHistory = (id, _) async =>
            MessageHistoryPage(peer: peer(id), canSend: true, items: [own]);
      await _pumpConversation(tester, repository);

      await _chooseMessageAction(tester, 'manage-message', 'info');
      expect(find.text('Message info'), findsOneWidget);
      expect(find.text('Delivered'), findsOneWidget);
      expect(find.text('Read'), findsOneWidget);
      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();

      await _chooseMessageAction(tester, 'manage-message', 'forward');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Chidi'));
      await tester.pumpAndSettle();
      expect(repository.forwardCalls, 1);
      expect(find.text('Message forwarded.'), findsOneWidget);

      await _chooseMessageAction(tester, 'manage-message', 'pin');
      await tester.pumpAndSettle();
      await _chooseMessageAction(tester, 'manage-message', 'star');
      await tester.pumpAndSettle();
      expect(repository.preferenceCalls, 2);
      await tester.longPress(find.byKey(const ValueKey('manage-message')));
      await tester.pumpAndSettle();
      await _revealMessageAction(tester, 'star');
      expect(find.text('Unpin'), findsOneWidget);
      expect(find.text('Unstar'), findsOneWidget);
    },
  );

  testWidgets('selection supports bulk star and delete-for-me', (tester) async {
    final repository = FakeMessageRepository()
      ..onHistory = (id, _) async => MessageHistoryPage(
        peer: peer(id),
        canSend: true,
        items: [message('select-a'), message('select-b')],
      );
    await _pumpConversation(tester, repository);
    await _chooseMessageAction(tester, 'select-a', 'select');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('select-b')));
    await tester.pumpAndSettle();
    expect(find.text('2 selected'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('bulk-star-messages')));
    await tester.pumpAndSettle();
    expect(repository.preferenceCalls, 2);

    await _chooseMessageAction(tester, 'select-a', 'select');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('select-b')));
    await tester.tap(find.byKey(const ValueKey('bulk-delete-messages')));
    await tester.pumpAndSettle();
    expect(repository.deleteCalls, 2);
    expect(find.byKey(const ValueKey('select-a')), findsNothing);
    expect(find.byKey(const ValueKey('select-b')), findsNothing);
  });

  testWidgets('Download is IMAGE-only and delegates one approved reference', (
    tester,
  ) async {
    final downloader = _MessageImageDownloader();
    final imageMessage = message(
      'download-image',
      body: '',
      type: PrivateMessageType.image,
      image: const PrivateMessageImageAsset(
        uploadId: 'upload',
        previewRef: 'https://cdn.example.test/photo-preview.jpg',
        mediaRef: 'https://cdn.example.test/photo.jpg',
        width: 1200,
        height: 900,
      ),
    );
    final repository = FakeMessageRepository()
      ..onHistory = (id, _) async => MessageHistoryPage(
        peer: peer(id),
        canSend: true,
        items: [imageMessage, message('download-text')],
      );
    await _pumpConversation(tester, repository, imageDownloader: downloader);
    await tester.longPress(find.byKey(const ValueKey('download-text')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('message-action-download')), findsNothing);
    await _dismissBottomSheet(tester);
    await _chooseMessageAction(tester, 'download-image', 'download');
    await tester.pumpAndSettle();
    expect(downloader.saved, ['https://cdn.example.test/photo.jpg']);
    expect(find.text('Photo saved to Pictures/TOBY TV.'), findsOneWidget);
  });

  testWidgets(
    'delete-for-everyone tombstones while delete-for-me removes locally',
    (tester) async {
      final repository = FakeMessageRepository()
        ..onHistory = (id, _) async => MessageHistoryPage(
          peer: peer(id),
          canSend: true,
          items: [
            message(
              'delete-everyone',
              body: 'Sensitive',
              isMine: true,
              createdAt: DateTime.now(),
            ),
            message('delete-me', body: 'Hide locally'),
          ],
        );
      await _pumpConversation(tester, repository);
      await _chooseMessageAction(tester, 'delete-everyone', 'delete');
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('delete-message-for-everyone')),
      );
      await tester.pumpAndSettle();
      expect(find.text('This message was deleted'), findsOneWidget);
      expect(find.text('Sensitive'), findsNothing);

      await _chooseMessageAction(tester, 'delete-me', 'delete');
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('delete-message-for-me')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('delete-me')), findsNothing);
    },
  );

  testWidgets('More opens before unread count and later shows capped badge', (
    tester,
  ) async {
    final gate = Completer<int>();
    final repository = FakeMessageRepository()..unreadGate = gate;
    await tester.pumpWidget(
      _scope(
        repository,
        MaterialApp(
          theme: AppTheme.dark,
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () => showMoreSheet(context),
              child: const Text('More'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('More'));
    await tester.pump();
    expect(find.byKey(const ValueKey('more-sheet')), findsOneWidget);
    expect(find.text('Messages'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('more-messages-unread-badge')),
      findsNothing,
    );
    gate.complete(120);
    await tester.pumpAndSettle();
    expect(find.text('99+'), findsOneWidget);
  });
}

Future<void> _pumpConversation(
  WidgetTester tester,
  FakeMessageRepository repository, {
  _MessagingSocialMediaRepository? socialMedia,
  PrivateMessageImagePicker? imagePicker,
  MessageImageUploadRepository? imageUpload,
  MessageImageDownloader? imageDownloader,
}) async {
  await tester.pumpWidget(
    _scope(
      repository,
      MaterialApp(
        theme: AppTheme.dark,
        home: const PrivateConversationScreen(publicProfileId: 'peer-b'),
      ),
      socialMedia: socialMedia,
      imagePicker: imagePicker,
      imageUpload: imageUpload,
      imageDownloader: imageDownloader,
    ),
  );
  await tester.pumpAndSettle();
}

ScrollController _historyController(WidgetTester tester) => tester
    .widget<ListView>(find.byKey(const ValueKey('private-message-history')))
    .controller!;

List<PrivateTextMessage> _newestFirstMessages(
  String prefix,
  int count, {
  int minuteOffset = 0,
}) => List.generate(
  count,
  (index) => message(
    '$prefix-${count - index - 1}',
    body: '$prefix ${count - index - 1}',
    createdAt: DateTime.utc(2026, 9, 4, 12, minuteOffset + count - index - 1),
  ),
);

Widget _scope(
  FakeMessageRepository repository,
  Widget child, {
  FakeChatRequests? chat,
  _MessagingSocialMediaRepository? socialMedia,
  PrivateMessageImagePicker? imagePicker,
  MessageImageUploadRepository? imageUpload,
  MessageImageDownloader? imageDownloader,
}) => ProviderScope(
  overrides: [
    messagingOwnerProvider.overrideWithValue('owner-a'),
    messageRepositoryProvider.overrideWithValue(repository),
    if (socialMedia != null)
      socialMediaRepositoryProvider.overrideWithValue(socialMedia),
    if (imagePicker != null)
      privateMessageImagePickerProvider.overrideWithValue(imagePicker),
    if (imageUpload != null)
      messageImageUploadRepositoryProvider.overrideWithValue(imageUpload),
    if (imageDownloader != null)
      messageImageDownloaderProvider.overrideWithValue(imageDownloader),
    if (chat != null) ...[
      chatRequestsOwnerProvider.overrideWithValue('owner-a'),
      chatRequestRepositoryProvider.overrideWithValue(chat),
    ],
  ],
  child: child,
);

Future<void> _chooseMessageAction(
  WidgetTester tester,
  String messageId,
  String action,
) async {
  await tester.longPress(find.byKey(ValueKey(messageId)));
  await tester.pumpAndSettle();
  final actionFinder = await _revealMessageAction(tester, action);
  await tester.tap(actionFinder);
  await tester.pumpAndSettle();
}

Future<Finder> _revealMessageAction(WidgetTester tester, String action) async {
  final actionFinder = find.byKey(ValueKey('message-action-$action'));
  await tester.scrollUntilVisible(
    actionFinder,
    220,
    scrollable: find
        .descendant(
          of: find.byType(ListView).last,
          matching: find.byType(Scrollable),
        )
        .first,
  );
  await tester.pumpAndSettle();
  await tester.ensureVisible(actionFinder);
  await tester.pumpAndSettle();
  return actionFinder;
}

Future<void> _dismissBottomSheet(WidgetTester tester) async {
  await tester.tapAt(const Offset(8, 8));
  await tester.pumpAndSettle();
}

MessageReceiptCursor _receiptCursor(PrivateTextMessage message) =>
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

SocialMediaAsset _sticker(String id) => SocialMediaAsset(
  type: SocialMediaAssetType.sticker,
  source: SocialMediaSource.tobyTv,
  mediaId: id,
  previewRef: 'https://invalid.example.test/$id-preview.webp',
  mediaRef: 'https://invalid.example.test/$id.webp',
  width: 512,
  height: 512,
  altText: 'TOBY TV sticker',
);

class _MessagingSocialMediaRepository implements SocialMediaRepository {
  _MessagingSocialMediaRepository({
    this.gifs = const SocialMediaPage(items: []),
    this.packs = const SocialMediaPage(items: []),
    this.stickerItems = const SocialMediaPage(items: []),
  });

  final SocialMediaPage<SocialMediaAsset> gifs;
  final SocialMediaPage<StickerPack> packs;
  final SocialMediaPage<SocialMediaAsset> stickerItems;

  @override
  Future<SocialMediaPage<SocialMediaAsset>> trendingGifs({
    String? cursor,
  }) async => gifs;

  @override
  Future<SocialMediaPage<SocialMediaAsset>> searchGifs(
    String query, {
    String? cursor,
  }) async => gifs;

  @override
  Future<SocialMediaPage<StickerPack>> stickerPacks({String? cursor}) async =>
      packs;

  @override
  Future<SocialMediaPage<SocialMediaAsset>> stickers(
    String packId, {
    String? cursor,
  }) async => stickerItems;
}

class _MessageImagePicker implements PrivateMessageImagePicker {
  @override
  Future<PreparedPrivateMessageImage?>
  pick() async => PreparedPrivateMessageImage(
    bytes: Uint8List.fromList(
      base64Decode(
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=',
      ),
    ),
    width: 1,
    height: 1,
  );
}

class _MultiMessageImagePicker
    implements PrivateMessageImagePicker, MultiPrivateMessageImagePicker {
  _MultiMessageImagePicker(this.count);

  final int count;

  PreparedPrivateMessageImage get _image => PreparedPrivateMessageImage(
    bytes: Uint8List.fromList(
      base64Decode(
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=',
      ),
    ),
    width: 1,
    height: 1,
  );

  @override
  Future<PreparedPrivateMessageImage?> pick() async => _image;

  @override
  Future<List<PreparedPrivateMessageImage>> pickMany() async =>
      List.generate(count, (_) => _image);
}

class _FailedPreparationPicker extends _MultiMessageImagePicker {
  _FailedPreparationPicker() : super(2);

  @override
  Future<List<PreparedPrivateMessageImage>> pickMany() async => [
    _image,
    PreparedPrivateMessageImage(
      bytes: Uint8List(0),
      width: 1,
      height: 1,
      preparationError: 'Photo 2 could not be processed. Remove it or retry.',
    ),
  ];
}

class _MessageImageUpload implements MessageImageUploadRepository {
  bool fail = false;
  Completer<void>? gate;
  final progress = <double>[];
  final cancelled = <String>[];
  var uploadCalls = 0;

  @override
  Future<void> cancel(String uploadId) async {
    cancelled.add(uploadId);
  }

  @override
  Future<ApprovedPrivateMessageImage> upload({
    required String recipientPublicProfileId,
    required PreparedPrivateMessageImage image,
    required void Function(double progress) onProgress,
    required bool Function() isCancelled,
  }) async {
    uploadCalls++;
    onProgress(0.34);
    progress.add(0.34);
    await gate?.future;
    if (isCancelled()) throw const MessageImageUploadCancelled();
    if (fail) {
      throw const MessageImageUploadFailure('Photo upload failed.');
    }
    onProgress(1);
    return ApprovedPrivateMessageImage(
      uploadId: uploadCalls == 1
          ? 'approved-upload'
          : 'approved-upload-$uploadCalls',
      width: 1200,
      height: 900,
    );
  }
}

class _MessageImageDownloader implements MessageImageDownloader {
  final saved = <String>[];

  @override
  Future<void> save(String approvedMediaRef) async {
    saved.add(approvedMediaRef);
  }
}
