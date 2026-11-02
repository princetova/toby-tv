import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toby_tv/app/theme/app_theme.dart';
import 'package:toby_tv/features/catalogue/application/catalogue_controller.dart';
import 'package:toby_tv/features/mood_vibes/application/mood_vibe_controller.dart';
import 'package:toby_tv/features/mood_vibes/data/mood_vibe_repository.dart';
import 'package:toby_tv/features/mood_vibes/domain/mood_vibe_models.dart';
import 'package:toby_tv/features/mood_vibes/presentation/mood_vibe_discovery_screen.dart';

import '../catalogue/catalogue_test_repository.dart';
import '../../support/ui_capture.dart';

const rain = MoodVibe(
  id: 'vibe-rain',
  emoji: '🌧️',
  label: 'Rainy Night',
  description: 'Moody stories for a quiet night.',
  enabled: true,
  displayOrder: 10,
);
const mind = MoodVibe(
  id: 'vibe-mind',
  emoji: '🧠',
  label: 'Mind-Bending',
  description: 'Twists, puzzles, and strange worlds.',
  enabled: true,
  displayOrder: 20,
);

typedef TitlesHandler =
    Future<MoodVibeTitlePage> Function(String vibeId, String? cursor);

class FakeMoodVibeDiscoveryRepository implements MoodVibeRepository {
  FakeMoodVibeDiscoveryRepository({
    this.vocabulary = const [rain, mind],
    TitlesHandler? onTitles,
  }) : onTitles =
           onTitles ??
           ((vibeId, cursor) async => MoodVibeTitlePage(
             vibe: vibeId == mind.id ? mind : rain,
             items: const [bigBuckBunny],
           ));

  List<MoodVibe> vocabulary;
  TitlesHandler onTitles;
  int vocabularyCalls = 0;
  int titlesCalls = 0;

  @override
  Future<List<MoodVibe>> enabledVocabulary() async {
    vocabularyCalls++;
    return vocabulary.where((item) => item.enabled).toList(growable: false);
  }

  @override
  Future<MoodVibeTitlePage> titles(
    String vibeId, {
    String? cursor,
    int limit = 20,
  }) {
    titlesCalls++;
    return onTitles(vibeId, cursor);
  }

  @override
  Future<List<MoodVibe>> adminVocabulary() => throw UnimplementedError();

  @override
  Future<MoodVibe> create({
    required String emoji,
    required String label,
    required String? description,
    required int displayOrder,
  }) => throw UnimplementedError();

  @override
  Future<MoodVibe> update(
    String vibeId, {
    required String emoji,
    required String label,
    required String? description,
    required bool enabled,
    required int displayOrder,
  }) => throw UnimplementedError();

  @override
  Future<AdminTitleMoodVibes> title(String titleId) =>
      throw UnimplementedError();

  @override
  Future<AdminTitleMoodVibes> replaceTitle(
    String titleId,
    Set<String> vibeIds,
  ) => throw UnimplementedError();
}

Widget testApp(Widget child, FakeMoodVibeDiscoveryRepository repository) =>
    ProviderScope(
      overrides: [
        moodVibeRepositoryProvider.overrideWithValue(repository),
        catalogueRepositoryProvider.overrideWithValue(
          FakeCatalogueRepository(items: const [bigBuckBunny, lumenDrift]),
        ),
      ],
      child: MaterialApp(
        theme: AppTheme.dark,
        builder: captureBuilder,
        home: child,
      ),
    );

