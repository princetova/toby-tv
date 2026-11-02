import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toby_tv/app/theme/app_theme.dart';
import 'package:toby_tv/features/downloads/presentation/offline_movie_player_screen.dart';
import 'package:toby_tv/features/downloads/presentation/offline_playback_driver.dart';
import 'package:toby_tv/features/playback/presentation/streaming_player_chrome.dart';

void main() {
  testWidgets(
    'offline playback enters landscape, autoplays, hides controls and restores UI',
    (tester) async {
      final driver = _FakeOfflineDriver();
      final systemUi = _FakeSystemUi();
      await tester.pumpWidget(
        _app(
          driver,
          systemUi: systemUi,
          controlsHideDelay: const Duration(milliseconds: 500),
        ),
      );
      await _pumpUi(
        tester,
        frames: 5,
        interval: const Duration(milliseconds: 10),
      );

      expect(systemUi.enterCalls, 1);
      expect(driver.initializeCalls, 1);
      expect(driver.playCalls, 1);
      expect(driver.speedValues, [1]);

      await tester.pump(const Duration(milliseconds: 550));
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pump(const Duration(milliseconds: 180));
      expect(
        tester
            .widget<AnimatedOpacity>(
              find.byKey(const ValueKey('offline-player-controls')),
            )
            .opacity,
        0,
      );

      tester
          .widget<GestureDetector>(
            find.byKey(const ValueKey('offline-player-gesture-surface')),
          )
          .onTap!();
      await tester.pump(const Duration(milliseconds: 180));
      expect(
        tester
            .widget<AnimatedOpacity>(
              find.byKey(const ValueKey('offline-player-controls')),
            )
            .opacity,
        1,
      );

      await tester.pumpWidget(const MaterialApp(home: SizedBox()));
      await tester.pump();
      expect(systemUi.restoreCalls, 1);
    },
  );

  testWidgets('offline controls seek and change speed without network state', (
    tester,
  ) async {
    final driver = _FakeOfflineDriver(
      initialPosition: const Duration(seconds: 60),
    );
    await tester.pumpWidget(
      _app(
        driver,
        systemUi: _FakeSystemUi(),
        controlsHideDelay: const Duration(minutes: 1),
      ),
    );
    await _pumpUi(tester);

    await tester.tap(find.byKey(const ValueKey('offline-player-forward-10')));
    await tester.pump(const Duration(milliseconds: 350));
    expect(driver.lastSeek, const Duration(seconds: 70));

    await tester.tap(find.byKey(const ValueKey('offline-player-settings')));
    await _pumpUi(tester);
    expect(find.text('Quality'), findsOneWidget);
    await tester.tap(
      find.byKey(const ValueKey('offline-player-settings-speed')),
    );
    await _pumpUi(tester);
    await tester.tap(find.byKey(const ValueKey('offline-player-speed-1.5')));
    await _pumpUi(tester);
    expect(driver.speedValues.last, 1.5);

    await tester.tap(find.byKey(const ValueKey('offline-player-captions')));
    await _pumpUi(tester);
    expect(find.text('Off'), findsOneWidget);
    expect(
      find.text('No captions are available for this title.'),
      findsOneWidget,
    );
  });

  testWidgets('offline playback reports watched once at the 90 percent rule', (
    tester,
  ) async {
    final driver = _FakeOfflineDriver();
    var watchedCalls = 0;
    await tester.pumpWidget(
      _app(
        driver,
        systemUi: _FakeSystemUi(),
        controlsHideDelay: const Duration(minutes: 1),
        onWatched: () async => watchedCalls++,
      ),
    );
    await _pumpUi(tester);

    await driver.seekTo(const Duration(minutes: 9));
    await tester.pump();
    await driver.seekTo(const Duration(minutes: 9, seconds: 30));
    await tester.pump();

    expect(watchedCalls, 1);
  });

  testWidgets('offline captions expose only tracks retained for that asset', (
    tester,
  ) async {
    final driver = _FakeOfflineDriver();
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: OfflineMoviePlayerScreen(
          title: 'Offline Test Movie',
          localPath: '/private/offline/movie.mp4',
          mediaAssetId: 'download-a',
          fileExists: () async => true,
          driverFactory: (_) => driver,
          subtitleTracks: const [
            PlayerSubtitleTrack(
              id: 'download-a-en',
              mediaAssetId: 'download-a',
              language: SubtitleLanguage.english,
              label: 'English',
            ),
            PlayerSubtitleTrack(
              id: 'download-b-fr',
              mediaAssetId: 'download-b',
              language: SubtitleLanguage.french,
              label: 'French',
            ),
          ],
          onSubtitleTrackChanged: (_) async {},
          systemUiController: _FakeSystemUi(),
        ),
      ),
    );
    await _pumpUi(tester);

    tester
        .widget<IconButton>(
          find.byKey(const ValueKey('offline-player-captions')),
        )
        .onPressed!();
    await tester.pumpAndSettle();

    expect(find.text('Off'), findsOneWidget);
    expect(find.text('English'), findsOneWidget);
    expect(find.text('French'), findsNothing);
  });

  testWidgets('offline playback shares non-distorting display modes', (
    tester,
  ) async {
    final driver = _FakeOfflineDriver(
      initialPosition: const Duration(seconds: 47),
    );
    await tester.pumpWidget(
      _app(
        driver,
        systemUi: _FakeSystemUi(),
        controlsHideDelay: const Duration(minutes: 1),
      ),
    );
    await _pumpUi(tester);

    expect(
      find.byKey(const ValueKey('offline-player-video-fill')),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const ValueKey('offline-player-settings')));
    await _pumpUi(tester);
    expect(find.text('Display'), findsOneWidget);
    await tester.tap(
      find.byKey(const ValueKey('offline-player-settings-display')),
    );
    await _pumpUi(tester);
    await tester.tap(
      find.byKey(const ValueKey('offline-player-display-standard')),
    );
    await _pumpUi(tester);

    expect(
      find.byKey(const ValueKey('offline-player-video-standard')),
      findsOneWidget,
    );
    expect(driver.initializeCalls, 1);
    expect(driver.playCalls, 1);
    expect(driver.snapshot.position, const Duration(seconds: 47));
  });

  testWidgets(
    'offline toolbar Back pops once and restores orientation after dismissal',
    (tester) async {
      final driver = _FakeOfflineDriver();
      final systemUi = _FakeSystemUi();
      final observer = _CountingNavigatorObserver();
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark,
          navigatorObservers: [observer],
          home: _OfflineLauncher(driver: driver, systemUi: systemUi),
        ),
      );
      await tester.tap(find.text('Open offline player'));
      await _pumpUi(tester);

      final back = tester
          .widget<IconButton>(find.byKey(const ValueKey('offline-player-back')))
          .onPressed!;
      await tester.tap(find.byKey(const ValueKey('offline-player-back')));
      back();
      await tester.pump();

      expect(observer.popCalls, 1);
      expect(systemUi.restoreCalls, 0);
      await tester.pumpAndSettle();

      expect(find.byType(OfflineMoviePlayerScreen), findsNothing);
      expect(systemUi.restoreCalls, 1);
      expect(find.text('Open offline player'), findsOneWidget);
      expect(observer.popCalls, 1);
    },
  );

  testWidgets('Android system Back pops the offline player exactly once', (
    tester,
  ) async {
    final observer = _CountingNavigatorObserver();
    final systemUi = _FakeSystemUi();
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        navigatorObservers: [observer],
        home: _OfflineLauncher(
          driver: _FakeOfflineDriver(),
          systemUi: systemUi,
        ),
      ),
    );
    await tester.tap(find.text('Open offline player'));
    await _pumpUi(tester);

    await tester.binding.handlePopRoute();
    expect(observer.popCalls, 1);
    expect(systemUi.restoreCalls, 0);
    await tester.pumpAndSettle();

    expect(find.byType(OfflineMoviePlayerScreen), findsNothing);
    expect(find.text('Open offline player'), findsOneWidget);
    expect(observer.popCalls, 1);
    expect(systemUi.restoreCalls, 1);
  });
}

