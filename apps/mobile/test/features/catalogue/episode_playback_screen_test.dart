import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toby_tv/app/theme/app_theme.dart';
import 'package:toby_tv/features/catalogue/application/catalogue_controller.dart';
import 'package:toby_tv/features/catalogue/domain/catalogue_models.dart';
import 'package:toby_tv/features/catalogue/presentation/episode_information_screen.dart';
import 'package:toby_tv/features/catalogue/presentation/movie_player_screen.dart';
import 'package:toby_tv/features/comments/application/comment_controller.dart';
import 'package:toby_tv/features/comments/domain/comment_models.dart';
import 'package:toby_tv/features/comments/presentation/movie_comments_section.dart';
import 'package:toby_tv/features/discovery/application/discovery_controller.dart';
import 'package:toby_tv/features/playback/application/playback_session_controller.dart';
import 'package:toby_tv/features/playback/data/playback_session_repository.dart';
import 'package:toby_tv/features/playback/domain/playback_diagnostics.dart';
import 'package:toby_tv/features/playback/domain/playback_session.dart';
import 'package:toby_tv/features/share_cards/application/movie_share_service.dart';
import 'package:toby_tv/features/share_cards/domain/movie_share_card_models.dart';

import 'catalogue_test_repository.dart';
import '../comments/comment_test_repository.dart';
import '../discovery/discovery_test_repository.dart';

const _seriesId = 'series-id';
const _episodeId = 'episode-id';

void main() {
  testWidgets(
    'a playable episode requests its own protected playback session',
    (tester) async {
      final playback = _RecordingPlaybackRepository();
      final driver = _EpisodeDriver();
      await _pumpEpisode(
        tester,
        episode: _playableEpisode,
        playback: playback,
        driver: driver,
      );

      expect(
        find.byKey(const ValueKey('episode-details-play')),
        findsOneWidget,
      );
      final playButton = find.byKey(const ValueKey('episode-details-play'));
      await tester.ensureVisible(playButton);
      await tester.tap(playButton);
      await _pumpPlayer(tester);

      expect(playback.calls, [(_seriesId, _episodeId)]);
      expect(find.byType(MoviePlayerScreen), findsOneWidget);
      expect(driver.initializeCalls, 1);
    },
  );

  testWidgets('rapid episode Play taps launch one playback route', (
    tester,
  ) async {
    final playback = _RecordingPlaybackRepository();
    await _pumpEpisode(
      tester,
      episode: _playableEpisode,
      playback: playback,
      driver: _EpisodeDriver(),
    );
    final playButton = tester.widget<FilledButton>(
      find.descendant(
        of: find.byKey(const ValueKey('episode-details-play')),
        matching: find.byType(FilledButton),
      ),
    );

    playButton.onPressed!();
    playButton.onPressed!();
    await _pumpPlayer(tester);

    expect(playback.calls, [(_seriesId, _episodeId)]);
    expect(find.byType(MoviePlayerScreen), findsOneWidget);
  });

  testWidgets('an episode without ready media does not expose Play', (
    tester,
  ) async {
    await _pumpEpisode(
      tester,
      episode: const CatalogueEpisode(
        id: _episodeId,
        seasonNumber: 1,
        episodeNumber: 1,
        title: 'Dream',
        synopsis: 'The first match begins.',
        runtimeMinutes: 24,
        isAvailable: true,
      ),
      playback: _RecordingPlaybackRepository(),
      driver: _EpisodeDriver(),
    );

    expect(find.byKey(const ValueKey('episode-details-play')), findsNothing);
    expect(find.text('This episode is still processing.'), findsOneWidget);
  });

  testWidgets('a playable episode exposes its own download action', (
    tester,
  ) async {
    await _pumpEpisode(
      tester,
      episode: _playableEpisode,
      playback: _RecordingPlaybackRepository(),
      driver: _EpisodeDriver(),
    );

    expect(
      find.byKey(const ValueKey('episode-download-action')),
      findsOneWidget,
    );
  });

  testWidgets('loads the shared discussion through the episode comment path', (
    tester,
  ) async {
    final comments = FakeCommentRepository();
    await _pumpEpisode(
      tester,
      episode: _playableEpisode,
      playback: _RecordingPlaybackRepository(),
      driver: _EpisodeDriver(),
      comments: comments,
    );

    await tester.ensureVisible(find.byType(EpisodeCommentsSection));
    await tester.pump();
    expect(find.byType(EpisodeCommentsSection), findsOneWidget);
    expect(
      find.byKey(const ValueKey('movie-comments-section')),
      findsOneWidget,
    );
    expect(comments.episodeCommentCalls, [
      (_episodeId, CommentSort.newest, null),
    ]);
  });

  testWidgets('an episode playback authorization failure stays viewer-safe', (
    tester,
  ) async {
    await _pumpEpisode(
      tester,
      episode: _playableEpisode,
      playback: _RecordingPlaybackRepository(fail: true),
      driver: _EpisodeDriver(),
    );

    final playButton = find.byKey(const ValueKey('episode-details-play'));
    await tester.ensureVisible(playButton);
    await tester.tap(playButton);
    await _pumpPlayer(tester);

    expect(find.text('Playback authorization failed'), findsOneWidget);
    expect(
      find.text('TOBY TV could not authorize this playback request.'),
      findsOneWidget,
    );
  });

  testWidgets('shares the exact episode without changing playback state', (
    tester,
  ) async {
    EpisodeShareTarget? shared;
    await _pumpEpisode(
      tester,
      episode: _playableEpisode,
      playback: _RecordingPlaybackRepository(),
      driver: _EpisodeDriver(),
      shareAction: (_, target) async => shared = target,
    );

    final share = find.byKey(const ValueKey('episode-share-action'));
    await tester.ensureVisible(share);
    await tester.tap(share);
    await tester.pump();
    expect(shared?.series.id, _seriesId);
    expect(shared?.episode.id, _episodeId);
    expect(shared?.episode.title, 'Dream');
  });

  testWidgets('episode neighbor lookup is retained across parent rebuilds', (
    tester,
  ) async {
    final catalogue = _EpisodeRepository(_playableEpisode);
    await _pumpEpisode(
      tester,
      episode: _playableEpisode,
      playback: _RecordingPlaybackRepository(),
      driver: _EpisodeDriver(),
      catalogue: catalogue,
    );
    expect(catalogue.seasonsCalls, 1);
    expect(catalogue.episodeListCalls, {1: 1, 2: 1});

    final container = ProviderScope.containerOf(
      tester.element(find.byType(EpisodeInformationScreen)),
    );
    container.invalidate(seriesDetailsProvider('blue-lock'));
    await tester.pumpAndSettle();

    expect(catalogue.seasonsCalls, 1);
    expect(catalogue.episodeListCalls, {1: 1, 2: 1});
  });
}

