import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toby_tv/app/theme/app_theme.dart';
import 'package:toby_tv/features/catalogue/application/catalogue_controller.dart';
import 'package:toby_tv/features/catalogue/domain/catalogue_models.dart';
import 'package:toby_tv/features/catalogue/presentation/movie_details_screen.dart';
import 'package:toby_tv/features/catalogue/presentation/movie_player_screen.dart';
import 'package:toby_tv/features/discovery/domain/discovery_models.dart';

import 'catalogue_test_repository.dart';

void main() {
  test('catalogue playback JSON retains the API-resolved HTTPS stream', () {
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
      'playback': {
        'provider': 'MUX',
        'playbackId': 'public-id',
        'streamUrl': 'https://stream.mux.com/public-id.m3u8',
      },
      'licenceName': 'Creative Commons Attribution 3.0',
      'attributionText': 'Licensed under CC BY 3.0',
      'rightsSourceUrl': 'https://www.bigbuckbunny.org/',
    });

    expect(title.playback?.provider, 'MUX');
    expect(
      title.playback?.secureStreamUri,
      Uri.parse('https://stream.mux.com/public-id.m3u8'),
    );
    expect(title.licenceName, 'Creative Commons Attribution 3.0');
  });

  test('non-HTTPS playback URLs are rejected by the client boundary', () {
    const playback = CataloguePlayback(
      provider: 'MUX',
      playbackId: 'public-id',
      streamUrl: 'http://stream.example.test/public-id.m3u8',
    );
    expect(playback.secureStreamUri, isNull);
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
          streamUri: Uri.parse('https://stream.mux.com/public-id.m3u8'),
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

  testWidgets('player error offers Retry and replaces the failed controller', (
    tester,
  ) async {
    final failed = FakeMoviePlaybackDriver(failInitialization: true);
    final recovered = FakeMoviePlaybackDriver();
    var attempts = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: MoviePlayerScreen(
          title: 'Big Buck Bunny',
          streamUri: Uri.parse('https://stream.mux.com/public-id.m3u8'),
          driverFactory: (_) => attempts++ == 0 ? failed : recovered,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('We couldn’t play this video'), findsOneWidget);
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();

    expect(failed.closed, isTrue);
    expect(recovered.initializeCalls, 1);
    expect(find.byKey(const ValueKey('fake-video')), findsOneWidget);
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

Widget _testApp(FakeMoviePlaybackDriver driver) => MaterialApp(
  theme: AppTheme.dark,
  home: MoviePlayerScreen(
    title: 'Big Buck Bunny',
    streamUri: Uri.parse('https://stream.mux.com/public-id.m3u8'),
    driverFactory: (_) => driver,
  ),
);

class FakeMoviePlaybackDriver extends MoviePlaybackDriver {
  FakeMoviePlaybackDriver({this.failInitialization = false});

  final bool failInitialization;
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
