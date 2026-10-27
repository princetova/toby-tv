import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toby_tv/features/chat_requests/application/chat_request_controller.dart';
import 'package:toby_tv/features/catalogue/application/catalogue_controller.dart';
import 'package:toby_tv/features/catalogue/data/catalogue_repository.dart';
import 'package:toby_tv/features/notifications/application/notification_controller.dart';
import 'package:toby_tv/features/notifications/data/notification_repository.dart';
import 'package:toby_tv/features/notifications/domain/notification_models.dart';
import 'package:toby_tv/features/notifications/presentation/notification_bell.dart';
import 'package:toby_tv/features/notifications/presentation/notifications_screen.dart';
import 'package:toby_tv/features/catalogue/presentation/movie_details_screen.dart';
import 'package:toby_tv/features/catalogue/presentation/series_details_screen.dart';
import 'package:toby_tv/features/messaging/application/message_controller.dart';
import 'package:toby_tv/features/profile/presentation/widgets/profile_avatar.dart';

import '../chat_requests/chat_request_test_repository.dart';
import '../messaging/message_test_repository.dart';
import 'package:toby_tv/features/notifications/presentation/announcement_dialog.dart';

import '../catalogue/catalogue_test_repository.dart';

const _ownerA = 'profile-a';
const _ownerB = 'profile-b';