Future<void> _pumpUi(
  WidgetTester tester, {
  int frames = 12,
  Duration interval = const Duration(milliseconds: 40),
}) async {
  for (var index = 0; index < frames; index++) {
    await tester.pump(interval);
  }
}

Widget _app(
  _FakeOfflineDriver driver, {
  required PlayerSystemUiController systemUi,
  required Duration controlsHideDelay,
  Future<void> Function()? onWatched,
}) => MaterialApp(
  theme: AppTheme.dark,
  home: OfflineMoviePlayerScreen(
    title: 'Offline Test Movie',
    localPath: '/private/offline/movie.mp4',
    mediaAssetId: 'offline-test-movie',
    fileExists: () async => true,
    onWatched: onWatched,
    driverFactory: (_) => driver,
    systemUiController: systemUi,
    controlsHideDelay: controlsHideDelay,
  ),
);

class _FakeOfflineDriver extends OfflinePlaybackDriver {
  _FakeOfflineDriver({this.initialPosition = Duration.zero});

  final Duration initialPosition;
  var initializeCalls = 0;
  var playCalls = 0;
  var pauseCalls = 0;
  var closed = false;
  Duration? lastSeek;
  final speedValues = <double>[];
  var _snapshot = const OfflinePlaybackSnapshot();

  @override
  OfflinePlaybackSnapshot get snapshot => _snapshot;

