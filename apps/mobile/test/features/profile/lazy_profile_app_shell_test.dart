import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toby_tv/app/theme/app_theme.dart';
import 'package:toby_tv/features/admin/application/admin_controller.dart';
import 'package:toby_tv/features/auth/domain/auth_models.dart';
import 'package:toby_tv/features/catalogue/application/catalogue_controller.dart';
import 'package:toby_tv/features/discovery/application/discovery_controller.dart';
import 'package:toby_tv/features/discovery/domain/discovery_models.dart';
import 'package:toby_tv/features/discovery/presentation/home_screen.dart';
import 'package:toby_tv/features/discovery/presentation/my_list_screen.dart';
import 'package:toby_tv/features/discovery/presentation/search_screen.dart';
import 'package:toby_tv/features/downloads/application/local_download_manager.dart';
import 'package:toby_tv/features/downloads/data/local_download_store.dart';
import 'package:toby_tv/features/downloads/domain/local_download.dart';
import 'package:toby_tv/features/notifications/application/notification_controller.dart';
import 'package:toby_tv/features/notifications/data/notification_repository.dart';
import 'package:toby_tv/features/notifications/domain/notification_models.dart';
import 'package:toby_tv/features/product/application/local_preferences.dart';
import 'package:toby_tv/features/profile/domain/viewing_profile.dart';
import 'package:toby_tv/features/profile/presentation/downloads_screen.dart';
import 'package:toby_tv/features/profile/presentation/more_sheet.dart';
import 'package:toby_tv/features/profile/presentation/profile_app_shell.dart';
import 'package:toby_tv/features/profile/presentation/toby_bottom_navigation.dart';

import '../discovery/discovery_test_repository.dart';

const _user = AuthUser(
  id: 'viewer-1',
  displayName: 'Toby Viewer',
  email: 'viewer@example.com',
);
const _profile = ViewingProfile(id: 'profile-1', name: 'Toby Viewer');

