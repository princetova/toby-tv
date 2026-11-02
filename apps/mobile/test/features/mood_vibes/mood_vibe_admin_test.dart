import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toby_tv/features/mood_vibes/application/mood_vibe_controller.dart';
import 'package:toby_tv/features/mood_vibes/data/mood_vibe_repository.dart';
import 'package:toby_tv/features/mood_vibes/domain/mood_vibe_models.dart';
import 'package:toby_tv/features/mood_vibes/presentation/admin_mood_vibes_screen.dart';
import 'package:toby_tv/features/mood_vibes/presentation/admin_title_mood_vibes_panel.dart';

const starter = [
  MoodVibe(
    id: 'vibe-rain',
    emoji: '🌧️',
    label: 'Rainy Night',
    description: 'Moody stories.',
    enabled: true,
    displayOrder: 10,
  ),
  MoodVibe(
    id: 'vibe-mind',
    emoji: '🧠',
    label: 'Mind-Bending',
    description: 'Twists and puzzles.',
    enabled: true,
    displayOrder: 20,
  ),
  MoodVibe(
    id: 'vibe-old',
    emoji: '🌙',
    label: 'Late Night',
    description: null,
    enabled: false,
    displayOrder: 30,
  ),
];

class FakeMoodVibeRepository implements MoodVibeRepository {
  List<MoodVibe> values = [...starter];
  Set<String> selected = {'vibe-rain'};
  int createCalls = 0;
  int updateCalls = 0;
  int replaceCalls = 0;
  String? lastTitleId;

  @override
  Future<List<MoodVibe>> enabledVocabulary() async =>
      values.where((item) => item.enabled).toList(growable: false);

  @override
  Future<MoodVibeTitlePage> titles(
    String vibeId, {
    String? cursor,
    int limit = 20,
  }) => throw UnimplementedError();

  @override
  Future<List<MoodVibe>> adminVocabulary() async => [...values];

  @override
  Future<MoodVibe> create({
    required String emoji,
    required String label,
    required String? description,
    required int displayOrder,
  }) async {
    createCalls++;
    final value = MoodVibe(
      id: 'created-vibe',
      emoji: emoji,
      label: label,
      description: description,
      enabled: true,
      displayOrder: displayOrder,
    );
    values = [...values, value];
    return value;
  }

  @override
  Future<MoodVibe> update(
    String vibeId, {
    required String emoji,
    required String label,
    required String? description,
    required bool enabled,
    required int displayOrder,
  }) async {
    updateCalls++;
    final value = MoodVibe(
      id: vibeId,
      emoji: emoji,
      label: label,
      description: description,
      enabled: enabled,
      displayOrder: displayOrder,
    );
    values = [
      for (final item in values)
        if (item.id == vibeId) value else item,
    ];
    return value;
  }

  @override
  Future<AdminTitleMoodVibes> title(String titleId) async {
    lastTitleId = titleId;
    return AdminTitleMoodVibes(
      titleId: titleId,
      vocabulary: values,
      selectedVibeIds: {...selected},
    );
  }

  @override
  Future<AdminTitleMoodVibes> replaceTitle(
    String titleId,
    Set<String> vibeIds,
  ) async {
    replaceCalls++;
    lastTitleId = titleId;
    selected = {...vibeIds};
    return AdminTitleMoodVibes(
      titleId: titleId,
      vocabulary: values,
      selectedVibeIds: {...selected},
    );
  }
}

Widget app(Widget child, FakeMoodVibeRepository repository) => ProviderScope(
  overrides: [moodVibeRepositoryProvider.overrideWithValue(repository)],
  child: MaterialApp(home: child),
);

