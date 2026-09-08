import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toby_tv/features/chat_requests/application/chat_request_controller.dart';
import 'package:toby_tv/features/chat_requests/domain/chat_request_models.dart';
import 'package:toby_tv/features/notifications/application/notification_controller.dart';
import 'package:toby_tv/features/notifications/data/notification_repository.dart';
import 'package:toby_tv/features/notifications/domain/notification_models.dart';
import 'package:toby_tv/features/profile/application/public_profile_controller.dart';
import 'package:toby_tv/features/profile/data/public_profile_repository.dart';
import 'package:toby_tv/features/profile/domain/public_profile.dart';
import 'package:toby_tv/features/profile/presentation/public_profile_screen.dart';
import 'package:toby_tv/features/profile_blocks/application/profile_block_controller.dart';
import 'package:toby_tv/features/profile_blocks/data/profile_block_repository.dart';
import 'package:toby_tv/features/profile_blocks/domain/profile_block_models.dart';
import 'package:toby_tv/features/profile_blocks/presentation/blocked_viewers_screen.dart';

import '../chat_requests/chat_request_test_repository.dart';

void main() {
  testWidgets('Block requires confirmation and restricts social actions', (
    tester,
  ) async {
    final blocks = FakeProfileBlocks();
    final chats = FakeChatRequests();
    await _pumpProfile(tester, blocks, chats);
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('public-profile-overflow')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Block viewer'));
    await tester.pumpAndSettle();
    expect(find.text('Block viewer?'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Block'));
    await tester.pumpAndSettle();

    expect(blocks.blockCalls, 1);
    expect(
      find.byKey(const ValueKey('chat-relationship-restricted')),
      findsOneWidget,
    );
    expect(find.text('Send Chat Request'), findsNothing);
    expect(find.byKey(const ValueKey('public-profile-overflow')), findsNothing);
  });

  testWidgets('failed Block preserves the previous relationship and action', (
    tester,
  ) async {
    final blocks = FakeProfileBlocks()..failBlock = true;
    await _pumpProfile(tester, blocks, FakeChatRequests());
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('public-profile-overflow')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Block viewer'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Block'));
    await tester.pumpAndSettle();

    expect(find.text('Send Chat Request'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('public-profile-overflow')),
      findsOneWidget,
    );
    expect(find.text('Unable to block viewer. Try again.'), findsOneWidget);
  });

  test(
    'duplicate Block shares one mutation and removes incoming locally',
    () async {
      final gate = Completer<ChatRelationship>();
      final blocks = FakeProfileBlocks()..blockGate = gate;
      final chats = FakeChatRequests()
        ..onPage = (_) async => IncomingChatPage(items: [incoming('b')]);
      final container = _container(blocks, chats);
      addTearDown(container.dispose);
      final chatController = container.read(chatRequestsProvider.notifier);
      await chatController.refreshIncoming();
      final controller = container.read(profileBlocksProvider.notifier);
      const profile = BlockedProfile(
        publicProfileId: 'b',
        displayName: 'Viewer b',
      );
      final first = controller.block(profile);
      final second = controller.block(profile);
      expect(blocks.blockCalls, 1);
      gate.complete(_relationship('b', RelationshipKind.restricted));
      expect(await first, true);
      expect(await second, true);
      expect(container.read(chatRequestsProvider).incoming!.items, isEmpty);
    },
  );

  test(
    'stale relationship response cannot restore Connected after Block',
    () async {
      final lookup = Completer<ChatRelationship>();
      final chats = FakeChatRequests()..onRelationship = (_) => lookup.future;
      final container = _container(FakeProfileBlocks(), chats);
      addTearDown(container.dispose);
      final stale = container
          .read(chatRequestsProvider.notifier)
          .loadRelationship('b');
      await container
          .read(profileBlocksProvider.notifier)
          .block(
            const BlockedProfile(publicProfileId: 'b', displayName: 'Viewer b'),
          );
      lookup.complete(_relationship('b', RelationshipKind.connected));
      await stale;
      expect(
        container.read(chatRequestsProvider).relationships['b']!.value!.kind,
        RelationshipKind.restricted,
      );
    },
  );

  test(
    'Block makes loaded request notifications non-actionable without refetch',
    () async {
      final notifications = FakeNotifications(
        NotificationPage(
          items: [
            TobyNotification(
              id: 'notice',
              type: TobyNotificationType.chatRequestReceived,
              title: 'Chat request',
              body: 'sent you a request.',
              read: false,
              createdAt: DateTime.utc(2026, 9, 7),
              actor: const NotificationActor(
                publicProfileId: 'b',
                displayName: 'Viewer b',
              ),
              action: const NotificationAction(
                kind: NotificationActionKind.chatRequests,
              ),
            ),
          ],
        ),
      );
      final container = _container(
        FakeProfileBlocks(),
        FakeChatRequests(),
        notifications: notifications,
      );
      addTearDown(container.dispose);
      final notificationController = container.read(
        notificationCenterProvider('profile-a').notifier,
      );
      await notificationController.refresh();
      await notificationController.refreshUnreadCount();
      await container
          .read(profileBlocksProvider.notifier)
          .block(
            const BlockedProfile(publicProfileId: 'b', displayName: 'Viewer b'),
          );
      final state = container.read(notificationCenterProvider('profile-a'));
      expect(state.items.single.action, isNull);
      expect(state.items.single.read, true);
      expect(notifications.listCalls, 1);
    },
  );

  testWidgets('Blocked Viewers paginates, deduplicates and unblocks locally', (
    tester,
  ) async {
    final repository = FakeProfileBlocks()
      ..pages = {
        null: const BlockedProfilePage(
          items: [
            BlockedProfile(publicProfileId: 'b', displayName: 'Viewer b'),
          ],
          nextCursor: 'next',
        ),
        'next': const BlockedProfilePage(
          items: [
            BlockedProfile(publicProfileId: 'b', displayName: 'Viewer b'),
            BlockedProfile(publicProfileId: 'c', displayName: 'Viewer c'),
          ],
        ),
      };
    await tester.pumpWidget(
      _scope(
        repository,
        FakeChatRequests(),
        const MaterialApp(home: BlockedViewersScreen()),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Load more'));
    await tester.pumpAndSettle();
    expect(find.text('Viewer b'), findsOneWidget);
    expect(find.text('Viewer c'), findsOneWidget);
    await tester.tap(find.widgetWithText(OutlinedButton, 'Unblock').first);
    await tester.pumpAndSettle();
    expect(find.text('Viewer b'), findsNothing);
    expect(repository.unblockCalls, 1);
    expect(repository.listCalls, 2);
  });

  test(
    'owner switch clears blocked rows and rejects stale completion',
    () async {
      final gate = Completer<BlockedProfilePage>();
      final repository = FakeProfileBlocks()..listGate = gate;
      final container = _container(repository, FakeChatRequests());
      addTearDown(container.dispose);
      final old = container.read(profileBlocksProvider.notifier).refresh();
      container.updateOverrides([
        profileBlocksOwnerProvider.overrideWithValue('account-b:profile-b'),
        profileBlocksNotificationOwnerProvider.overrideWithValue('profile-b'),
        profileBlockRepositoryProvider.overrideWithValue(repository),
        chatRequestsOwnerProvider.overrideWithValue('account-b:profile-b'),
        chatRequestRepositoryProvider.overrideWithValue(FakeChatRequests()),
        notificationRepositoryProvider.overrideWithValue(
          const FakeNotifications(NotificationPage(items: [])),
        ),
      ]);
      gate.complete(
        const BlockedProfilePage(
          items: [
            BlockedProfile(publicProfileId: 'a-secret', displayName: 'A'),
          ],
        ),
      );
      await old;
      expect(container.read(profileBlocksProvider).items, isEmpty);
    },
  );
}

Future<void> _pumpProfile(
  WidgetTester tester,
  FakeProfileBlocks blocks,
  FakeChatRequests chats,
) => tester.pumpWidget(
  _scope(
    blocks,
    chats,
    const MaterialApp(home: PublicProfileScreen(publicProfileId: 'b')),
  ),
);

Widget _scope(FakeProfileBlocks blocks, FakeChatRequests chats, Widget child) =>
    ProviderScope(
      overrides: [
        publicProfileRepositoryProvider.overrideWithValue(FakePublicProfiles()),
        profileBlocksOwnerProvider.overrideWithValue('account-a:profile-a'),
        profileBlocksNotificationOwnerProvider.overrideWithValue('profile-a'),
        profileBlockRepositoryProvider.overrideWithValue(blocks),
        chatRequestsOwnerProvider.overrideWithValue('account-a:profile-a'),
        chatRequestRepositoryProvider.overrideWithValue(chats),
        notificationRepositoryProvider.overrideWithValue(
          const FakeNotifications(NotificationPage(items: [])),
        ),
      ],
      child: child,
    );

ProviderContainer _container(
  FakeProfileBlocks blocks,
  FakeChatRequests chats, {
  NotificationRepository? notifications,
}) {
  final container = ProviderContainer(
    overrides: [
      profileBlocksOwnerProvider.overrideWithValue('account-a:profile-a'),
      profileBlocksNotificationOwnerProvider.overrideWithValue('profile-a'),
      profileBlockRepositoryProvider.overrideWithValue(blocks),
      chatRequestsOwnerProvider.overrideWithValue('account-a:profile-a'),
      chatRequestRepositoryProvider.overrideWithValue(chats),
      notificationRepositoryProvider.overrideWithValue(
        notifications ?? const FakeNotifications(NotificationPage(items: [])),
      ),
    ],
  );
  container.listen(profileBlocksProvider, (_, _) {});
  container.listen(chatRequestsProvider, (_, _) {});
  return container;
}

class FakePublicProfiles implements PublicProfileRepository {
  @override
  Future<PublicProfile> get(String publicProfileId) async => PublicProfile(
    publicProfileId: publicProfileId,
    displayName: 'Viewer $publicProfileId',
    isViewer: false,
  );
}

class FakeProfileBlocks implements ProfileBlockRepository {
  Map<String?, BlockedProfilePage> pages = {
    null: const BlockedProfilePage(items: []),
  };
  Completer<ChatRelationship>? blockGate;
  Completer<BlockedProfilePage>? listGate;
  bool failBlock = false;
  int blockCalls = 0;
  int unblockCalls = 0;
  int listCalls = 0;

  @override
  Future<ChatRelationship> block(String publicProfileId) async {
    blockCalls++;
    if (failBlock) throw StateError('offline');
    return blockGate?.future ??
        _relationship(publicProfileId, RelationshipKind.restricted);
  }

  @override
  Future<BlockedProfilePage> list({String? cursor}) async {
    listCalls++;
    return listGate?.future ?? pages[cursor]!;
  }

  @override
  Future<ChatRelationship> unblock(String publicProfileId) async {
    unblockCalls++;
    return _relationship(publicProfileId, RelationshipKind.none);
  }
}

class FakeNotifications implements NotificationRepository {
  const FakeNotifications(this.page);

  final NotificationPage page;
  int get listCalls => _listCalls[this] ?? 0;
  static final _listCalls = Expando<int>();

  @override
  Future<NotificationPage> list({String? cursor}) async {
    _listCalls[this] = listCalls + 1;
    return page;
  }

  @override
  Future<void> markAllRead() async {}

  @override
  Future<void> markRead(String id) async {}

  @override
  Future<void> publishAnnouncement(String title, String message) async {}

  @override
  Future<int> unreadCount() async =>
      page.items.where((item) => !item.read).length;
}

ChatRelationship _relationship(String id, RelationshipKind kind) =>
    ChatRelationship(publicProfileId: id, kind: kind);
