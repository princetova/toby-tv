import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toby_tv/app/theme/app_theme.dart';
import 'package:toby_tv/features/catalogue/application/catalogue_controller.dart';
import 'package:toby_tv/features/catalogue/application/episode_playback_navigation.dart';
import 'package:toby_tv/features/catalogue/application/movie_ambient_resolver.dart';
import 'package:toby_tv/features/catalogue/domain/catalogue_models.dart';
import 'package:toby_tv/features/catalogue/domain/movie_ambient_palette.dart';
import 'package:toby_tv/features/catalogue/presentation/movie_details_screen.dart';
import 'package:toby_tv/features/catalogue/presentation/movie_player_screen.dart';
import 'package:toby_tv/features/discovery/domain/discovery_models.dart';
import 'package:toby_tv/features/playback/application/playback_session_controller.dart';
import 'package:toby_tv/features/playback/data/playback_session_repository.dart';
import 'package:toby_tv/features/playback/domain/playback_diagnostics.dart';
import 'package:toby_tv/features/playback/domain/playback_session.dart';
import 'package:toby_tv/features/playback/presentation/streaming_player_chrome.dart';

import 'catalogue_test_repository.dart';

void main() {
  setUp(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (_) async => null);
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null);
  });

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
    await _pumpUi(tester);

    expect(driver.initializeCalls, 1);
    expect(driver.playCalls, 1);
    expect(find.byKey(const ValueKey('fake-video')), findsOneWidget);
    expect(find.text('0:05 / 10:00'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('movie-player-play-pause')));
    await tester.pump(const Duration(milliseconds: 350));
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

  testWidgets('ambient progress accent does not recreate playback state', (
    tester,
  ) async {
    final driver = FakeMoviePlaybackDriver();
    final gate = Completer<Color?>();
    await tester.pumpWidget(
      _testApp(
        driver,
        shareTitle: bigBuckBunny,
        ambientResolver: MovieAmbientResolver(extractor: (_) => gate.future),
      ),
    );
    await _pumpUi(tester);
    expect(driver.initializeCalls, 1);

    gate.complete(const Color(0xFFB03020));
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 280));

    final sliderTheme = tester.widget<SliderTheme>(
      find
          .ancestor(
            of: find.byKey(const ValueKey('movie-player-seek')),
            matching: find.byType(SliderTheme),
          )
          .first,
    );
    expect(
      sliderTheme.data.activeTrackColor,
      normalizeMovieAmbientPalette(
        const Color(0xFFB03020),
        Brightness.dark,
      ).accent,
    );
    expect(driver.initializeCalls, 1);
    expect(driver.playCalls, 1);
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
    await _pumpUi(tester);

    expect(driver.lastSeek, const Duration(seconds: 75));
    await tester.tap(find.byKey(const ValueKey('movie-player-play-pause')));
    await tester.pump(const Duration(milliseconds: 350));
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
    await _pumpUi(tester);

    expect(find.text('Creative Commons Attribution 3.0'), findsOneWidget);
    expect(find.textContaining('© 2008 Blender Foundation'), findsOneWidget);
    expect(find.text('https://www.bigbuckbunny.org/'), findsOneWidget);

    await tester.tap(find.text('Play'));
    await _pumpUi(tester);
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
    await _pumpUi(tester);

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
      await _pumpUi(tester);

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
    await _pumpUi(tester);

    expect(find.text('Playback service could not be reached'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('playback-diagnostic-code')),
      findsNothing,
    );
    await tester.tap(find.text('Retry'));
    await _pumpUi(tester);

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
    await _pumpUi(tester);

    expect(calls, 2);
    expect(find.text('Video stream could not start'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('playback-diagnostic-code')),
      findsNothing,
    );
    expect(find.textContaining('temporary-'), findsNothing);
  });

  testWidgets('controls auto-hide and a surface tap reveals them', (
    tester,
  ) async {
    final driver = FakeMoviePlaybackDriver();
    await tester.pumpWidget(
      _testApp(
        driver,
        systemUi: _FakeSystemUi(),
        controlsHideDelay: const Duration(milliseconds: 500),
      ),
    );
    await _pumpUi(
      tester,
      frames: 5,
      interval: const Duration(milliseconds: 10),
    );

    await tester.pump(const Duration(milliseconds: 550));
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump(const Duration(milliseconds: 180));
    expect(
      tester
          .widget<AnimatedOpacity>(
            find.byKey(const ValueKey('movie-player-controls')),
          )
          .opacity,
      0,
    );

    tester
        .widget<GestureDetector>(
          find.byKey(const ValueKey('movie-player-gesture-surface')),
        )
        .onTap!();
    await tester.pump(const Duration(milliseconds: 180));
    expect(
      tester
          .widget<AnimatedOpacity>(
            find.byKey(const ValueKey('movie-player-controls')),
          )
          .opacity,
      1,
    );
  });

  testWidgets('buttons, double taps and horizontal swipes seek safely', (
    tester,
  ) async {
    final driver = FakeMoviePlaybackDriver(
      initialPosition: const Duration(seconds: 60),
    );
    await tester.pumpWidget(
      _testApp(
        driver,
        systemUi: _FakeSystemUi(),
        controlsHideDelay: const Duration(minutes: 1),
      ),
    );
    await _pumpUi(tester);

    await tester.tap(find.byKey(const ValueKey('movie-player-forward-10')));
    await tester.pump(const Duration(milliseconds: 350));
    expect(driver.lastSeek, const Duration(seconds: 70));
    expect(
      find.byKey(const ValueKey('movie-player-seek-overlay')),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const ValueKey('movie-player-rewind-10')));
    await tester.pump(const Duration(milliseconds: 350));
    expect(driver.lastSeek, const Duration(seconds: 60));

    final surface = find.byKey(const ValueKey('movie-player-gesture-surface'));
    final rect = tester.getRect(surface);
    final right = Offset(rect.left + rect.width * 0.75, rect.center.dy);
    await tester.tapAt(right);
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tapAt(right);
    await tester.pump(const Duration(milliseconds: 350));
    expect(driver.lastSeek, const Duration(seconds: 70));

    final beforeSwipe = driver.lastSeek;
    await tester.dragFrom(rect.center, const Offset(10, 0));
    await tester.pump();
    expect(driver.lastSeek, beforeSwipe);

    await tester.dragFrom(rect.center, const Offset(120, 0));
    await tester.pump();
    expect(driver.lastSeek, greaterThan(const Duration(seconds: 70)));
    await tester.pump(const Duration(milliseconds: 100));
  });

  testWidgets(
    'Fill is default and display changes preserve the signed playback state',
    (tester) async {
      final driver = FakeMoviePlaybackDriver(
        initialPosition: const Duration(seconds: 82),
      );
      var sessionCalls = 0;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark,
          home: MoviePlayerScreen(
            title: 'Big Buck Bunny',
            titleId: bigBuckBunny.id,
            loadPlaybackSession: () async => _session(++sessionCalls),
            driverFactory: (_) => driver,
            systemUiController: _FakeSystemUi(),
            controlsHideDelay: const Duration(minutes: 1),
          ),
        ),
      );
      await _pumpUi(tester);

      expect(
        find.byKey(const ValueKey('movie-player-video-fill')),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const ValueKey('movie-player-settings')));
      await _pumpUi(tester);
      expect(find.text('Playback settings'), findsOneWidget);
      expect(find.text('Display'), findsOneWidget);
      expect(find.text('Fill'), findsOneWidget);
      await tester.tap(
        find.byKey(const ValueKey('movie-player-settings-display')),
      );
      await _pumpUi(tester);
      for (final label in ['Fit', 'Fill', 'Original / Auto', '16:9', '4:3']) {
        expect(find.text(label), findsOneWidget);
      }
      expect(
        tester
            .widget<ListTile>(
              find.byKey(const ValueKey('movie-player-display-fill')),
            )
            .selected,
        isTrue,
      );

      await tester.tap(find.byKey(const ValueKey('movie-player-display-fit')));
      await _pumpUi(tester);

      expect(
        find.byKey(const ValueKey('movie-player-video-fit')),
        findsOneWidget,
      );
      expect(sessionCalls, 1);
      expect(driver.initializeCalls, 1);
      expect(driver.playCalls, 1);
      expect(driver.snapshot.position, const Duration(seconds: 82));
    },
  );

  testWidgets(
    'settings expose speed, existing quality, and truthful captions',
    (tester) async {
      final first = FakeMoviePlaybackDriver(
        initialPosition: const Duration(seconds: 75),
      );
      final second = FakeMoviePlaybackDriver(initialPosition: Duration.zero);
      final requestedQualities = <PlaybackQuality>[];
      var driversCreated = 0;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark,
          home: MoviePlayerScreen(
            title: 'Big Buck Bunny',
            titleId: bigBuckBunny.id,
            loadPlaybackSession: () async => _session(),
            loadPlaybackSessionForQuality: (quality) async {
              requestedQualities.add(quality);
              return _session(requestedQualities.length);
            },
            driverFactory: (_) => driversCreated++ == 0 ? first : second,
            systemUiController: _FakeSystemUi(),
            controlsHideDelay: const Duration(minutes: 1),
          ),
        ),
      );
      await _pumpUi(tester);

      await tester.tap(find.byKey(const ValueKey('movie-player-settings')));
      await _pumpUi(tester);
      expect(find.text('Playback settings'), findsOneWidget);
      expect(find.text('Speed'), findsOneWidget);
      expect(find.text('Quality'), findsOneWidget);
      expect(find.text('Subtitles'), findsOneWidget);
      await tester.tap(
        find.byKey(const ValueKey('movie-player-settings-speed')),
      );
      await _pumpUi(tester);
      await tester.tap(find.byKey(const ValueKey('movie-player-speed-1.5')));
      await _pumpUi(tester);
      expect(first.speedValues.last, 1.5);

      await tester.tap(find.byKey(const ValueKey('movie-player-settings')));
      await _pumpUi(tester);
      await tester.tap(
        find.byKey(const ValueKey('movie-player-settings-quality')),
      );
      await _pumpUi(tester);
      await tester.tap(find.byKey(const ValueKey('movie-player-quality-720p')));
      await _pumpUi(tester);
      expect(requestedQualities.last, PlaybackQuality.p720);
      expect(second.lastSeek, const Duration(seconds: 75));
      expect(second.playCalls, 1);
      expect(second.speedValues.last, 1.5);

      await tester.tap(find.byKey(const ValueKey('movie-player-captions')));
      await _pumpUi(tester);
      expect(find.text('Off'), findsOneWidget);
      expect(
        find.text('No captions are available for this title.'),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('movie-player-captions-off')),
        findsOneWidget,
      );
    },
  );

  testWidgets('settings prevent duplicate panels and expose selected values', (
    tester,
  ) async {
    final driver = FakeMoviePlaybackDriver();
    await tester.pumpWidget(
      _testApp(
        driver,
        systemUi: _FakeSystemUi(),
        controlsHideDelay: const Duration(minutes: 1),
      ),
    );
    await _pumpUi(tester);

    final settings = tester.widget<IconButton>(
      find.byKey(const ValueKey('movie-player-settings')),
    );
    settings.onPressed!();
    settings.onPressed!();
    await _pumpUi(tester);

    expect(
      find.byKey(const ValueKey('movie-player-settings-panel')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('movie-player-adaptive-panel')),
      findsOneWidget,
    );
    expect(find.text('1x'), findsOneWidget);
    expect(find.text('Fill'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('movie-player-settings-quality')),
        matching: find.text('Not available'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('movie-player-settings-subtitles')),
        matching: find.text('Not available'),
      ),
      findsOneWidget,
    );

    final speedCallsBeforeSelection = driver.speedValues.length;
    await tester.tap(find.byKey(const ValueKey('movie-player-settings-speed')));
    await _pumpUi(tester);
    final speedOption = tester.widget<ListTile>(
      find.byKey(const ValueKey('movie-player-speed-1.25')),
    );
    speedOption.onTap!();
    speedOption.onTap!();
    await _pumpUi(tester);
    expect(driver.speedValues.length, speedCallsBeforeSelection + 1);
    expect(driver.speedValues.last, 1.25);
    expect(
      find.byKey(const ValueKey('movie-player-adaptive-panel')),
      findsNothing,
    );
  });

  testWidgets('settings remain usable on narrow screens at 200% text scale', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final driver = FakeMoviePlaybackDriver();
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: const TextScaler.linear(2),
            disableAnimations: true,
          ),
          child: child!,
        ),
        home: MoviePlayerScreen(
          title: 'Big Buck Bunny',
          titleId: bigBuckBunny.id,
          loadPlaybackSession: () async => _session(),
          driverFactory: (_) => driver,
          systemUiController: _FakeSystemUi(),
          controlsHideDelay: const Duration(minutes: 1),
        ),
      ),
    );
    await _pumpUi(tester);

    await tester.tap(find.byKey(const ValueKey('movie-player-settings')));
    await _pumpUi(tester);

    expect(
      find.byKey(const ValueKey('movie-player-settings-panel')),
      findsOneWidget,
    );
    expect(find.text('Speed'), findsOneWidget);
    expect(find.text('Quality'), findsOneWidget);
    expect(find.text('Subtitles'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'selecting a real session caption reauthorizes HLS and preserves playback',
    (tester) async {
      final first = FakeMoviePlaybackDriver(
        initialPosition: const Duration(seconds: 91),
      );
      final second = FakeMoviePlaybackDriver(initialPosition: Duration.zero);
      final selections = <String?>[];
      var driverIndex = 0;
      PlaybackSession session() => PlaybackSession(
        playbackUri: Uri.parse(
          'https://stream.mux.com/signed-id.m3u8?token=temporary',
        ),
        expiresAt: DateTime.now().add(const Duration(minutes: 5)),
        mediaAssetId: 'asset-a',
        subtitleTracks: const [
          PlayerSubtitleTrack(
            id: 'caption-fr',
            mediaAssetId: 'asset-a',
            language: SubtitleLanguage.french,
            label: 'French',
          ),
        ],
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark,
          home: MoviePlayerScreen(
            title: 'Big Buck Bunny',
            titleId: bigBuckBunny.id,
            loadPlaybackSession: () async => session(),
            loadPlaybackSessionForConfiguration: (quality, trackId) async {
              selections.add(trackId);
              return session();
            },
            driverFactory: (_) => driverIndex++ == 0 ? first : second,
            systemUiController: _FakeSystemUi(),
            controlsHideDelay: const Duration(minutes: 1),
          ),
        ),
      );
      await _pumpUi(tester);

      await tester.tap(find.byKey(const ValueKey('movie-player-settings')));
      await _pumpUi(tester);
      await tester.tap(
        find.byKey(const ValueKey('movie-player-settings-subtitles')),
      );
      await _pumpUi(tester);
      expect(find.text('French'), findsOneWidget);
      await tester.tap(
        find.byKey(const ValueKey('movie-player-captions-caption-fr')),
      );
      await _pumpUi(tester);

      expect(selections, [null, 'caption-fr']);
      expect(second.lastSeek, const Duration(seconds: 91));
      expect(second.playCalls, 1);
    },
  );

  testWidgets(
    'web-capable playback selects English in place and Off disables it again',
    (tester) async {
      final driver = FakeMoviePlaybackDriver(selectsSubtitleInPlace: true);
      final sessionRequests = <String?>[];
      const english = PlayerSubtitleTrack(
        id: 'caption-en',
        mediaAssetId: 'asset-a',
        language: SubtitleLanguage.english,
        label: 'English',
      );
      PlaybackSession session() => PlaybackSession(
        playbackUri: Uri.parse(
          'https://stream.mux.com/signed-id.m3u8?token=temporary',
        ),
        expiresAt: DateTime.now().add(const Duration(minutes: 5)),
        mediaAssetId: 'asset-a',
        subtitleTracks: const [english],
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark,
          home: MoviePlayerScreen(
            title: 'Big Buck Bunny',
            titleId: bigBuckBunny.id,
            loadPlaybackSession: () async => session(),
            loadPlaybackSessionForConfiguration: (quality, trackId) async {
              sessionRequests.add(trackId);
              return session();
            },
            driverFactory: (_) => driver,
            systemUiController: _FakeSystemUi(),
            controlsHideDelay: const Duration(minutes: 1),
          ),
        ),
      );
      await _pumpUi(tester);

      await tester.tap(find.byKey(const ValueKey('movie-player-captions')));
      await _pumpUi(tester);
      await tester.tap(
        find.byKey(const ValueKey('movie-player-captions-caption-en')),
      );
      await _pumpUi(tester);

      expect(driver.subtitleSelections, ['caption-en']);
      expect(driver.initializeCalls, 1);
      expect(sessionRequests, [null]);

      await tester.tap(find.byKey(const ValueKey('movie-player-captions')));
      await _pumpUi(tester);
      final englishTile = tester.widget<ListTile>(
        find.byKey(const ValueKey('movie-player-captions-caption-en')),
      );
      expect(
        (englishTile.leading! as Icon).icon,
        Icons.radio_button_checked_rounded,
      );
      expect(englishTile.selected, isTrue);

      await tester.tap(find.byKey(const ValueKey('movie-player-captions-off')));
      await _pumpUi(tester);
      expect(driver.subtitleSelections, ['caption-en', null]);

      await tester.tap(find.byKey(const ValueKey('movie-player-captions')));
      await _pumpUi(tester);
      final offTile = tester.widget<ListTile>(
        find.byKey(const ValueKey('movie-player-captions-off')),
      );
      expect(
        (offTile.leading! as Icon).icon,
        Icons.radio_button_checked_rounded,
      );
      expect(offTile.selected, isTrue);
    },
  );

  testWidgets(
    'toolbar Back pops once without waiting for progress save and restores UI after dismissal',
    (tester) async {
      final events = <String>[];
      final systemUi = _FakeSystemUi(events);
      final driver = FakeMoviePlaybackDriver();
      final observer = _CountingNavigatorObserver();
      final saveCompleter = Completer<void>();
      var saveCalls = 0;
      driver.events = events;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark,
          navigatorObservers: [observer],
          home: _PlayerLauncher(
            driver: driver,
            systemUi: systemUi,
            saveProgress: (_, _) {
              saveCalls++;
              return saveCompleter.future;
            },
          ),
        ),
      );
      await tester.tap(find.text('Open player'));
      await _pumpUi(tester);

      expect(events.take(2), ['enter-landscape', 'initialize']);
      expect(systemUi.enterCalls, 1);

      final back = tester
          .widget<IconButton>(find.byKey(const ValueKey('movie-player-back')))
          .onPressed!;
      await tester.tap(find.byKey(const ValueKey('movie-player-back')));
      back();
      await tester.pump();

      expect(observer.popCalls, 1);
      expect(saveCalls, 1);
      expect(systemUi.restoreCalls, 0);
      await tester.pumpAndSettle();
      expect(find.byType(MoviePlayerScreen), findsNothing);
      expect(systemUi.restoreCalls, 1);
      expect(find.text('Open player'), findsOneWidget);

      saveCompleter.complete();
      await tester.pump();
    },
  );

  testWidgets('Android system Back pops the online player exactly once', (
    tester,
  ) async {
    final observer = _CountingNavigatorObserver();
    final systemUi = _FakeSystemUi();
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        navigatorObservers: [observer],
        home: _PlayerLauncher(
          driver: FakeMoviePlaybackDriver(),
          systemUi: systemUi,
        ),
      ),
    );
    await tester.tap(find.text('Open player'));
    await _pumpUi(tester);

    await tester.binding.handlePopRoute();
    expect(observer.popCalls, 1);
    expect(systemUi.restoreCalls, 0);
    await tester.pumpAndSettle();

    expect(find.byType(MoviePlayerScreen), findsNothing);
    expect(find.text('Open player'), findsOneWidget);
    expect(observer.popCalls, 1);
    expect(systemUi.restoreCalls, 1);
  });

  testWidgets(
    'series completion saves the current episode and starts a fresh next session',
    (tester) async {
      const firstEpisode = CatalogueEpisode(
        id: 'episode-1',
        seasonNumber: 1,
        episodeNumber: 1,
        title: 'Wolferton Splash',
        synopsis: '',
        runtimeMinutes: 57,
        isAvailable: true,
        playbackAvailable: true,
      );
      const nextEpisode = CatalogueEpisode(
        id: 'episode-2',
        seasonNumber: 1,
        episodeNumber: 2,
        title: 'Hyde Park Corner',
        synopsis: '',
        runtimeMinutes: 52,
        isAvailable: true,
        playbackAvailable: true,
      );
      const firstTarget = EpisodePlaybackTarget(
        seriesId: 'series-1',
        seriesSlug: 'the-crown',
        episode: firstEpisode,
      );
      const nextTarget = EpisodePlaybackTarget(
        seriesId: 'series-1',
        seriesSlug: 'the-crown',
        episode: nextEpisode,
      );
      final firstDriver = FakeMoviePlaybackDriver();
      final nextDriver = FakeMoviePlaybackDriver();
      final sessions = <String>[];
      final saved = <String>[];
      var driverIndex = 0;

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark,
          home: MoviePlayerScreen(
            title: firstEpisode.title,
            titleId: firstTarget.seriesId,
            loadPlaybackSession: () async => _session(),
            autoplayNextEpisodes: false,
            episodePlayback: EpisodePlaybackContext(
              target: firstTarget,
              loadSession: (target, _, _) async {
                sessions.add(target.episode.id);
                return _session(sessions.length);
              },
              loadProgress: (_) async => null,
              saveProgress: (target, _, _) async =>
                  saved.add(target.episode.id),
              loadNeighbors: (target) async => EpisodePlaybackNeighbors(
                next: target.episode.id == firstEpisode.id ? nextTarget : null,
              ),
            ),
            driverFactory: (_) => driverIndex++ == 0 ? firstDriver : nextDriver,
          ),
        ),
      );
      await _pumpUi(tester);

      await firstDriver.seekTo(const Duration(minutes: 10));
      await _pumpUi(tester);
      expect(find.text('Up next'), findsOneWidget);
      expect(find.textContaining('Hyde Park Corner'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('episode-play-next')));
      await _pumpUi(tester);

      expect(saved, contains(firstEpisode.id));
      expect(sessions, [firstEpisode.id, nextEpisode.id]);
      expect(firstDriver.closed, isTrue);
      expect(nextDriver.initializeCalls, 1);
    },
  );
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
    PlaybackQuality quality = PlaybackQuality.auto,
    String? subtitleTrackId,
  }) async {
    return _session();
  }
}