void main() {
  testWidgets('viewer shell starts Home and the global download manager only', (
    tester,
  ) async {
    final repository = _CountingDiscoveryRepository();
    final store = _MemoryDownloadStore();
    var adminAccessRequests = 0;

    await tester.pumpWidget(
      _app(
        repository: repository,
        store: store,
        adminAccess: () async {
          adminAccessRequests++;
          return false;
        },
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(HomeScreen), findsOneWidget);
    expect(find.byType(SearchScreen), findsNothing);
    expect(find.byType(MyListScreen), findsNothing);
    expect(find.byType(DownloadsScreen), findsNothing);
    expect(repository.homeCalls, 1);
    expect(repository.searchCalls, 0);
    expect(repository.myListCalls, 0);
    expect(adminAccessRequests, 0);
    expect(store.loadCalls, 1);
  });

  testWidgets('destinations initialize once and preserve visited state', (
    tester,
  ) async {
    final repository = _CountingDiscoveryRepository();
    final store = _MemoryDownloadStore();

    await tester.pumpWidget(
      _app(
        repository: repository,
        store: store,
        adminAccess: () async => false,
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(_destination('Search'));
    await tester.pumpAndSettle();
    final firstSearchState = tester.state(find.byType(SearchScreen));
    await tester.enterText(
      find.byKey(const ValueKey('catalogue-search-field')),
      'Bunny',
    );
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(repository.searchCalls, 1);

    await tester.tap(_destination('Home'));
    await tester.pumpAndSettle();
    await tester.tap(_destination('Search'));
    await tester.pumpAndSettle();
    expect(tester.state(find.byType(SearchScreen)), same(firstSearchState));
    expect(
      tester
          .widget<TextField>(
            find.byKey(const ValueKey('catalogue-search-field')),
          )
          .controller
          ?.text,
      'Bunny',
    );
    expect(repository.searchCalls, 1);

    await tester.tap(_destination('My List'));
    await tester.pumpAndSettle();
    expect(repository.myListCalls, 1);
    await tester.tap(_destination('Home'));
    await tester.pumpAndSettle();
    await tester.tap(_destination('My List'));
    await tester.pumpAndSettle();
    expect(repository.myListCalls, 1);

    await tester.tap(_destination('Downloads'));
    await tester.pumpAndSettle();
    expect(find.byType(DownloadsScreen), findsOneWidget);
    expect(store.loadCalls, 1);
    await tester.tap(_destination('Home'));
    await tester.pumpAndSettle();
    await tester.tap(_destination('Downloads'));
    await tester.pumpAndSettle();
    expect(find.byType(DownloadsScreen), findsOneWidget);
    expect(store.loadCalls, 1);
    expect(repository.homeCalls, 1);
  });

  testWidgets(
    'Categories preserves the exact Home scroll state and notification request',
    (tester) async {
      final repository = _CountingDiscoveryRepository();
      final notifications = _CountingNotificationRepository();
      await tester.pumpWidget(
        _app(
          repository: repository,
          store: _MemoryDownloadStore(),
          adminAccess: () async => false,
          notifications: notifications,
        ),
      );
      await tester.pumpAndSettle();

      final categories = tester
          .widget<OutlinedButton>(
            find.byKey(const ValueKey('home-categories-button')),
          )
          .onPressed!;
      final homeScroll = find
          .descendant(
            of: find.byKey(const ValueKey('discovery-home-scroll')),
            matching: find.byType(Scrollable),
          )
          .first;
      final originalScrollState = tester.state<ScrollableState>(homeScroll);
      await tester.drag(homeScroll, const Offset(0, -320));
      await tester.pumpAndSettle();
      final originalOffset = originalScrollState.position.pixels;
      expect(originalOffset, greaterThan(0));

      categories();
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('catalogue-category-list')), findsOne);
      await tester.tap(
        find.byKey(const ValueKey('catalogue-categories-close')),
      );
      await tester.pumpAndSettle();

      final restoredScroll = find
          .descendant(
            of: find.byKey(const ValueKey('discovery-home-scroll')),
            matching: find.byType(Scrollable),
          )
          .first;
      expect(
        tester.state<ScrollableState>(restoredScroll),
        originalScrollState,
      );
      expect(originalScrollState.position.pixels, closeTo(originalOffset, 0.1));
      expect(repository.homeCalls, 1);
      expect(notifications.unreadCountCalls, 1);
    },
  );

  testWidgets('More opens before admin access resolves', (tester) async {
    final repository = _CountingDiscoveryRepository();
    final store = _MemoryDownloadStore();
    final adminAccess = Completer<bool>();
    var adminAccessRequests = 0;

    await tester.pumpWidget(
      _app(
        repository: repository,
        store: store,
        adminAccess: () async {
          adminAccessRequests++;
          return adminAccess.future;
        },
      ),
    );
    await tester.pumpAndSettle();
    expect(adminAccessRequests, 0);

    await tester.tap(_destination('More'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(adminAccessRequests, 1);
    expect(find.byType(MoreSheet), findsOneWidget);
    expect(find.text('Manage Profile'), findsOneWidget);
    expect(find.text('Messages'), findsOneWidget);
    expect(find.text('App Settings'), findsOneWidget);
    expect(find.text('Sign Out'), findsOneWidget);
    expect(find.text('Admin'), findsNothing);

    adminAccess.complete(true);
    await tester.pumpAndSettle();
    expect(find.text('Admin'), findsOneWidget);
  });

  testWidgets('unauthorized and failed checks keep ordinary More usable', (
    tester,
  ) async {
    final repository = _CountingDiscoveryRepository();
    final store = _MemoryDownloadStore();
    var failRequest = false;

    await tester.pumpWidget(
      _app(
        repository: repository,
        store: store,
        adminAccess: () async {
          if (failRequest) throw StateError('network unavailable');
          return false;
        },
      ),
    );
    await tester.pumpAndSettle();

    await _openMore(tester);
    expect(find.text('Manage Profile'), findsOneWidget);
    expect(find.text('Admin'), findsNothing);
    Navigator.of(tester.element(find.byType(MoreSheet))).pop();
    await tester.pumpAndSettle();

    failRequest = true;
    await _openMore(tester);
    expect(find.text('Help'), findsOneWidget);
    expect(find.text('Sign Out'), findsOneWidget);
    expect(find.text('Admin'), findsNothing);
  });

  testWidgets('rapid More taps share one in-flight admin check', (
    tester,
  ) async {
    final repository = _CountingDiscoveryRepository();
    final store = _MemoryDownloadStore();
    final adminAccess = Completer<bool>();
    var adminAccessRequests = 0;

    await tester.pumpWidget(
      _app(
        repository: repository,
        store: store,
        adminAccess: () async {
          adminAccessRequests++;
          return adminAccess.future;
        },
      ),
    );
    await tester.pumpAndSettle();

    final navigation = tester.widget<TobyBottomNavigation>(
      find.byType(TobyBottomNavigation),
    );
    navigation.onSelected(4);
    navigation.onSelected(4);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.byType(MoreSheet), findsOneWidget);
    expect(adminAccessRequests, 1);

    adminAccess.complete(false);
    await tester.pumpAndSettle();
    expect(find.text('Admin'), findsNothing);
  });

  testWidgets('closing and reopening More safely shares the session check', (
    tester,
  ) async {
    final repository = _CountingDiscoveryRepository();
    final store = _MemoryDownloadStore();
    final requests = <Completer<bool>>[];

    await tester.pumpWidget(
      _app(
        repository: repository,
        store: store,
        adminAccess: () {
          final request = Completer<bool>();
          requests.add(request);
          return request.future;
        },
      ),
    );
    await tester.pumpAndSettle();

    await _openMore(tester);
    expect(requests, hasLength(1));
    Navigator.of(tester.element(find.byType(MoreSheet))).pop();
    await tester.pumpAndSettle();

    await _openMore(tester);
    expect(requests, hasLength(1));
    requests[0].complete(false);
    await tester.pumpAndSettle();
    expect(find.text('Admin'), findsNothing);

    expect(tester.takeException(), isNull);
  });
}

Widget _app({
  required _CountingDiscoveryRepository repository,
  required _MemoryDownloadStore store,
  required Future<bool> Function() adminAccess,
  NotificationRepository? notifications,
}) => ProviderScope(
  overrides: [
    discoveryRepositoryProvider.overrideWithValue(repository),
    localPreferenceStoreProvider.overrideWithValue(_MemoryPreferences()),
    catalogueControllerProvider.overrideWith(_EmptyCatalogueController.new),
    localDownloadStoreProvider.overrideWithValue(store),
    adminAccessSessionProvider.overrideWithValue((
      'fixture-account',
      'fixture-identity',
    )),
    adminCapabilityLookupProvider.overrideWithValue(adminAccess),
    notificationRepositoryProvider.overrideWithValue(
      notifications ?? _CountingNotificationRepository(),
    ),
  ],
  child: MaterialApp(
    theme: AppTheme.dark,
    home: ProfileAppShell(user: _user, profile: _profile, onSignOut: () {}),
  ),
);

Finder _destination(String label) => find.descendant(
  of: find.byType(TobyBottomNavigation),
  matching: find.text(label),
);

Future<void> _openMore(WidgetTester tester) async {
  await tester.tap(_destination('More'));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 350));
  expect(find.byType(MoreSheet), findsOneWidget);
}

