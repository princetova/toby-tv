import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toby_tv/app/theme/app_theme.dart';
import 'package:toby_tv/features/catalogue/application/catalogue_controller.dart';
import 'package:toby_tv/features/auth/domain/auth_models.dart';
import 'package:toby_tv/features/comments/application/comment_controller.dart';
import 'package:toby_tv/features/catalogue/presentation/movie_details_screen.dart';
import 'package:toby_tv/features/catalogue/presentation/series_details_screen.dart';
import 'package:toby_tv/features/discovery/application/discovery_controller.dart';
import 'package:toby_tv/features/discovery/application/playback_progress_coordinator.dart';
import 'package:toby_tv/features/discovery/domain/discovery_models.dart';
import 'package:toby_tv/features/discovery/presentation/continue_watching_screen.dart';
import 'package:toby_tv/features/discovery/presentation/home_screen.dart';
import 'package:toby_tv/features/discovery/presentation/my_list_screen.dart';
import 'package:toby_tv/features/discovery/presentation/search_screen.dart';
import 'package:toby_tv/features/profile/domain/viewing_profile.dart';
import 'package:toby_tv/features/notifications/application/notification_controller.dart';
import 'package:toby_tv/features/notifications/data/notification_repository.dart';
import 'package:toby_tv/features/notifications/domain/notification_models.dart';
import 'package:toby_tv/features/product/application/local_preferences.dart';

import '../catalogue/catalogue_test_repository.dart';
import '../comments/comment_test_repository.dart';
import 'discovery_test_repository.dart';
import '../../support/ui_capture.dart';

const profile = ViewingProfile(id: 'profile-1', name: 'Toby Viewer');