void main() {
  testWidgets('Home entry opens the enabled Mood & Vibe browser', (
    tester,
  ) async {
    prepareUiCapture(tester);
    final repository = FakeMoodVibeDiscoveryRepository();
    await tester.pumpWidget(
      testApp(
        const Scaffold(body: MoodVibeHomeEntry(ownerKey: 'profile-a')),
        repository,
      ),
    );
    expect(repository.vocabularyCalls, 0);
    await tester.tap(find.byKey(const ValueKey('home-mood-vibe-entry')));
    await tester.pumpAndSettle();
    expect(find.text('Mood & Vibes'), findsOneWidget);
    expect(find.text('Rainy Night'), findsOneWidget);
    expect(find.text('Mind-Bending'), findsOneWidget);
    expect(repository.vocabularyCalls, 1);
    await captureUi(tester, 'mood-browser');
  });

  testWidgets('Vocabulary error exposes Retry without affecting Home', (
    tester,
  ) async {
    var fail = true;
    final repository = FakeMoodVibeDiscoveryRepository();
    repository.vocabulary = [];
    repository.onTitles = (vibeId, cursor) => throw UnimplementedError();
    final wrapper = _VocabularyFailureRepository(repository, () => fail);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [moodVibeRepositoryProvider.overrideWithValue(wrapper)],
        child: MaterialApp(
          theme: AppTheme.dark,
          home: const MoodVibeBrowserScreen(ownerKey: 'profile-a'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('We couldn’t load your moods'), findsOneWidget);
    fail = false;
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.text('Rainy Night'), findsOneWidget);
  });

  testWidgets('Selecting a vibe opens its bounded result experience', (
    tester,
  ) async {
    final repository = FakeMoodVibeDiscoveryRepository();
    await tester.pumpWidget(
      testApp(const MoodVibeBrowserScreen(ownerKey: 'profile-a'), repository),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('mood-vibe-vibe-rain')));
    await tester.pumpAndSettle();
    expect(find.text('🌧️ Rainy Night'), findsOneWidget);
    expect(find.text('Big Buck Bunny'), findsOneWidget);
  });

  testWidgets('Empty results remain truthful and offer another mood', (
    tester,
  ) async {
    final repository = FakeMoodVibeDiscoveryRepository(
      onTitles: (vibeId, cursor) async =>
          const MoodVibeTitlePage(vibe: rain, items: []),
    );
    await tester.pumpWidget(
      testApp(
        const MoodVibeResultsScreen(ownerKey: 'profile-a', initialVibe: rain),
        repository,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Nothing matches this vibe right now.'), findsOneWidget);
    expect(find.text('Try another mood.'), findsOneWidget);
  });

  testWidgets('Pagination preserves rows and deduplicates overlap', (
    tester,
  ) async {
    final repository = FakeMoodVibeDiscoveryRepository(
      onTitles: (vibeId, cursor) async => cursor == null
          ? const MoodVibeTitlePage(
              vibe: rain,
              items: [bigBuckBunny],
              nextCursor: 'next',
            )
          : const MoodVibeTitlePage(
              vibe: rain,
              items: [bigBuckBunny, lumenDrift],
            ),
    );
    await tester.pumpWidget(
      testApp(
        const MoodVibeResultsScreen(ownerKey: 'profile-a', initialVibe: rain),
        repository,
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('mood-vibe-load-more')));
    await tester.pumpAndSettle();
    expect(find.text('Big Buck Bunny'), findsOneWidget);
    expect(find.text('Lumen Drift'), findsOneWidget);
    expect(repository.titlesCalls, 2);
  });

  testWidgets('Movie selection hands off and retains result state', (
    tester,
  ) async {
    final repository = FakeMoodVibeDiscoveryRepository();
    String? openedSlug;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          moodVibeRepositoryProvider.overrideWithValue(repository),
          catalogueRepositoryProvider.overrideWithValue(
            FakeCatalogueRepository(items: const [bigBuckBunny, lumenDrift]),
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.dark,
          home: Builder(
            builder: (context) => MoodVibeResultsScreen(
              ownerKey: 'profile-a',
              initialVibe: rain,
              onOpenTitle: (title) {
                openedSlug = title.slug;
                Navigator.of(context).push<void>(
                  MaterialPageRoute(
                    builder: (_) => const Scaffold(
                      body: Text('Existing Movie Details route'),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Big Buck Bunny'));
    await tester.pumpAndSettle();
    expect(openedSlug, 'big-buck-bunny');
    expect(find.text('Existing Movie Details route'), findsOneWidget);
    Navigator.of(
      tester.element(find.text('Existing Movie Details route')),
    ).pop();
    await tester.pumpAndSettle();
    expect(find.text('Big Buck Bunny'), findsOneWidget);
    expect(repository.titlesCalls, 1);
  });

  testWidgets('Old owner response cannot repaint a new owner result screen', (
    tester,
  ) async {
    final oldOwner = Completer<MoodVibeTitlePage>();
    var call = 0;
    final repository = FakeMoodVibeDiscoveryRepository(
      onTitles: (vibeId, cursor) {
        call++;
        if (call == 1) return oldOwner.future;
        return Future.value(
          const MoodVibeTitlePage(vibe: mind, items: [lumenDrift]),
        );
      },
    );
    await tester.pumpWidget(
      testApp(
        const MoodVibeResultsScreen(
          key: ValueKey('owner-a'),
          ownerKey: 'profile-a',
          initialVibe: rain,
        ),
        repository,
      ),
    );
    await tester.pump();
    await tester.pumpWidget(
      testApp(
        const MoodVibeResultsScreen(
          key: ValueKey('owner-b'),
          ownerKey: 'profile-b',
          initialVibe: mind,
        ),
        repository,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Lumen Drift'), findsOneWidget);
    oldOwner.complete(
      const MoodVibeTitlePage(vibe: rain, items: [bigBuckBunny]),
    );
    await tester.pumpAndSettle();
    expect(find.text('Lumen Drift'), findsOneWidget);
    expect(find.text('Big Buck Bunny'), findsNothing);
  });

  testWidgets('Browser remains overflow-safe on a small large-text screen', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 480);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final repository = FakeMoodVibeDiscoveryRepository();
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(textScaler: TextScaler.linear(1.6)),
        child: testApp(
          const MoodVibeBrowserScreen(ownerKey: 'profile-a'),
          repository,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(
      find.byKey(const PageStorageKey('mood-vibe-browser-grid')),
      findsOneWidget,
    );
    await tester.scrollUntilVisible(find.text('Rainy Night'), 200);
    await tester.pumpAndSettle();
    expect(find.text('Rainy Night').hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

class _VocabularyFailureRepository implements MoodVibeRepository {
  _VocabularyFailureRepository(this.delegate, this.shouldFail);

  final FakeMoodVibeDiscoveryRepository delegate;
  final bool Function() shouldFail;

  @override
  Future<List<MoodVibe>> enabledVocabulary() {
    if (shouldFail()) throw StateError('offline');
    return Future.value(const [rain]);
  }

  @override
  Future<MoodVibeTitlePage> titles(
    String vibeId, {
    String? cursor,
    int limit = 20,
  }) => delegate.titles(vibeId, cursor: cursor, limit: limit);

  @override
  Future<List<MoodVibe>> adminVocabulary() => delegate.adminVocabulary();

  @override
  Future<MoodVibe> create({
    required String emoji,
    required String label,
    required String? description,
    required int displayOrder,
  }) => delegate.create(
    emoji: emoji,
    label: label,
    description: description,
    displayOrder: displayOrder,
  );

  @override
  Future<MoodVibe> update(
    String vibeId, {
    required String emoji,
    required String label,
    required String? description,
    required bool enabled,
    required int displayOrder,
  }) => delegate.update(
    vibeId,
    emoji: emoji,
    label: label,
    description: description,
    enabled: enabled,
    displayOrder: displayOrder,
  );

  @override
  Future<AdminTitleMoodVibes> title(String titleId) => delegate.title(titleId);

  @override
  Future<AdminTitleMoodVibes> replaceTitle(
    String titleId,
    Set<String> vibeIds,
  ) => delegate.replaceTitle(titleId, vibeIds);
}
