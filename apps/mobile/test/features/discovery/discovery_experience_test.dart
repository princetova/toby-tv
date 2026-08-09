import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toby_tv/app/theme/app_theme.dart';
import 'package:toby_tv/features/discovery/application/discovery_controller.dart';
import 'package:toby_tv/features/discovery/application/playback_progress_coordinator.dart';
import 'package:toby_tv/features/discovery/domain/discovery_models.dart';
import 'package:toby_tv/features/discovery/presentation/continue_watching_screen.dart';
import 'package:toby_tv/features/discovery/presentation/home_screen.dart';
import 'package:toby_tv/features/discovery/presentation/my_list_screen.dart';
import 'package:toby_tv/features/discovery/presentation/search_screen.dart';
import 'package:toby_tv/features/profile/domain/viewing_profile.dart';

import 'discovery_test_repository.dart';

const profile = ViewingProfile(id: 'profile-1', name: 'Toby Viewer');

void main() {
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
    expect(find.text('In My List'), findsOneWidget);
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
    final repository = FakeDiscoveryRepository();
    await tester.pumpWidget(_app(repository, const SearchScreen()));
    await tester.pumpAndSettle();

    expect(find.text('Find your next watch'), findsOneWidget);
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
    expect(find.text('No matching titles'), findsOneWidget);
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
    expect(find.text('Save something for later'), findsOneWidget);
    await tester.tap(find.text('Explore TOBY TV'));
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

  for (final testCase in [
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
}) => ProviderScope(
  overrides: [discoveryRepositoryProvider.overrideWithValue(repository)],
  child: MaterialApp(
    theme: AppTheme.dark,
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(
        context,
      ).copyWith(textScaler: TextScaler.linear(textScale)),
      child: child!,
    ),
    home: home,
  ),
);

void _noop() {}
