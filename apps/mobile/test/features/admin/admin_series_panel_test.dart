import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toby_tv/app/theme/app_theme.dart';
import 'package:toby_tv/features/admin/application/admin_controller.dart';
import 'package:toby_tv/features/admin/data/admin_repository.dart';
import 'package:toby_tv/features/admin/domain/admin_models.dart';
import 'package:toby_tv/features/admin/presentation/admin_series_panel.dart';

void main() {
  testWidgets(
    'series panel lists ordered episodes and exposes episode ingestion',
    (tester) async {
      final repository = _FakeSeriesRepository(seasonsValue: [_season()]);
      await tester.pumpWidget(_app(repository));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('admin-series-panel')), findsOneWidget);
      expect(
        find.textContaining('Series media is uploaded from each episode'),
        findsOneWidget,
      );
      expect(find.text('Season 1 — Season 1'), findsOneWidget);
      await tester.tap(find.text('Season 1 — Season 1'));
      await tester.pumpAndSettle();
      expect(find.text('Episode 1 — Dream'), findsOneWidget);
      await tester.tap(find.text('Episode 1 — Dream'));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('admin-media-ingestion-panel')),
        findsOneWidget,
      );
      expect(repository.currentEpisodeCalls, 1);
    },
  );

  testWidgets('add season submits entered season metadata', (tester) async {
    final repository = _FakeSeriesRepository();
    await tester.pumpWidget(_app(repository));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('admin-add-season')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('admin-season-number')),
      '1',
    );
    await tester.enterText(
      find.byKey(const ValueKey('admin-season-title')),
      'Season 1',
    );
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(repository.createdSeason, {'seasonNumber': 1, 'title': 'Season 1'});
  });

  testWidgets('add season rejects a non-positive or non-numeric season number', (
    tester,
  ) async {
    final repository = _FakeSeriesRepository();
    await tester.pumpWidget(_app(repository));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('admin-add-season')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('admin-season-number')),
      'S1E1',
    );
    await tester.enterText(
      find.byKey(const ValueKey('admin-season-title')),
      'Season 1',
    );
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(find.text('Enter a valid season number'), findsOneWidget);
    expect(repository.createdSeason, isNull);
  });

  testWidgets(
    'season availability remains optional but is sent when provided',
    (tester) async {
      final repository = _FakeSeriesRepository();
      await tester.pumpWidget(_app(repository));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('admin-add-season')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('admin-season-number')),
        '1',
      );
      await tester.enterText(
        find.byKey(const ValueKey('admin-season-title')),
        'Season 1',
      );
      await tester.enterText(
        find.byType(TextField).at(3),
        '2026-09-24T00:00:00.000Z',
      );
      await tester.enterText(
        find.byType(TextField).at(4),
        '2026-10-24T00:00:00.000Z',
      );
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      expect(repository.createdSeason, {
        'seasonNumber': 1,
        'title': 'Season 1',
        'availableFrom': '2026-09-24T00:00:00.000Z',
        'availableUntil': '2026-10-24T00:00:00.000Z',
      });
    },
  );

  testWidgets('add episode submits metadata inside its owning season', (
    tester,
  ) async {
    final repository = _FakeSeriesRepository(
      seasonsValue: [_season(episodes: const [])],
    );
    await tester.pumpWidget(_app(repository));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Season 1 — Season 1'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('admin-add-episode-season-1')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('admin-episode-number')),
      '1',
    );
    await tester.enterText(
      find.byKey(const ValueKey('admin-episode-title')),
      'Dream',
    );
    await tester.enterText(find.byType(TextField).at(2), 'Episode synopsis');
    await tester.enterText(find.byType(TextField).at(3), '24');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(repository.createdEpisode, {
      'episodeNumber': 1,
      'title': 'Dream',
      'synopsis': 'Episode synopsis',
      'runtimeMinutes': 24,
    });
  });
}

Widget _app(_FakeSeriesRepository repository) => ProviderScope(
  overrides: [adminSeriesRepositoryProvider.overrideWithValue(repository)],
  child: MaterialApp(
    theme: AppTheme.dark,
    home: Scaffold(
      body: SingleChildScrollView(
        child: AdminSeriesPanel(
          title: _title(),
          editable: true,
          onChanged: () async {},
        ),
      ),
    ),
  ),
);

AdminTitleDetail _title() => const AdminTitleDetail(
  id: 'title-1',
  kind: 'SERIES',
  title: 'Blue Lock',
  synopsis: 'Series synopsis',
  releaseYear: 2022,
  maturityRating: 'TV-14',
  runtimeMinutes: null,
  genres: ['Anime'],
  state: 'DRAFT',
  evidence: [],
  artwork: [],
);

AdminSeason _season({List<AdminEpisode>? episodes}) => AdminSeason(
  id: 'season-1',
  seriesId: 'title-1',
  seasonNumber: 1,
  title: 'Season 1',
  state: 'DRAFT',
  episodes:
      episodes ??
      const [
        AdminEpisode(
          id: 'episode-1',
          seasonId: 'season-1',
          episodeNumber: 1,
          title: 'Dream',
          synopsis: 'Episode synopsis',
          runtimeMinutes: 24,
          state: 'DRAFT',
          playbackReady: false,
        ),
      ],
);

class _FakeSeriesRepository implements AdminSeriesRepository {
  _FakeSeriesRepository({this.seasonsValue = const []});

  List<AdminSeason> seasonsValue;
  Map<String, dynamic>? createdSeason;
  Map<String, dynamic>? createdEpisode;
  int currentEpisodeCalls = 0;

  @override
  Future<List<AdminSeason>> seasons(String titleId) async => seasonsValue;

  @override
  Future<void> createSeason(String titleId, Map<String, dynamic> input) async {
    createdSeason = input;
  }

  @override
  Future<void> createEpisode(
    String titleId,
    String seasonId,
    Map<String, dynamic> input,
  ) async {
    createdEpisode = input;
  }

  @override
  Future<void> updateSeason(
    String titleId,
    String seasonId,
    Map<String, dynamic> input,
  ) async {}

  @override
  Future<void> updateEpisode(
    String titleId,
    String seasonId,
    String episodeId,
    Map<String, dynamic> input,
  ) async {}

  @override
  Future<void> childAction(String path, String action) async {}

  @override
  Future<AdminMediaUploadSession> createEpisodeMediaIngestion(
    String titleId,
    String seasonId,
    String episodeId,
  ) => throw UnimplementedError();

  @override
  Future<AdminMediaIngestionJob?> currentEpisodeMediaIngestion(
    String titleId,
    String seasonId,
    String episodeId,
  ) async {
    currentEpisodeCalls++;
    return null;
  }
}