  @override
  Widget buildVideo() =>
      const ColoredBox(key: ValueKey('offline-video'), color: Colors.black);

  @override
  Future<void> initialize() async {
    initializeCalls++;
    _snapshot = OfflinePlaybackSnapshot(
      initialized: true,
      position: initialPosition,
      duration: const Duration(minutes: 10),
    );
    notifyListeners();
  }

  @override
  Future<void> play() async {
    playCalls++;
    _snapshot = OfflinePlaybackSnapshot(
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
    _snapshot = OfflinePlaybackSnapshot(
      initialized: true,
      position: _snapshot.position,
      duration: _snapshot.duration,
    );
    notifyListeners();
  }

  @override
  Future<void> seekTo(Duration position) async {
    lastSeek = position;
    _snapshot = OfflinePlaybackSnapshot(
      initialized: true,
      playing: _snapshot.playing,
      position: position,
      duration: _snapshot.duration,
    );
    notifyListeners();
  }

  @override
  Future<void> setPlaybackSpeed(double speed) async {
    speedValues.add(speed);
  }

  @override
  Future<void> close() async {
    closed = true;
  }
}

class _FakeSystemUi implements PlayerSystemUiController {
  var enterCalls = 0;
  var restoreCalls = 0;

  @override
  Future<void> enterLandscapeImmersive() async {
    enterCalls++;
  }

  @override
  Future<void> restoreApplicationUi() async {
    restoreCalls++;
  }
}

class _OfflineLauncher extends StatelessWidget {
  const _OfflineLauncher({required this.driver, required this.systemUi});

  final _FakeOfflineDriver driver;
  final PlayerSystemUiController systemUi;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Center(
      child: FilledButton(
        onPressed: () => Navigator.of(context).push<void>(
          MaterialPageRoute(
            builder: (_) => OfflineMoviePlayerScreen(
              title: 'Offline Test Movie',
              localPath: '/private/offline/movie.mp4',
              mediaAssetId: 'offline-test-movie',
              fileExists: () async => true,
              driverFactory: (_) => driver,
              systemUiController: systemUi,
              controlsHideDelay: const Duration(minutes: 1),
            ),
          ),
        ),
        child: const Text('Open offline player'),
      ),
    ),
  );
}

class _CountingNavigatorObserver extends NavigatorObserver {
  var popCalls = 0;

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    popCalls++;
    super.didPop(route, previousRoute);
  }
}