Future<void> _pumpPlayer(WidgetTester tester) async {
  for (var index = 0; index < 12; index++) {
    await tester.pump(const Duration(milliseconds: 40));
  }
}

const _playableEpisode = CatalogueEpisode(
  id: _episodeId,
  seasonNumber: 1,
  episodeNumber: 1,
  title: 'Dream',
  synopsis: 'The first match begins.',
  runtimeMinutes: 24,
  isAvailable: true,
  playbackAvailable: true,
);

Future<void> _pumpEpisode(
  WidgetTester tester, {
  required CatalogueEpisode episode,
  required PlaybackSessionRepository playback,
  required _EpisodeDriver driver,
  FakeCommentRepository? comments,
  EpisodeShareAction? shareAction,
  _EpisodeRepository? catalogue,
}) async {
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(
    SystemChannels.platform,
    (_) async => null,
  );
  addTearDown(
    () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
  );
  tester.view.physicalSize = const Size(800, 1200);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        catalogueRepositoryProvider.overrideWithValue(
          catalogue ?? _EpisodeRepository(episode),
        ),
        // Playback progress reconciliation uses DiscoveryRepository. Keep this
        // widget test independent from the platform Firebase default app.
        discoveryRepositoryProvider.overrideWithValue(
          FakeDiscoveryRepository(),
        ),
        playbackSessionRepositoryProvider.overrideWithValue(playback),
        if (comments != null)
          commentRepositoryProvider.overrideWithValue(comments),
      ],
      child: MaterialApp(
        theme: AppTheme.dark,
        home: EpisodeInformationScreen(
          seriesId: _seriesId,
          seriesSlug: 'blue-lock',
          seasonNumber: 1,
          episodeNumber: 1,
          driverFactory: (_) => driver,
          shareAction: shareAction ?? shareEpisode,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

class _EpisodeRepository extends FakeCatalogueRepository {
  _EpisodeRepository(this._episode);

  final CatalogueEpisode _episode;

  @override
  Future<CatalogueEpisode> episode(
    String seriesSlug,
    int seasonNumber,
    int episodeNumber,
  ) async => _episode;

  @override
  Future<CatalogueTitle> series(String slug) async => const CatalogueTitle(
    id: _seriesId,
    kind: CatalogueKind.series,
    title: 'Blue Lock',
    slug: 'blue-lock',
    synopsis: 'A football series.',
    releaseYear: 2026,
    maturityRating: '16+',
    genres: [],
  );
}

class _RecordingPlaybackRepository implements PlaybackSessionRepository {
  _RecordingPlaybackRepository({this.fail = false});

  final bool fail;
  final calls = <(String titleId, String? episodeId)>[];

  @override
  Future<PlaybackSession> create({
    required String titleId,
    String? episodeId,
    PlaybackQuality quality = PlaybackQuality.auto,
    String? subtitleTrackId,
  }) async {
    calls.add((titleId, episodeId));
    if (fail) {
      throw const PlaybackDiagnosticException(
        PlaybackDiagnosticStage.sessionHttpResponse,
      );
    }
    return PlaybackSession(
      playbackUri: Uri.parse(
        'https://stream.mux.com/test.m3u8?token=temporary',
      ),
      expiresAt: DateTime.now().add(const Duration(minutes: 5)),
    );
  }
}

class _EpisodeDriver extends MoviePlaybackDriver {
  var initializeCalls = 0;
  var closed = false;
  var _snapshot = const MoviePlaybackSnapshot();

  @override
  MoviePlaybackSnapshot get snapshot => _snapshot;

  @override
  Widget buildVideo() => const ColoredBox(color: Colors.black);

  @override
  Future<void> close() async {
    closed = true;
    dispose();
  }

  @override
  Future<void> initialize() async {
    initializeCalls++;
    _snapshot = const MoviePlaybackSnapshot(
      initialized: true,
      duration: Duration(minutes: 24),
    );
    notifyListeners();
  }

  @override
  Future<void> pause() async {}

  @override
  Future<void> play() async {}

  @override
  Future<void> seekTo(Duration position) async {}

  @override
  Future<void> setPlaybackSpeed(double speed) async {}
}