void main() {
  testWidgets('Home bell has no badge at zero and opens Notifications', (
    tester,
  ) async {
    final repository = FakeNotificationRepository();
    await tester.pumpWidget(
      _app(repository, const HomeNotificationBell(profileId: _ownerA)),
    );
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('home-notification-bell')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('notification-unread-badge')),
      findsNothing,
    );
    await tester.tap(find.byKey(const ValueKey('home-notification-bell')));
    await tester.pumpAndSettle();
    expect(find.text('Notifications'), findsWidgets);
  });

  for (final value in [1, 99, 100, 245]) {
    testWidgets('badge formats unread count $value', (tester) async {
      final repository = FakeNotificationRepository()..count = value;
      await tester.pumpWidget(
        _app(repository, const HomeNotificationBell(profileId: _ownerA)),
      );
      await tester.pumpAndSettle();
      expect(find.text(value > 99 ? '99+' : '$value'), findsOneWidget);
    });
  }

  test('feed pagination preserves items and deduplicates overlap', () async {
    final repository = FakeNotificationRepository()
      ..pages = {
        null: NotificationPage(items: [notice('one')], nextCursor: 'next'),
        'next': NotificationPage(items: [notice('one'), notice('two')]),
      };
    final container = _container(repository);
    addTearDown(container.dispose);
    final controller = container.read(
      notificationCenterProvider(_ownerA).notifier,
    );
    await controller.refresh();
    await controller.loadMore();
    expect(
      container
          .read(notificationCenterProvider(_ownerA))
          .items
          .map((item) => item.id),
      ['one', 'two'],
    );
  });

  test(
    'notification tap marks one read optimistically and deduplicates writes',
    () async {
      final repository = FakeNotificationRepository()
        ..count = 1
        ..pages = {
          null: NotificationPage(items: [notice('one')]),
        };
      final gate = Completer<void>();
      repository.markReadGate = gate;
      final container = _container(repository);
      addTearDown(container.dispose);
      final controller = container.read(
        notificationCenterProvider(_ownerA).notifier,
      );
      await controller.refresh();
      await controller.refreshUnreadCount();
      final first = controller.markRead('one');
      final second = controller.markRead('one');
      expect(
        container.read(notificationCenterProvider(_ownerA)).items.single.read,
        true,
      );
      expect(repository.markReadCalls, 1);
      gate.complete();
      await Future.wait([first, second]);
    },
  );

  test('failed mark read rolls back truthful state', () async {
    final repository = FakeNotificationRepository()
      ..pages = {
        null: NotificationPage(items: [notice('one')]),
      }
      ..failMarkRead = true;
    final container = _container(repository);
    addTearDown(container.dispose);
    final controller = container.read(
      notificationCenterProvider(_ownerA).notifier,
    );
    await controller.refresh();
    await controller.markRead('one');
    expect(
      container.read(notificationCenterProvider(_ownerA)).items.single.read,
      false,
    );
    expect(
      container.read(notificationCenterProvider(_ownerA)).error,
      isNotNull,
    );
  });

  test(
    'mark all updates feed and badge without another feed request',
    () async {
      final repository = FakeNotificationRepository()
        ..count = 2
        ..pages = {
          null: NotificationPage(items: [notice('one'), notice('two')]),
        };
      final container = _container(repository);
      addTearDown(container.dispose);
      final controller = container.read(
        notificationCenterProvider(_ownerA).notifier,
      );
      await controller.refresh();
      await controller.refreshUnreadCount();
      await controller.markAllRead();
      final state = container.read(notificationCenterProvider(_ownerA));
      expect(state.unreadCount, 0);
      expect(state.items.every((item) => item.read), true);
      expect(repository.listCalls, 1);
    },
  );

  test(
    'account switch clears state and stale unread response cannot update B',
    () async {
      final first = Completer<int>();
      final repository = FakeNotificationRepository()..countGate = first;
      final container = _container(repository);
      addTearDown(container.dispose);
      final old = container
          .read(notificationCenterProvider(_ownerA).notifier)
          .refreshUnreadCount();
      expect(
        container.read(notificationCenterProvider(_ownerB)).items,
        isEmpty,
      );
      first.complete(44);
      await old;
      expect(
        container.read(notificationCenterProvider(_ownerB)).unreadCount,
        0,
      );
    },
  );

  testWidgets('screen exposes loading, empty and retry states', (tester) async {
    final listGate = Completer<void>();
    final repository = FakeNotificationRepository()..listGate = listGate;
    await tester.pumpWidget(
      _app(repository, const NotificationsScreen(profileId: _ownerA)),
    );
    await tester.pump();
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
    repository.failList = true;
    listGate.complete();
    await tester.pumpAndSettle();
    expect(find.text('Retry'), findsOneWidget);
    repository.failList = false;
    repository.listGate = null;
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('notifications-empty')), findsOneWidget);
  });

  testWidgets('system announcement uses TOBY TV branding and presentation', (
    tester,
  ) async {
    final repository = FakeNotificationRepository()
      ..pages = {
        null: NotificationPage(
          items: [
            notice(
              'system',
              type: TobyNotificationType.systemAnnouncement,
              title: 'TOBY TV',
              body: 'A new movie is available.',
              read: true,
            ),
          ],
        ),
      };
    await tester.pumpWidget(
      _app(repository, const NotificationsScreen(profileId: _ownerA)),
    );
    await tester.pumpAndSettle();
    expect(find.text('TOBY TV'), findsOneWidget);
    expect(find.text('A new movie is available.'), findsOneWidget);
    expect(
      find.image(const AssetImage('assets/branding/toby_tv_monogram2.png')),
      findsOneWidget,
    );
  });

  testWidgets(
    'release notifications use TOBY TV branding and count as unread',
    (tester) async {
      final repository = FakeNotificationRepository()
        ..count = 1
        ..pages = {
          null: NotificationPage(
            items: [
              notice(
                'release',
                type: TobyNotificationType.titleReleased,
                title: 'The Crown is now available',
                body: 'You asked us to remind you. The Crown is now available.',
                action: const NotificationAction(
                  kind: NotificationActionKind.seriesDetails,
                  titleSlug: 'the-crown',
                ),
              ),
            ],
          ),
        };
      await tester.pumpWidget(
        _app(repository, const NotificationsScreen(profileId: _ownerA)),
      );
      await tester.pumpAndSettle();

      expect(find.text('The Crown is now available'), findsOneWidget);
      expect(find.textContaining('You asked us to remind you'), findsOneWidget);
      expect(
        find.image(const AssetImage('assets/branding/toby_tv_monogram2.png')),
        findsOneWidget,
      );
      final container = ProviderScope.containerOf(
        tester.element(find.byType(NotificationsScreen)),
      );
      expect(
        container.read(notificationCenterProvider(_ownerA)).unreadCount,
        1,
      );
    },
  );

  testWidgets(
    'release notifications open the matching movie or series details',
    (tester) async {
      for (final (type, action, expected) in [
        (
          TobyNotificationType.titleReleased,
          const NotificationAction(
            kind: NotificationActionKind.movieDetails,
            titleSlug: 'lumen-drift',
          ),
          MovieDetailsScreen,
        ),
        (
          TobyNotificationType.titleReleased,
          const NotificationAction(
            kind: NotificationActionKind.seriesDetails,
            titleSlug: 'atlas-station',
          ),
          SeriesDetailsScreen,
        ),
      ]) {
        final navigatorObserver = _RecordingNavigatorObserver();
        final repository = FakeNotificationRepository()
          ..pages = {
            null: NotificationPage(
              items: [
                notice(
                  'release-${action.titleSlug}',
                  type: type,
                  title: 'Released',
                  action: action,
                ),
              ],
            ),
          };
        await tester.pumpWidget(
          _app(
            repository,
            const NotificationsScreen(profileId: _ownerA),
            catalogue: FakeCatalogueRepository(),
            navigatorObservers: [navigatorObserver],
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Released'));
        final route = navigatorObserver.pushed.last as MaterialPageRoute<void>;
        final destination = route.builder(
          tester.element(find.byType(NotificationsScreen)),
        );
        expect(destination.runtimeType, expected);
        Navigator.of(tester.element(find.byType(NotificationsScreen))).pop();
        await tester.pumpAndSettle();
      }
    },
  );

  testWidgets('rapid notification taps push only one destination route', (
    tester,
  ) async {
    final navigatorObserver = _RecordingNavigatorObserver();
    final repository = FakeNotificationRepository()
      ..pages = {
        null: NotificationPage(
          items: [
            notice(
              'release',
              type: TobyNotificationType.titleReleased,
              title: 'Released',
              action: const NotificationAction(
                kind: NotificationActionKind.movieDetails,
                titleSlug: 'lumen-drift',
              ),
            ),
          ],
        ),
      };
    await tester.pumpWidget(
      _app(
        repository,
        const NotificationsScreen(profileId: _ownerA),
        catalogue: FakeCatalogueRepository(),
        navigatorObservers: [navigatorObserver],
      ),
    );
    await tester.pumpAndSettle();
    final pushesBeforeTap = navigatorObserver.pushed.length;

    final tile = tester.widget<ListTile>(
      find.widgetWithText(ListTile, 'Released'),
    );
    tile.onTap!();
    tile.onTap!();
    await tester.pump();

    expect(navigatorObserver.pushed, hasLength(pushesBeforeTap + 1));
    expect(repository.markReadCalls, 1);
  });

  testWidgets('member notifications use unboxed rows and borderless avatars', (
    tester,
  ) async {
    final repository = FakeNotificationRepository()
      ..pages = {
        null: NotificationPage(
          items: [
            notice(
              'member',
              actor: const NotificationActor(
                publicProfileId: 'daniel-public',
                displayName: 'Daniel',
                avatarRef: 'not-an-approved-url',
              ),
            ),
          ],
        ),
      };
    await tester.pumpWidget(
      _app(repository, const NotificationsScreen(profileId: _ownerA)),
    );
    await tester.pumpAndSettle();

    expect(
      tester.widget<ProfileAvatar>(find.byType(ProfileAvatar)).showBorder,
      false,
    );
    final tileMaterial = tester.widget<Material>(
      find
          .ancestor(
            of: find.text('Daniel liked your comment.'),
            matching: find.byType(Material),
          )
          .first,
    );
    expect(tileMaterial.shape, isNull);
  });

  testWidgets('notification feed lazily builds off-screen rows', (
    tester,
  ) async {
    final repository = FakeNotificationRepository()
      ..pages = {
        null: NotificationPage(
          items: List.generate(
            80,
            (index) => notice(
              'notification-$index',
              title: 'Notification $index',
              read: true,
            ),
          ),
        ),
      };
    await tester.pumpWidget(
      _app(repository, const NotificationsScreen(profileId: _ownerA)),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('notification-0')), findsOneWidget);
    expect(find.byKey(const ValueKey('notification-79')), findsNothing);
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('notification-79')),
      500,
      scrollable: find
          .descendant(
            of: find.byKey(const ValueKey('notification-feed')),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    expect(find.byKey(const ValueKey('notification-79')), findsOneWidget);
  });

  testWidgets('actionable chat notification marks read and opens requests', (
    tester,
  ) async {
    final notifications = FakeNotificationRepository()
      ..count = 1
      ..pages = {
        null: NotificationPage(
          items: [
            notice(
              'request',
              type: TobyNotificationType.chatRequestReceived,
              title: 'Chat request',
              action: const NotificationAction(
                kind: NotificationActionKind.chatRequests,
              ),
            ),
          ],
        ),
      };
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          notificationRepositoryProvider.overrideWithValue(notifications),
          chatRequestRepositoryProvider.overrideWithValue(FakeChatRequests()),
          chatRequestsOwnerProvider.overrideWithValue(_ownerA),
        ],
        child: const MaterialApp(home: NotificationsScreen(profileId: _ownerA)),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Chat request'));
    await tester.pumpAndSettle();
    expect(find.text('Chat Requests'), findsOneWidget);
    expect(notifications.markReadCalls, 1);
  });

  test(
    'message notification merges once and notification read stays separate',
    () async {
      final notifications = FakeNotificationRepository();
      final messages = FakeMessageRepository();
      final container = ProviderContainer(
        overrides: [
          notificationRepositoryProvider.overrideWithValue(notifications),
          messagingOwnerProvider.overrideWithValue('owner-a'),
          messageRepositoryProvider.overrideWithValue(messages),
        ],
      );
      addTearDown(container.dispose);
      final provider = notificationCenterProvider(_ownerA);
      container.listen(provider, (_, _) {});
      final controller = container.read(provider.notifier);
      final notification = notice(
        'message-one',
        type: TobyNotificationType.messageReceived,
        title: 'New message',
        action: const NotificationAction(
          kind: NotificationActionKind.privateConversation,
          publicProfileId: 'peer-b',
        ),
      );
      controller.mergeRealtime(notification);
      controller.mergeRealtime(notification);
      expect(container.read(provider).items, hasLength(1));
      expect(container.read(provider).unreadCount, 1);
      await controller.markRead(notification.id);
      expect(messages.readCalls, 0);
    },
  );

  testWidgets('message notification opens the canonical conversation', (
    tester,
  ) async {
    final notifications = FakeNotificationRepository()
      ..pages = {
        null: NotificationPage(
          items: [
            notice(
              'message',
              type: TobyNotificationType.messageReceived,
              title: 'New message',
              action: const NotificationAction(
                kind: NotificationActionKind.privateConversation,
                publicProfileId: 'peer-b',
              ),
            ),
          ],
        ),
      };
    final messages = FakeMessageRepository();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          notificationRepositoryProvider.overrideWithValue(notifications),
          messagingOwnerProvider.overrideWithValue('owner-a'),
          messageRepositoryProvider.overrideWithValue(messages),
        ],
        child: const MaterialApp(home: NotificationsScreen(profileId: _ownerA)),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('New message'));
    await tester.pumpAndSettle();
    expect(messages.historyCalls, 1);
    expect(
      find.byKey(const ValueKey('private-message-history')),
      findsOneWidget,
    );
  });

  testWidgets(
    'admin announcement dialog publishes once after server confirmation',
    (tester) async {
      final repository = FakeNotificationRepository();
      await tester.pumpWidget(
        _app(
          repository,
          Builder(
            builder: (context) => TextButton(
              onPressed: () => showAnnouncementDialog(context),
              child: const Text('Open'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('announcement-title')),
        'TOBY TV',
      );
      await tester.enterText(
        find.byKey(const ValueKey('announcement-message')),
        'A new movie is available.',
      );
      await tester.tap(find.byKey(const ValueKey('announcement-publish')));
      await tester.pumpAndSettle();
      expect(repository.announcementCalls, 1);
      expect(find.text('Publish announcement'), findsNothing);
    },
  );
}

ProviderContainer _container(FakeNotificationRepository repository) =>
    ProviderContainer(
      overrides: [notificationRepositoryProvider.overrideWithValue(repository)],
    )..listen(notificationCenterProvider(_ownerA), (_, _) {});

Widget _app(
  FakeNotificationRepository repository,
  Widget child, {
  CatalogueRepository? catalogue,
  List<NavigatorObserver>? navigatorObservers,
}) => ProviderScope(
  key: UniqueKey(),
  overrides: [
    notificationRepositoryProvider.overrideWithValue(repository),
    if (catalogue != null)
      catalogueRepositoryProvider.overrideWithValue(catalogue),
  ],
  child: MaterialApp(
    navigatorObservers: navigatorObservers ?? const [],
    home: Scaffold(body: child),
  ),
);

class _RecordingNavigatorObserver extends NavigatorObserver {
  final pushed = <Route<dynamic>>[];

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    pushed.add(route);
    super.didPush(route, previousRoute);
  }
}

TobyNotification notice(
  String id, {
  TobyNotificationType type = TobyNotificationType.commentLike,
  String title = 'Comment liked',
  String body = 'liked your comment.',
  bool read = false,
  NotificationActor? actor,
  NotificationAction? action,
}) => TobyNotification(
  id: id,
  type: type,
  title: title,
  body: body,
  read: read,
  createdAt: DateTime.utc(2026, 9, 4),
  actor: actor,
  action: action,
);

class FakeNotificationRepository implements NotificationRepository {
  Map<String?, NotificationPage> pages = {
    null: const NotificationPage(items: []),
  };
  int count = 0;
  bool failList = false;
  bool failMarkRead = false;
  Completer<void>? listGate;
  Completer<int>? countGate;
  Completer<void>? markReadGate;
  int listCalls = 0;
  int markReadCalls = 0;
  int markAllCalls = 0;
  int announcementCalls = 0;

  @override
  Future<NotificationPage> list({String? cursor}) async {
    listCalls++;
    await listGate?.future;
    if (failList) throw Exception('offline');
    return pages[cursor] ?? const NotificationPage(items: []);
  }

  @override
  Future<int> unreadCount() => countGate?.future ?? Future.value(count);

  @override
  Future<void> markRead(String id) async {
    markReadCalls++;
    if (failMarkRead) throw Exception('failed');
    await markReadGate?.future;
  }

  @override
  Future<void> markAllRead() async => markAllCalls++;

  @override
  Future<void> publishAnnouncement(String title, String message) async {
    announcementCalls++;
  }
}