Widget _testApp(
  FakeMoviePlaybackDriver driver, {
  PlayerSystemUiController systemUi = const SystemPlayerSystemUiController(),
  Duration controlsHideDelay = const Duration(milliseconds: 2500),
  CatalogueTitle? shareTitle,
  MovieAmbientResolver? ambientResolver,
}) => MaterialApp(
  theme: AppTheme.dark,
  home: MoviePlayerScreen(
    title: 'Big Buck Bunny',
    titleId: bigBuckBunny.id,
    loadPlaybackSession: () async => _session(),
    driverFactory: (_) => driver,
    shareTitle: shareTitle,
    ambientResolver: ambientResolver,
    systemUiController: systemUi,
    controlsHideDelay: controlsHideDelay,
  ),
);

class FakeMoviePlaybackDriver extends MoviePlaybackDriver {
  FakeMoviePlaybackDriver({
    this.failInitialization = false,
    this.failPlay = false,
    this.initialPosition = const Duration(seconds: 5),
    this.selectsSubtitleInPlace = false,
  });

  final bool failInitialization;
  final bool failPlay;
  final Duration initialPosition;
  final bool selectsSubtitleInPlace;
  List<String>? events;
  var initializeCalls = 0;
  var playCalls = 0;
  var pauseCalls = 0;
  var closed = false;
  Duration? lastSeek;
  final speedValues = <double>[];
  final subtitleSelections = <String?>[];
  var _snapshot = const MoviePlaybackSnapshot();

