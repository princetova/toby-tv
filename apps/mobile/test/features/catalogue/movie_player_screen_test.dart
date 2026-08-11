import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toby_tv/app/theme/app_theme.dart';
import 'package:toby_tv/features/catalogue/application/catalogue_controller.dart';
import 'package:toby_tv/features/catalogue/domain/catalogue_models.dart';
import 'package:toby_tv/features/catalogue/presentation/movie_details_screen.dart';
import 'package:toby_tv/features/catalogue/presentation/movie_player_screen.dart';
import 'package:toby_tv/features/discovery/domain/discovery_models.dart';
import 'package:toby_tv/features/playback/application/playback_session_controller.dart';
import 'package:toby_tv/features/playback/data/playback_session_repository.dart';
import 'package:toby_tv/features/playback/domain/playback_diagnostics.dart';
import 'package:toby_tv/features/playback/domain/playback_session.dart';

import 'catalogue_test_repository.dart';

void main() {
  test('catalogue JSON exposes availability without a permanent stream', () {
    final title = CatalogueTitle.fromJson({
      'id': 'movie-3',
      'kind': 'MOVIE',
      'title': 'Big Buck Bunny',
      'slug': 'big-buck-bunny',
      'synopsis': 'An open animated short.',
      'releaseYear': 2008,
      'maturityRating': 'G',
      'runtimeMinutes': 10,
      'genres': <Object>[],
      'playbackAvailable': true,
      'licenceName': 'Creative Commons Attribution 3.0',
      'attributionText': 'Licensed under CC BY 3.0',
      'rightsSourceUrl': 'https://www.bigbuckbunny.org/',
    });

    expect(title.playbackAvailable, isTrue);
    expect(title.licenceName, 'Creative Commons Attribution 3.0');
  });

  test('playback sessions require HTTPS Mux URLs with temporary tokens', () {
    expect(
      () => PlaybackSession.fromJson({
        'playbackUrl': 'http://stream.mux.com/signed.m3u8?token=temporary',
        'expiresAt': '2099-01-01T00:00:00.000Z',
      }),
      throwsFormatException,
    );
    expect(
      () => PlaybackSession.fromJson({
        'playbackUrl': 'https://stream.mux.com/signed.m3u8',
        'expiresAt': '2099-01-01T00:00:00.000Z',
      }),
      throwsFormatException,
    );
  });

  testWidgets('player supports controls, seek and lifecycle cleanup', (
    tester,
  ) async {
    final driver = FakeMoviePlaybackDriver();
    await tester.pumpWidget(_testApp(driver));
    await tester.pumpAndSettle();

    expect(driver.initializeCalls, 1);
    expect(driver.playCalls, 1);
    expect(find.byKey(const ValueKey('fake-video')), findsOneWidget);
    expect(find.text('0:05 / 10:00'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('movie-player-play-pause')));
    await tester.pump();
    expect(driver.pauseCalls, 1);

    final slider = tester.widget<Slider>(
      find.byKey(const ValueKey('movie-player-seek')),
    );
    slider.onChanged!(120000);
    expect(driver.lastSeek, const Duration(minutes: 2));

    await tester.pumpWidget(const MaterialApp(home: SizedBox()));
    await tester.pump();
    expect(driver.closed, isTrue);
  });

  testWidgets('player resumes and force-saves progress on pause', (
    tester,
  ) async {
    final driver = FakeMoviePlaybackDriver();
    final saved = <Duration>[];
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: MoviePlayerScreen(
          title: 'Big Buck Bunny',
          titleId: bigBuckBunny.id,
          loadPlaybackSession: () async => _session(),
          initialProgress: ContinueWatchingItem(
            id: 'progress-1',
            title: bigBuckBunny,
            positionSeconds: 75,
            durationSeconds: 600,
            completed: false,
            lastWatchedAt: DateTime.utc(2026, 8, 9),
          ),
          saveProgress: (position, _) async => saved.add(position),
          driverFactory: (_) => driver,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(driver.lastSeek, const Duration(seconds: 75));
    await tester.tap(find.byKey(const ValueKey('movie-player-play-pause')));
    await tester.pump();
    expect(saved, isNotEmpty);
  });

  testWidgets('Big Buck Bunny details expose attribution and open playback', (
    tester,
  ) async {
    final driver = FakeMoviePlaybackDriver();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          catalogueRepositoryProvider.overrideWithValue(
            FakeCatalogueRepository(items: const [bigBuckBunny]),
          ),
          playbackSessionRepositoryProvider.overrideWithValue(
            const FakePlaybackSessionRepository(),
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.dark,
          home: MovieDetailsScreen(
            slug: 'big-buck-bunny',
            driverFactory: (_) => driver,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Creative Commons Attribution 3.0'), findsOneWidget);
    expect(find.textContaining('© 2008 Blender Foundation'), findsOneWidget);
    expect(find.text('https://www.bigbuckbunny.org/'), findsOneWidget);

    await tester.tap(find.text('Play'));
    await tester.pumpAndSettle();
    expect(find.byType(MoviePlayerScreen), findsOneWidget);
    expect(find.byKey(const ValueKey('fake-video')), findsOneWidget);
  });

  testWidgets('player fetches one fresh session after a playback failure', (
    tester,
  ) async {
    final failed = FakeMoviePlaybackDriver(failInitialization: true);
    final recovered = FakeMoviePlaybackDriver();
    var attempts = 0;
    var sessionCalls = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: MoviePlayerScreen(
          title: 'Big Buck Bunny',
          titleId: bigBuckBunny.id,
          loadPlaybackSession: () async => _session(++sessionCalls),
          driverFactory: (_) => attempts++ == 0 ? failed : recovered,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(sessionCalls, 2);
    expect(failed.closed, isTrue);
    expect(recovered.initializeCalls, 1);
    expect(find.byKey(const ValueKey('fake-video')), findsOneWidget);
  });

  testWidgets(
    'signed-only playback remains ready when the browser blocks autoplay',
    (tester) async {
      final driver = FakeMoviePlaybackDriver(failPlay: true);
      var sessionCalls = 0;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark,
          home: MoviePlayerScreen(
            title: 'Big Buck Bunny',
            titleId: bigBuckBunny.id,
            loadPlaybackSession: () async => _session(++sessionCalls),
            driverFactory: (_) => driver,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(sessionCalls, 1);
      expect(driver.initializeCalls, 1);
      expect(driver.playCalls, 1);
      expect(find.byKey(const ValueKey('fake-video')), findsOneWidget);
      expect(find.byTooltip('Play'), findsOneWidget);
      expect(find.text('We couldnâ€™t play this video'), findsNothing);
    },
  );

  testWidgets('session errors show a clear state and Retry fetches again', (
    tester,
  ) async {
    final driver = FakeMoviePlaybackDriver();
    var sessionCalls = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: MoviePlayerScreen(
          title: 'Big Buck Bunny',
          titleId: bigBuckBunny.id,
          loadPlaybackSession: () async {
            sessionCalls++;
            if (sessionCalls == 1) {
              throw const PlaybackDiagnosticException(
                PlaybackDiagnosticStage.sessionHttpRequest,
                category: PlaybackDiagnosticCategory.network,
              );
            }
            return _session(sessionCalls);
          },
          driverFactory: (_) => driver,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Playback service could not be reached'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('playback-diagnostic-code')),
      findsNothing,
    );
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();

    expect(sessionCalls, 2);
    expect(driver.initializeCalls, 1);
    expect(find.byKey(const ValueKey('fake-video')), findsOneWidget);
  });

  testWidgets('controller failures retain the branded Retry experience', (
    tester,
  ) async {
    var calls = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: MoviePlayerScreen(
          title: 'Big Buck Bunny',
          titleId: bigBuckBunny.id,
          loadPlaybackSession: () async => _session(++calls),
          driverFactory: (_) =>
              FakeMoviePlaybackDriver(failInitialization: true),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(calls, 2);
    expect(find.text('Video stream could not start'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('playback-diagnostic-code')),
      findsNothing,
    );
    expect(find.textContaining('temporary-'), findsNothing);
  });

  testWidgets('fullscreen control remains available after initialization', (
    tester,
  ) async {
    final driver = FakeMoviePlaybackDriver();
    await tester.pumpWidget(_testApp(driver));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('movie-player-fullscreen')));
    await tester.pump();
    expect(find.byTooltip('Exit fullscreen'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('movie-player-fullscreen')));
    await tester.pump();
    expect(find.byTooltip('Fullscreen'), findsOneWidget);
  });
}

PlaybackSession _session([int sequence = 1]) => PlaybackSession(
  playbackUri: Uri.parse(
    'https://stream.mux.com/signed-id.m3u8?token=temporary-$sequence',
  ),
  expiresAt: DateTime.now().add(const Duration(minutes: 5)),
);

class FakePlaybackSessionRepository implements PlaybackSessionRepository {
  const FakePlaybackSessionRepository();

  @override
  Future<PlaybackSession> create({
    required String titleId,
    String? episodeId,
  }) async => _session();
}

Widget _testApp(FakeMoviePlaybackDriver driver) => MaterialApp(
  theme: AppTheme.dark,
  home: MoviePlayerScreen(
    title: 'Big Buck Bunny',
    titleId: bigBuckBunny.id,
    loadPlaybackSession: () async => _session(),
    driverFactory: (_) => driver,
  ),
);

class FakeMoviePlaybackDriver extends MoviePlaybackDriver {
  FakeMoviePlaybackDriver({
    this.failInitialization = false,
    this.failPlay = false,
  });

  final bool failInitialization;
  final bool failPlay;
  var initializeCalls = 0;
  var playCalls = 0;
  var pauseCalls = 0;
  var closed = false;
  Duration? lastSeek;
  var _snapshot = const MoviePlaybackSnapshot();

  @override
  MoviePlaybackSnapshot get snapshot => _snapshot;

  @override
  Widget buildVideo() =>
      const ColoredBox(key: ValueKey('fake-video'), color: Colors.black);

  @override
  Future<void> initialize() async {
    initializeCalls++;
    if (failInitialization) throw StateError('stream unavailable');
    _snapshot = const MoviePlaybackSnapshot(
      initialized: true,
      position: Duration(seconds: 5),
      duration: Duration(minutes: 10),
    );
    notifyListeners();
  }

  @override
  Future<void> play() async {
    playCalls++;
    if (failPlay) throw StateError('autoplay blocked');
    _snapshot = MoviePlaybackSnapshot(
      initialized: true,
      playing: true,
      position: _snapshot.position,
      duration: _snapshot.duration,
    );
    notifyListeners();
  }

  @override
  Future<void> pause() async {
    pauseCalls++;
    _snapshot = MoviePlaybackSnapshot(
      initialized: true,
      position: _snapshot.position,
      duration: _snapshot.duration,
    );
    notifyListeners();
  }

  @override
  Future<void> seekTo(Duration position) async {
    lastSeek = position;
  }

  @override
  Future<void> close() async {
    if (closed) return;
    closed = true;
    super.dispose();
  }
}