void main() {
  testWidgets('Home shows initial loading only while no data exists', (
    tester,
  ) async {
    final gate = Completer<void>();
    final repository = FakeDiscoveryRepository(homeGate: gate);
    await tester.pumpWidget(
      _app(
        repository,
        const HomeScreen(
          profile: profile,
          onShowMyList: _noop,
          onShowContinueWatching: _noop,
        ),
      ),
    );
    await tester.pump();

    expect(find.text('Loading TOBY TV'), findsOneWidget);
    expect(find.byKey(const ValueKey('discovery-home-scroll')), findsNothing);
    expect(repository.homeCalls, 1);

    gate.complete();
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('discovery-home-scroll')), findsOneWidget);
  });

  testWidgets(
    'Home reserves the offline state for a real connectivity failure',
    (tester) async {
      final gate = Completer<void>();
      final repository = FakeDiscoveryRepository(homeGate: gate)
        ..failHome = true
        ..homeError = const AuthApiException(
          code: 'NETWORK_OFFLINE',
          message: 'Unable to reach TOBY TV.',
        );
      await tester.pumpWidget(
        _app(
          repository,
          const HomeScreen(
            profile: profile,
            onShowMyList: _noop,
            onShowContinueWatching: _noop,
          ),
        ),
      );
      await tester.pump();
      gate.complete();
      await tester.pumpAndSettle();
      expect(find.text('Home is offline'), findsOneWidget);
    },
  );

  testWidgets('Home does not call a server error offline', (tester) async {
    final gate = Completer<void>();
    final repository = FakeDiscoveryRepository(homeGate: gate)
      ..failHome = true
      ..homeError = const AuthApiException(
        code: 'HTTP_500',
        message: 'Service unavailable.',
        statusCode: 500,
      );
    await tester.pumpWidget(
      _app(
        repository,
        const HomeScreen(
          profile: profile,
          onShowMyList: _noop,
          onShowContinueWatching: _noop,
        ),
      ),
    );
    await tester.pump();
    gate.complete();
    await tester.pumpAndSettle();

    expect(find.text('Home is temporarily unavailable'), findsOneWidget);
    expect(find.text('Home is offline'), findsNothing);
  });

  testWidgets('Home renders an explicit empty catalogue state', (tester) async {
    await tester.pumpWidget(
      _app(
        FakeDiscoveryRepository(titles: const []),
        const HomeScreen(
          profile: profile,
          onShowMyList: _noop,
          onShowContinueWatching: _noop,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Your home is ready for stories'), findsOneWidget);
    expect(
      find.text('Published movies and series will appear here.'),
      findsOneWidget,
    );
    expect(find.text('Refresh'), findsOneWidget);
  });

  testWidgets(
    'loaded Home survives Movie Details navigation without another Home request',
    (tester) async {
      final discoveryRepository = FakeDiscoveryRepository();
      final detailsGate = Completer<void>();
      final catalogueRepository = FakeCatalogueRepository(
        items: const [testDiscoveryMovie],
        movieGate: detailsGate,
      );
      await tester.pumpWidget(
        _app(
          discoveryRepository,
          const HomeScreen(
            profile: profile,
            onShowMyList: _noop,
            onShowContinueWatching: _noop,
          ),
          catalogueRepository: catalogueRepository,
        ),
      );
      await tester.pumpAndSettle();

      expect(discoveryRepository.homeCalls, 1);
      await tester.scrollUntilVisible(
        find.text('Recently Added'),
        300,
        scrollable: find
            .descendant(
              of: find.byKey(const ValueKey('discovery-home-scroll')),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.byKey(const ValueKey('catalogue-home-title-big-buck-bunny')),
      );
      await tester.pumpAndSettle();
      tester
          .widget<InkWell>(
            find.byKey(const ValueKey('catalogue-home-title-big-buck-bunny')),
          )
          .onTap!();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      expect(find.byType(MovieDetailsScreen), findsOneWidget);
      expect(find.text('Big Buck Bunny'), findsWidgets);
      expect(
        find.byKey(const ValueKey('movie-details-synopsis')),
        findsOneWidget,
      );
      expect(find.text('Checking availability…'), findsOneWidget);
      expect(catalogueRepository.movieCalls, 1);
      expect(discoveryRepository.homeCalls, 1);

      detailsGate.complete();
      await tester.pumpAndSettle();
      expect(find.text('Play'), findsOneWidget);

      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();

      expect(find.byType(MovieDetailsScreen), findsNothing);
      expect(
        find.byKey(const ValueKey('discovery-home-scroll')),
        findsOneWidget,
      );
      expect(find.text('Big Buck Bunny'), findsWidgets);
      expect(discoveryRepository.homeCalls, 1);
      expect(catalogueRepository.movieCalls, 1);
    },
  );

  testWidgets('Home Series cards open Series Details', (tester) async {
    final discoveryRepository = FakeDiscoveryRepository(
      titles: const [testDiscoverySeries],
    );
    final catalogueRepository = FakeCatalogueRepository(
      items: const [testDiscoverySeries],
    );
    await tester.pumpWidget(
      _app(
        discoveryRepository,
        const HomeScreen(
          profile: profile,
          onShowMyList: _noop,
          onShowContinueWatching: _noop,
        ),
        catalogueRepository: catalogueRepository,
      ),
    );
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.text('Recently Added'),
      300,
      scrollable: find
          .descendant(
            of: find.byKey(const ValueKey('discovery-home-scroll')),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.ensureVisible(
      find.byKey(const ValueKey('catalogue-home-title-atlas-station')),
    );
    tester
        .widget<InkWell>(
          find.byKey(const ValueKey('catalogue-home-title-atlas-station')),
        )
        .onTap!();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.byType(SeriesDetailsScreen), findsOneWidget);
    expect(catalogueRepository.seriesCalls, 1);
    expect(discoveryRepository.homeCalls, 1);
  });

  testWidgets(
    'concurrent background refreshes share one request and preserve prior data on failure',
    (tester) async {
      final repository = FakeDiscoveryRepository();
      await tester.pumpWidget(
        _app(
          repository,
          const HomeScreen(
            profile: profile,
            onShowMyList: _noop,
            onShowContinueWatching: _noop,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(repository.homeCalls, 1);

      final gate = Completer<void>();
      repository.homeGate = gate;
      final container = ProviderScope.containerOf(
        tester.element(find.byType(HomeScreen)),
      );
      final controller = container.read(homeDiscoveryProvider.notifier);
      final firstRefresh = controller.retry();
      final secondRefresh = controller.retry();
      await tester.pump();

      expect(repository.homeCalls, 2);
      expect(find.text('Loading TOBY TV'), findsNothing);
      expect(
        find.byKey(const ValueKey('discovery-home-scroll')),
        findsOneWidget,
      );

      gate.complete();
      await Future.wait([firstRefresh, secondRefresh]);
      await tester.pump();
      expect(repository.homeCalls, 2);

      repository
        ..homeGate = null
        ..failHome = true;
      await controller.retry();
      await tester.pump();

      expect(repository.homeCalls, 3);
      expect(find.text('Home is offline'), findsNothing);
      expect(
        find.byKey(const ValueKey('discovery-home-scroll')),
        findsOneWidget,
      );
      expect(find.text('Big Buck Bunny'), findsWidgets);
    },
  );

  testWidgets('Home renders honest rails and toggles My List', (tester) async {
    final repository = FakeDiscoveryRepository();
    await tester.pumpWidget(
      _app(
        repository,
        const HomeScreen(
          profile: profile,
          onShowMyList: _noop,
          onShowContinueWatching: _noop,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('discovery-home-scroll')), findsOneWidget);
    expect(find.text('Big Buck Bunny'), findsWidgets);
    expect(find.text('Continue Watching'), findsNothing);

    await tester.ensureVisible(
      find.byKey(const ValueKey('catalogue-hero-my-list')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('catalogue-hero-my-list')));
    await tester.pumpAndSettle();
    expect(repository.savedIds, contains(testDiscoveryMovie.id));
    expect(
      find.byTooltip('Remove Big Buck Bunny from My List'),
      findsOneWidget,
    );
    await tester.scrollUntilVisible(
      find.text('Recently Added'),
      300,
      scrollable: find
          .descendant(
            of: find.byKey(const ValueKey('discovery-home-scroll')),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    expect(find.text('Recently Added'), findsOneWidget);
  });

  testWidgets('Search debounces server requests and renders result states', (
    tester,
  ) async {
    prepareUiCapture(tester);
    final repository = FakeDiscoveryRepository();
    await tester.pumpWidget(_app(repository, const SearchScreen()));
    await tester.pumpAndSettle();

    expect(find.text('Search TOBY TV'), findsOneWidget);
    await captureUi(tester, 'search');
    await tester.enterText(
      find.byKey(const ValueKey('catalogue-search-field')),
      'Big Buck',
    );
    await tester.pump(const Duration(milliseconds: 349));
    expect(repository.searchCalls, 0);
    await tester.pump(const Duration(milliseconds: 1));
    await tester.pumpAndSettle();

    expect(repository.searchCalls, 1);
    expect(
      find.byKey(const ValueKey('catalogue-search-results')),
      findsOneWidget,
    );
    expect(find.text('Big Buck Bunny'), findsOneWidget);

    await tester.enterText(
      find.byKey(const ValueKey('catalogue-search-field')),
      'missing title',
    );
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    expect(find.text('No matches for “missing title”'), findsOneWidget);
  });

  testWidgets('Search opens Movie and preserves its query after back', (
    tester,
  ) async {
    final repository = FakeDiscoveryRepository(
      titles: const [testDiscoveryMovie],
    );
    await tester.pumpWidget(
      _app(
        repository,
        const SearchScreen(),
        catalogueRepository: FakeCatalogueRepository(
          items: const [bigBuckBunny],
        ),
      ),
    );
    await tester.pumpAndSettle();
    final field = find.byKey(const ValueKey('catalogue-search-field'));
    await tester.enterText(field, 'Big Buck');
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();

    await tester.tap(
      find.byKey(const ValueKey('discovery-title-big-buck-bunny')),
    );
    await tester.pumpAndSettle();
    expect(find.byType(MovieDetailsScreen), findsOneWidget);

    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(field).controller!.text, 'Big Buck');
    expect(find.text('Big Buck Bunny'), findsOneWidget);
  });

  testWidgets('Search opens Series details with the correct slug', (
    tester,
  ) async {
    final repository = FakeDiscoveryRepository(
      titles: const [testDiscoverySeries],
    );
    final catalogue = FakeCatalogueRepository(items: const [atlasStation]);
    await tester.pumpWidget(
      _app(repository, const SearchScreen(), catalogueRepository: catalogue),
    );
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('catalogue-search-field')),
      'Atlas',
    );
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();

    await tester.tap(
      find.byKey(const ValueKey('discovery-title-atlas-station')),
    );
    await tester.pumpAndSettle();

    expect(find.byType(SeriesDetailsScreen), findsOneWidget);
    expect(catalogue.seriesCalls, 1);
  });

  testWidgets('rapid Search result taps push only one details route', (
    tester,
  ) async {
    final observer = _CountingNavigatorObserver();
    await tester.pumpWidget(
      _app(
        FakeDiscoveryRepository(titles: const [testDiscoveryMovie]),
        const SearchScreen(),
        catalogueRepository: FakeCatalogueRepository(
          items: const [bigBuckBunny],
        ),
        navigatorObservers: [observer],
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('catalogue-search-field')),
      'Big Buck',
    );
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    final initialPushes = observer.pushCount;
    final result = find.byKey(const ValueKey('discovery-title-big-buck-bunny'));

    final onTap = tester.widget<InkWell>(result).onTap!;
    onTap();
    onTap();
    await tester.pumpAndSettle();

    expect(observer.pushCount, initialPushes + 1);
    expect(find.byType(MovieDetailsScreen), findsOneWidget);
  });

  testWidgets('My List supports empty navigation and remove', (tester) async {
    final repository = FakeDiscoveryRepository()
      ..savedIds.add(testDiscoveryMovie.id);
    var explored = false;
    await tester.pumpWidget(
      _app(repository, MyListScreen(onExplore: () => explored = true)),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('my-list-grid')), findsOneWidget);
    await tester.tap(find.byTooltip('Remove Big Buck Bunny'));
    await tester.pumpAndSettle();
    expect(find.text('Your list is empty'), findsOneWidget);
    await tester.tap(find.text('Browse titles'));
    expect(explored, isTrue);
  });

  testWidgets('Continue Watching removes history after confirmation', (
    tester,
  ) async {
    final repository = FakeDiscoveryRepository()
      ..progressItems.add(
        ContinueWatchingItem(
          id: 'progress-1',
          title: testDiscoveryMovie,
          positionSeconds: 90,
          durationSeconds: 600,
          completed: false,
          lastWatchedAt: DateTime.utc(2026, 8, 9),
        ),
      );
    await tester.pumpWidget(_app(repository, const ContinueWatchingScreen()));
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('continue-watching-list')),
      findsOneWidget,
    );
    await tester.tap(find.byTooltip('Remove Big Buck Bunny'));
    await tester.pumpAndSettle();
    expect(find.text('Remove viewing progress?'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Remove'));
    await tester.pumpAndSettle();
    expect(repository.progressItems, isEmpty);
    expect(find.text('Nothing waiting to resume'), findsOneWidget);
  });

  testWidgets('failed Continue Watching removal preserves the item', (
    tester,
  ) async {
    final repository = FakeDiscoveryRepository()
      ..progressItems.add(
        ContinueWatchingItem(
          id: 'progress-1',
          title: testDiscoveryMovie,
          positionSeconds: 90,
          durationSeconds: 600,
          completed: false,
          lastWatchedAt: DateTime.utc(2026, 8, 9),
        ),
      )
      ..failRemoveProgress = true;
    await tester.pumpWidget(_app(repository, const ContinueWatchingScreen()));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Remove Big Buck Bunny'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Remove'));
    await tester.pumpAndSettle();

    expect(find.text('Big Buck Bunny'), findsOneWidget);
    expect(find.text("Couldn't remove this title. Try again."), findsOneWidget);
    expect(repository.progressItems, hasLength(1));
  });

  for (final testCase in [
    (const Size(320, 568), 1.0),
    (const Size(393, 852), 1.0),
    (const Size(430, 932), 1.0),
    (const Size(393, 852), 2.0),
  ]) {
    testWidgets(
      'Home remains responsive at ${testCase.$1} and ${testCase.$2}x text',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = testCase.$1;
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetPhysicalSize);
        await tester.pumpWidget(
          _app(
            FakeDiscoveryRepository(),
            const HomeScreen(
              profile: profile,
              onShowMyList: _noop,
              onShowContinueWatching: _noop,
            ),
            textScale: testCase.$2,
          ),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('discovery-home-scroll')),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets(
    'progress saves are throttled and forced saves use latest state',
    (tester) async {
      final saved = <Duration>[];
      final coordinator = PlaybackProgressCoordinator(
        interval: const Duration(milliseconds: 100),
        save: (position, _) async => saved.add(position),
      );
      addTearDown(coordinator.dispose);

      coordinator.observe(
        const Duration(seconds: 31),
        const Duration(minutes: 10),
      );
      coordinator.observe(
        const Duration(seconds: 40),
        const Duration(minutes: 10),
      );
      await tester.pump(const Duration(milliseconds: 99));
      expect(saved, isEmpty);
      await tester.pump(const Duration(milliseconds: 1));
      await tester.pump();
      expect(saved, [const Duration(seconds: 40)]);

      coordinator.observe(
        const Duration(seconds: 55),
        const Duration(minutes: 10),
      );
      await coordinator.forceSave();
      expect(saved.last, const Duration(seconds: 55));
    },
  );
}

Widget _app(
  FakeDiscoveryRepository repository,
  Widget home, {
  double textScale = 1,
  FakeCatalogueRepository? catalogueRepository,
  List<NavigatorObserver> navigatorObservers = const [],
}) => ProviderScope(
  overrides: [
    homeDiscoveryOwnerProvider.overrideWithValue('test-account'),
    discoveryRepositoryProvider.overrideWithValue(repository),
    commentRepositoryProvider.overrideWithValue(FakeCommentRepository()),
    notificationRepositoryProvider.overrideWithValue(
      const _EmptyNotificationRepository(),
    ),
    localPreferenceStoreProvider.overrideWithValue(_MemoryPreferences()),
    if (catalogueRepository != null)
      catalogueRepositoryProvider.overrideWithValue(catalogueRepository),
  ],
  child: MaterialApp(
    theme: AppTheme.dark,
    navigatorObservers: navigatorObservers,
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(
        context,
      ).copyWith(textScaler: TextScaler.linear(textScale)),
      child: captureBuilder(context, child),
    ),
    home: home,
  ),
);

void _noop() {}

class _CountingNavigatorObserver extends NavigatorObserver {
  int pushCount = 0;

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    pushCount++;
    super.didPush(route, previousRoute);
  }
}

class _EmptyNotificationRepository implements NotificationRepository {
  const _EmptyNotificationRepository();

  @override
  Future<NotificationPage> list({String? cursor}) async =>
      const NotificationPage(items: []);

  @override
  Future<int> unreadCount() async => 0;

  @override
  Future<void> markRead(String id) async {}

  @override
  Future<void> markAllRead() async {}

  @override
  Future<void> publishAnnouncement(String title, String message) async {}
}

class _MemoryPreferences implements LocalPreferenceStore {
  final _strings = <String, String>{};

  @override
  Future<bool?> getBool(String key) async => null;

  @override
  Future<String?> getString(String key) async => _strings[key];

  @override
  Future<Set<String>> getStringSet(String key) async => const <String>{};

  @override
  Future<void> setBool(String key, bool value) async {}

  @override
  Future<void> setString(String key, String value) async =>
      _strings[key] = value;

  @override
  Future<void> setStringSet(String key, Set<String> value) async {}
}