class _CountingDiscoveryRepository extends FakeDiscoveryRepository {
  _CountingDiscoveryRepository() : super(titles: const [testDiscoveryMovie]);

  int myListCalls = 0;

  @override
  Future<DiscoveryPage<MyListItem>> myList({String? cursor, int limit = 20}) {
    myListCalls++;
    return super.myList(cursor: cursor, limit: limit);
  }
}

class _EmptyCatalogueController extends CatalogueController {
  @override
  Future<CatalogueState> build() async =>
      const CatalogueState(items: [], genres: [], filter: CatalogueFilter());
}

class _MemoryDownloadStore implements LocalDownloadStore {
  int loadCalls = 0;

  @override
  bool get supported => true;

  @override
  Future<bool> fileExists(String path) async => false;

  @override
  Future<int?> fileLength(String path) async => null;

  @override
  Future<List<LocalDownloadRecord>> load() async {
    loadCalls++;
    return const [];
  }

  @override
  Future<LocalDownloadByteSink> openPart(
    String recordId, {
    bool append = false,
  }) async => _DiscardingByteSink();

  @override
  Future<int> partLength(String recordId) async => 0;

  @override
  Future<String> promotePart(String recordId) async => '';

  @override
  Future<void> removeFile(String path) async {}

  @override
  Future<void> removePart(String recordId) async {}

  @override
  Future<void> save(List<LocalDownloadRecord> records) async {}
}

class _DiscardingByteSink implements LocalDownloadByteSink {
  @override
  Future<void> add(List<int> bytes) async {}

  @override
  Future<void> close() async {}
}

class _CountingNotificationRepository implements NotificationRepository {
  int unreadCountCalls = 0;

  @override
  Future<NotificationPage> list({String? cursor}) async =>
      const NotificationPage(items: []);

  @override
  Future<int> unreadCount() async {
    unreadCountCalls++;
    return 0;
  }

  @override
  Future<void> markRead(String id) async {}

  @override
  Future<void> markAllRead() async {}

  @override
  Future<void> publishAnnouncement(String title, String message) async {}
}

class _MemoryPreferences implements LocalPreferenceStore {
  final values = <String, Object>{};

  @override
  Future<bool?> getBool(String key) async => values[key] as bool?;

  @override
  Future<String?> getString(String key) async => values[key] as String?;

  @override
  Future<Set<String>> getStringSet(String key) async {
    final value = values[key];
    return value is Set<String> ? {...value} : <String>{};
  }

  @override
  Future<void> setBool(String key, bool value) async => values[key] = value;

  @override
  Future<void> setString(String key, String value) async => values[key] = value;

  @override
  Future<void> setStringSet(String key, Set<String> value) async =>
      values[key] = {...value};
}