  @override
  bool get supportsInPlaceSubtitleSelection => selectsSubtitleInPlace;

  @override
  MoviePlaybackSnapshot get snapshot => _snapshot;

  @override
  Widget buildVideo() =>
      const ColoredBox(key: ValueKey('fake-video'), color: Colors.black);

  @override
  Future<void> initialize() async {
    initializeCalls++;
    events?.add('initialize');
    if (failInitialization) throw StateError('stream unavailable');
    _snapshot = MoviePlaybackSnapshot(
      initialized: true,
      position: initialPosition,
      duration: const Duration(minutes: 10),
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
    _snapshot = MoviePlaybackSnapshot(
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
  Future<void> setSubtitleTrack(PlayerSubtitleTrack? track) async {
    subtitleSelections.add(track?.id);
  }

  @override
  Future<void> close() async {
    if (closed) return;
    closed = true;
    super.dispose();
  }
}

class _FakeSystemUi implements PlayerSystemUiController {
  _FakeSystemUi([this.events]);

  final List<String>? events;
  var enterCalls = 0;
  var restoreCalls = 0;

  @override
  Future<void> enterLandscapeImmersive() async {
    enterCalls++;
    events?.add('enter-landscape');
  }

  @override
  Future<void> restoreApplicationUi() async {
    restoreCalls++;
    events?.add('restore-ui');
  }
}

class _PlayerLauncher extends StatelessWidget {
  const _PlayerLauncher({
    required this.driver,
    required this.systemUi,
    this.saveProgress,
  });

  final FakeMoviePlaybackDriver driver;
  final PlayerSystemUiController systemUi;
  final PlaybackProgressSave? saveProgress;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Center(
      child: FilledButton(
        onPressed: () => Navigator.of(context).push<void>(
          MaterialPageRoute(
            builder: (_) => MoviePlayerScreen(
              title: 'Big Buck Bunny',
              titleId: bigBuckBunny.id,
              loadPlaybackSession: () async => _session(),
              driverFactory: (_) => driver,
              saveProgress: saveProgress,
              systemUiController: systemUi,
              controlsHideDelay: const Duration(minutes: 1),
            ),
          ),
        ),
        child: const Text('Open player'),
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