void main() {
  testWidgets('Admin vocabulary exposes enabled and disabled definitions', (
    tester,
  ) async {
    final repository = FakeMoodVibeRepository();
    await tester.pumpWidget(app(const AdminMoodVibesScreen(), repository));
    await tester.pumpAndSettle();
    expect(find.text('Mood & Vibes'), findsOneWidget);
    expect(find.text('Rainy Night'), findsOneWidget);
    expect(find.textContaining('Disabled'), findsOneWidget);
  });

  testWidgets('Admin can create a reusable definition once', (tester) async {
    final repository = FakeMoodVibeRepository();
    await tester.pumpWidget(app(const AdminMoodVibesScreen(), repository));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('admin-create-mood-vibe')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('mood-vibe-emoji')), '🔥');
    await tester.enterText(
      find.byKey(const ValueKey('mood-vibe-label')),
      'Adrenaline',
    );
    await tester.enterText(
      find.byKey(const ValueKey('mood-vibe-description')),
      'Fast and tense.',
    );
    await tester.enterText(find.byKey(const ValueKey('mood-vibe-order')), '40');
    await tester.tap(find.byKey(const ValueKey('save-mood-vibe')));
    await tester.pumpAndSettle();
    expect(repository.createCalls, 1);
    expect(find.text('Adrenaline'), findsOneWidget);
  });

  testWidgets('Admin can edit, disable, and reorder a definition', (
    tester,
  ) async {
    final repository = FakeMoodVibeRepository();
    await tester.pumpWidget(app(const AdminMoodVibesScreen(), repository));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Rainy Night'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('mood-vibe-label')),
      'Stormy Night',
    );
    await tester.enterText(find.byKey(const ValueKey('mood-vibe-order')), '80');
    await tester.tap(find.byKey(const ValueKey('mood-vibe-enabled')));
    await tester.tap(find.byKey(const ValueKey('save-mood-vibe')));
    await tester.pumpAndSettle();
    expect(repository.updateCalls, 1);
    expect(find.text('Stormy Night'), findsOneWidget);
    expect(find.textContaining('Order 80 • Disabled'), findsOneWidget);
  });

  testWidgets(
    'Title assignment selects multiple enabled vibes and saves once',
    (tester) async {
      final repository = FakeMoodVibeRepository();
      await tester.pumpWidget(
        app(
          const Scaffold(
            body: SingleChildScrollView(
              child: AdminTitleMoodVibesPanel(titleId: 'movie-a'),
            ),
          ),
          repository,
        ),
      );
      await tester.pumpAndSettle();
      expect(repository.lastTitleId, 'movie-a');
      expect(
        tester
            .widget<CheckboxListTile>(
              find.byKey(const ValueKey('title-mood-vibe-vibe-rain')),
            )
            .value,
        isTrue,
      );
      expect(
        tester
            .widget<CheckboxListTile>(
              find.byKey(const ValueKey('title-mood-vibe-vibe-old')),
            )
            .onChanged,
        isNull,
      );
      await tester.tap(find.byKey(const ValueKey('title-mood-vibe-vibe-mind')));
      await tester.tap(find.byKey(const ValueKey('save-title-mood-vibes')));
      await tester.pumpAndSettle();
      expect(repository.replaceCalls, 1);
      expect(repository.selected, {'vibe-rain', 'vibe-mind'});
    },
  );

  testWidgets(
    'Existing disabled assignment is retained until Admin removes it',
    (tester) async {
      final repository = FakeMoodVibeRepository()..selected.add('vibe-old');
      await tester.pumpWidget(
        app(
          const Scaffold(
            body: SingleChildScrollView(
              child: AdminTitleMoodVibesPanel(titleId: 'movie-b'),
            ),
          ),
          repository,
        ),
      );
      await tester.pumpAndSettle();
      final disabled = find.byKey(const ValueKey('title-mood-vibe-vibe-old'));
      expect(tester.widget<CheckboxListTile>(disabled).value, isTrue);
      expect(tester.widget<CheckboxListTile>(disabled).onChanged, isNotNull);
      await tester.tap(disabled);
      await tester.tap(find.byKey(const ValueKey('save-title-mood-vibes')));
      await tester.pumpAndSettle();
      expect(repository.selected, {'vibe-rain'});
    },
  );
}
