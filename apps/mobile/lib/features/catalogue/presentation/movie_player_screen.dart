import 'dart:async';

import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../../../design_system/tokens/app_colors.dart';
import '../../../design_system/tokens/app_spacing.dart';
import '../../discovery/application/playback_progress_coordinator.dart';
import '../../discovery/domain/discovery_models.dart';
import '../../playback/domain/playback_diagnostics.dart';
import '../../playback/domain/playback_session.dart';
import '../../playback/presentation/streaming_player_chrome.dart';
import '../../product/application/local_preferences.dart';
import '../../share_cards/application/movie_share_service.dart';
import '../../share_cards/domain/movie_share_card_models.dart';
import '../../share_cards/presentation/movie_share_button.dart';
import '../application/movie_ambient_resolver.dart';
import '../domain/catalogue_models.dart';
import 'widgets/movie_ambient_surface.dart';

typedef PlaybackProgressLoader = Future<ContinueWatchingItem?> Function();
typedef PlaybackSessionLoader = Future<PlaybackSession> Function();

typedef PlaybackQualitySessionLoader =
    Future<PlaybackSession> Function(PlaybackQuality quality);

typedef PlaybackConfigurationSessionLoader =
    Future<PlaybackSession> Function(
      PlaybackQuality quality,
      String? subtitleTrackId,
    );

@immutable
class MoviePlaybackSnapshot {
  const MoviePlaybackSnapshot({
    this.initialized = false,
    this.playing = false,
    this.buffering = false,
    this.position = Duration.zero,
    this.duration = Duration.zero,
    this.aspectRatio = 16 / 9,
    this.captionText = '',
    this.error,
  });

  final bool initialized;
  final bool playing;
  final bool buffering;
  final Duration position;
  final Duration duration;
  final double aspectRatio;
  final String captionText;
  final String? error;
}

abstract class MoviePlaybackDriver extends ChangeNotifier {
  MoviePlaybackSnapshot get snapshot;

  Widget buildVideo();

  Future<void> initialize();

  Future<void> play();

  Future<void> pause();

  Future<void> seekTo(Duration position);

  Future<void> setPlaybackSpeed(double speed);

  Future<void> close();
}

typedef MoviePlaybackDriverFactory = MoviePlaybackDriver Function(Uri uri);

MoviePlaybackDriver createMoviePlaybackDriver(Uri uri) =>
    _VideoPlayerPlaybackDriver(uri);

class MoviePlayerScreen extends StatefulWidget {
  const MoviePlayerScreen({
    required this.title,
    required this.titleId,
    required this.loadPlaybackSession,
    this.mediaAssetId,
    this.loadPlaybackSessionForQuality,
    this.loadPlaybackSessionForConfiguration,
    this.initialProgress,
    this.loadProgress,
    this.saveProgress,
    this.driverFactory = createMoviePlaybackDriver,
    this.subtitleTracks = const [],
    this.onSubtitleTrackChanged,
    this.subtitleStyleStore,
    this.shareTitle,
    this.shareAction = shareMovie,
    this.ambientResolver,
    this.systemUiController = const SystemPlayerSystemUiController(),
    this.controlsHideDelay = const Duration(milliseconds: 2500),
    super.key,
  }) : assert(
         subtitleTracks.length == 0 ||
             onSubtitleTrackChanged != null ||
             loadPlaybackSessionForConfiguration != null,
         'Subtitle tracks require a selection callback.',
       );

  final String title;
  final String titleId;
  final String? mediaAssetId;

  final PlaybackSessionLoader loadPlaybackSession;

  final PlaybackQualitySessionLoader? loadPlaybackSessionForQuality;
  final PlaybackConfigurationSessionLoader? loadPlaybackSessionForConfiguration;

  final ContinueWatchingItem? initialProgress;
  final PlaybackProgressLoader? loadProgress;
  final PlaybackProgressSave? saveProgress;
  final MoviePlaybackDriverFactory driverFactory;
  final List<PlayerSubtitleTrack> subtitleTracks;
  final Future<void> Function(PlayerSubtitleTrack? track)?
  onSubtitleTrackChanged;
  final LocalPreferenceStore? subtitleStyleStore;
  final CatalogueTitle? shareTitle;
  final MovieShareAction shareAction;
  final MovieAmbientResolver? ambientResolver;
  final PlayerSystemUiController systemUiController;
  final Duration controlsHideDelay;

  @override
  State<MoviePlayerScreen> createState() => _MoviePlayerScreenState();
}

class _MoviePlayerScreenState extends State<MoviePlayerScreen>
    with WidgetsBindingObserver {
  MoviePlaybackDriver? _driver;
  _PlaybackFailure? _failure;

  var _starting = true;
  var _automaticSessionRefreshUsed = false;
  var _quality = PlaybackQuality.auto;
  var _playbackSpeed = 1.0;
  var _initialProgressResolved = false;
  var _exitRequested = false;
  var _systemUiRestored = false;
  var _systemUiRestoreScheduled = false;

  ModalRoute<dynamic>? _playerRoute;

  String? _selectedSubtitleId;
  String? _sessionMediaAssetId;
  List<PlayerSubtitleTrack> _sessionSubtitleTracks = const [];

  List<PlayerSubtitleTrack> get _subtitleTracks => _sessionMediaAssetId == null
      ? widget.subtitleTracks
      : _sessionSubtitleTracks;

  String get _mediaAssetId =>
      _sessionMediaAssetId ?? widget.mediaAssetId ?? widget.titleId;

  Duration? _initialResumePosition;

  PlaybackProgressCoordinator? _progressCoordinator;

  MoviePlaybackSnapshot get _snapshot =>
      _driver?.snapshot ?? const MoviePlaybackSnapshot();

  Future<PlaybackSession> _loadPlaybackSession() {
    final configurationLoader = widget.loadPlaybackSessionForConfiguration;
    if (configurationLoader != null) {
      return configurationLoader(_quality, _selectedSubtitleId);
    }
    final qualityLoader = widget.loadPlaybackSessionForQuality;

    if (qualityLoader != null) {
      return qualityLoader(_quality);
    }

    return widget.loadPlaybackSession();
  }

  @override
  void initState() {
    super.initState();

    WidgetsBinding.instance.addObserver(this);

    final saveProgress = widget.saveProgress;

    if (saveProgress != null) {
      _progressCoordinator = PlaybackProgressCoordinator(save: saveProgress);
    }

    unawaited(_enterPlayerAndStart());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _playerRoute ??= ModalRoute.of(context);
  }

  Future<void> _enterPlayerAndStart() async {
    try {
      await widget.systemUiController.enterLandscapeImmersive();
    } catch (_) {
      // System UI preferences are best-effort on platforms such as Web.
    }
    await _startPlayback();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) {
      unawaited(_forceSave());

      if (_snapshot.playing) {
        unawaited(_driver?.pause());
      }
    }
  }

  Future<void> _startPlayback({
    bool allowAutomaticRefresh = true,
    Duration? resumePosition,
    bool shouldPlay = true,
  }) async {
    if (!mounted) return;

    setState(() {
      _failure = null;
      _starting = true;
    });

    MoviePlaybackDriver? attemptedDriver;

    try {
      final session = await _loadPlaybackSession();

      if (!session.expiresAt.isAfter(
        DateTime.now().add(const Duration(seconds: 5)),
      )) {
        throw const PlaybackDiagnosticException(
          PlaybackDiagnosticStage.sessionExpired,
        );
      }

      final previous = _driver;

      if (previous != null) {
        previous.removeListener(_onDriverChanged);
        await previous.close();
      }

      final driver = widget.driverFactory(session.playbackUri);

      attemptedDriver = driver;

      driver.addListener(_onDriverChanged);

      if (!mounted) {
        await driver.close();
        return;
      }

      setState(() {
        _driver = driver;
        if (session.mediaAssetId != null) {
          _sessionMediaAssetId = session.mediaAssetId;
          _sessionSubtitleTracks = session.subtitleTracks;
          if (!_sessionSubtitleTracks.any(
            (track) => track.id == _selectedSubtitleId,
          )) {
            _selectedSubtitleId = null;
          }
        }
      });

      await driver.initialize();

      await driver.setPlaybackSpeed(_playbackSpeed);

      final target = resumePosition ?? await _resolveInitialResumePosition();

      if (target != null && target > Duration.zero) {
        try {
          await driver.seekTo(target);
        } catch (_) {
          throw const PlaybackDiagnosticException(
            PlaybackDiagnosticStage.progressRestore,
            category: PlaybackDiagnosticCategory.controller,
          );
        }
      }

      if (shouldPlay) {
        await _playWhenAllowed(driver);
      }
    } catch (error) {
      if (attemptedDriver != null &&
          allowAutomaticRefresh &&
          !_automaticSessionRefreshUsed) {
        _automaticSessionRefreshUsed = true;

        final position = attemptedDriver.snapshot.position;

        if (mounted) {
          setState(() => _starting = false);
        }

        await _startPlayback(
          allowAutomaticRefresh: false,
          resumePosition: position > Duration.zero ? position : resumePosition,
          shouldPlay: shouldPlay,
        );

        return;
      }

      if (mounted) {
        final diagnostic = error is PlaybackDiagnosticException
            ? error
            : PlaybackDiagnosticException(
                attemptedDriver == null
                    ? PlaybackDiagnosticStage.sessionHttpRequest
                    : PlaybackDiagnosticStage.hlsControllerInitialize,
                category: PlaybackDiagnosticCategory.unknown,
              );

        setState(() {
          _failure = _classifyFailure(diagnostic);
        });
      }
    } finally {
      if (mounted) {
        setState(() => _starting = false);
      }
    }
  }

  Future<void> _playWhenAllowed(MoviePlaybackDriver driver) async {
    try {
      await driver.play();
    } catch (_) {
      if (driver.snapshot.error != null) {
        rethrow;
      }

      // Web browsers can reject autoplay after the authenticated
      // playback-session request. The stream itself is still ready.
    }
  }

  Future<void> _playByUser() async {
    try {
      await _driver?.play();
    } catch (_) {
      if (mounted) {
        setState(
          () => _failure = const _PlaybackFailure(
            'Playback could not start',
            'Try again to request a fresh playback session.',
          ),
        );
      }
    }
  }

  void _onDriverChanged() {
    final snapshot = _snapshot;

    if (snapshot.initialized && snapshot.duration > Duration.zero) {
      _progressCoordinator?.observe(snapshot.position, snapshot.duration);
    }

    if (snapshot.error != null && !_starting) {
      if (!_automaticSessionRefreshUsed) {
        _automaticSessionRefreshUsed = true;

        unawaited(
          _startPlayback(
            allowAutomaticRefresh: false,
            resumePosition: snapshot.position,
          ),
        );

        return;
      }

      _failure ??= const _PlaybackFailure(
        'Video stream could not start',
        'TOBY TV could not initialize the protected video stream.',
      );
    }

    if (mounted) {
      setState(() {});
    }
  }

  Future<Duration?> _resolveInitialResumePosition() async {
    if (_initialProgressResolved) {
      return _initialResumePosition;
    }

    _initialProgressResolved = true;

    final progress = widget.initialProgress ?? await _loadProgressSafely();

    if (progress != null &&
        !progress.completed &&
        progress.position > continueWatchingMinimumPosition &&
        progress.fraction < 0.9) {
      _initialResumePosition = progress.position;
    }

    return _initialResumePosition;
  }

  Future<ContinueWatchingItem?> _loadProgressSafely() async {
    try {
      return await widget.loadProgress?.call();
    } catch (_) {
      return null;
    }
  }

  Future<void> _forceSave() async {
    final snapshot = _snapshot;

    if (snapshot.initialized && snapshot.duration > Duration.zero) {
      _progressCoordinator?.observe(snapshot.position, snapshot.duration);
    }

    await _progressCoordinator?.forceSave();
  }

  Future<void> _pauseAndSave() async {
    await _driver?.pause();
    await _forceSave();
  }

  Future<void> _replay() async {
    await _driver?.seekTo(Duration.zero);
    await _driver?.play();

    _progressCoordinator?.observe(Duration.zero, _snapshot.duration);

    await _progressCoordinator?.forceSave();
  }

  Future<void> _retryPlayback() async {
    _automaticSessionRefreshUsed = false;

    await _startPlayback(resumePosition: _snapshot.position);
  }

  Future<void> _switchQuality(PlaybackQuality quality) async {
    if (_starting || quality == _quality) {
      return;
    }

    final snapshot = _snapshot;

    final position = snapshot.position;
    final wasPlaying = snapshot.playing;

    setState(() {
      _quality = quality;
    });

    _automaticSessionRefreshUsed = false;

    await _startPlayback(resumePosition: position, shouldPlay: wasPlaying);
  }

  Future<void> _setPlaybackSpeed(double speed) async {
    if (_playbackSpeed == speed) return;
    setState(() => _playbackSpeed = speed);
    try {
      await _driver?.setPlaybackSpeed(speed);
    } catch (_) {
      if (mounted) {
        setState(
          () => _failure = const _PlaybackFailure(
            'Playback speed could not be changed',
            'Try selecting a different playback speed.',
          ),
        );
      }
    }
  }

  Future<void> _selectSubtitle(String? id) async {
    final track = id == null
        ? null
        : _subtitleTracks.where((item) => item.id == id).firstOrNull;
    if (id != null && track == null) return;
    final callback = widget.onSubtitleTrackChanged;
    if (track != null &&
        callback == null &&
        widget.loadPlaybackSessionForConfiguration == null) {
      return;
    }
    await callback?.call(track);
    if (!mounted) return;
    final changed = _selectedSubtitleId != id;
    setState(() => _selectedSubtitleId = id);
    if (changed && widget.loadPlaybackSessionForConfiguration != null) {
      final snapshot = _snapshot;
      _automaticSessionRefreshUsed = false;
      await _startPlayback(
        resumePosition: snapshot.position,
        shouldPlay: snapshot.playing,
      );
    }
  }

  Future<void> _restoreSystemUi() async {
    if (_systemUiRestored) return;
    _systemUiRestored = true;
    try {
      await widget.systemUiController.restoreApplicationUi();
    } catch (_) {
      // Route exit must continue even if a platform ignores UI preferences.
    }
  }

  void _restoreSystemUiAfterRouteDismissal({bool waitForRoute = true}) {
    if (_systemUiRestoreScheduled) return;
    _systemUiRestoreScheduled = true;
    final route = _playerRoute;
    unawaited(() async {
      if (waitForRoute && route != null) {
        await route.completed;
      } else {
        await WidgetsBinding.instance.endOfFrame;
      }
      await _restoreSystemUi();
    }());
  }

  void _exitPlayer() {
    if (_exitRequested || !mounted) return;
    _exitRequested = true;
    unawaited(_forceSave());
    _restoreSystemUiAfterRouteDismissal();
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: true,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) {
          if (!_exitRequested) {
            _exitRequested = true;
            unawaited(_forceSave());
          }
          _restoreSystemUiAfterRouteDismissal();
        }
      },
      child: Scaffold(
        backgroundColor: Colors.black,
        body: _failure != null
            ? Center(
                child: _PlaybackError(
                  failure: _failure!,
                  onRetry: () => unawaited(_retryPlayback()),
                  onBack: _exitPlayer,
                ),
              )
            : MovieAmbientSurface(
                backdropRef: widget.shareTitle?.backdropRef,
                posterRef: widget.shareTitle?.posterRef,
                resolver: widget.ambientResolver,
                builder: (context, palette) => StreamingPlayerChrome(
                  keyPrefix: 'movie-player',
                  ambientAccent: palette.accent,
                  title: widget.title,
                  video: _snapshot.initialized && _driver != null
                      ? _driver!.buildVideo()
                      : null,
                  initialized: _snapshot.initialized,
                  playing: _snapshot.playing,
                  buffering: _snapshot.buffering,
                  starting: _starting,
                  position: _snapshot.position,
                  duration: _snapshot.duration,
                  aspectRatio: _snapshot.aspectRatio,
                  mediaAssetId: _mediaAssetId,
                  captionText: _snapshot.captionText,
                  playbackSpeed: _playbackSpeed,
                  controlsHideDelay: widget.controlsHideDelay,
                  qualityOptions:
                      widget.loadPlaybackSessionForQuality == null &&
                          widget.loadPlaybackSessionForConfiguration == null
                      ? const []
                      : PlaybackQuality.values
                            .map(
                              (quality) => PlayerQualityOption(
                                id: quality.apiValue,
                                label: quality.label,
                              ),
                            )
                            .toList(),
                  selectedQualityId: _quality.apiValue,
                  onQualitySelected: (id) {
                    final quality = PlaybackQuality.values.firstWhere(
                      (item) => item.apiValue == id,
                    );
                    unawaited(_switchQuality(quality));
                  },
                  subtitleTracks: _subtitleTracks,
                  selectedSubtitleId: _selectedSubtitleId,
                  onSubtitleSelected: (id) => unawaited(_selectSubtitle(id)),
                  subtitleStyleStore: widget.subtitleStyleStore,
                  topBarAction: widget.shareTitle == null
                      ? null
                      : MovieShareButton(
                          key: const ValueKey('movie-player-share-control'),
                          title: widget.shareTitle!,
                          variant: MovieShareVariant.nowWatching,
                          shareAction: widget.shareAction,
                          iconOnly: true,
                        ),
                  onBack: _exitPlayer,
                  onPlayPause: () => unawaited(
                    _snapshot.playing ? _pauseAndSave() : _playByUser(),
                  ),
                  onSeek: (position) => unawaited(_driver?.seekTo(position)),
                  onPlaybackSpeedChanged: (speed) =>
                      unawaited(_setPlaybackSpeed(speed)),
                  onReplay: () => unawaited(_replay()),
                ),
              ),
      ),
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);

    final driver = _driver;

    unawaited(_forceSave());

    _progressCoordinator?.dispose();

    if (driver != null) {
      driver.removeListener(_onDriverChanged);
      unawaited(driver.close());
    }

    _restoreSystemUiAfterRouteDismissal(waitForRoute: _exitRequested);

    super.dispose();
  }
}

class _PlaybackError extends StatelessWidget {
  const _PlaybackError({
    required this.failure,
    required this.onRetry,
    required this.onBack,
  });

  final _PlaybackFailure failure;
  final VoidCallback onRetry;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(AppSpacing.large),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(Icons.error_outline_rounded, color: Colors.white, size: 48),
        const SizedBox(height: AppSpacing.medium),
        Text(
          failure.title,
          style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: AppSpacing.small),
        Text(
          failure.message,
          style: const TextStyle(color: AppColors.muted),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: AppSpacing.large),
        Wrap(
          spacing: AppSpacing.small,
          children: [
            FilledButton(onPressed: onRetry, child: const Text('Retry')),
            OutlinedButton(onPressed: onBack, child: const Text('Back')),
          ],
        ),
      ],
    ),
  );
}

@immutable
class _PlaybackFailure {
  const _PlaybackFailure(this.title, this.message);

  const _PlaybackFailure.generic()
    : this(
        'We couldn’t play this video',
        'The playback session could not be refreshed. Try again.',
      );

  final String title;
  final String message;
}

_PlaybackFailure _classifyFailure(Object error) {
  if (error is PlaybackDiagnosticException) {
    return switch (error.stage) {
      PlaybackDiagnosticStage.firebaseTokenRefresh => const _PlaybackFailure(
        'Sign-in refresh failed',
        'Refresh your sign-in, then try playback again.',
      ),

      PlaybackDiagnosticStage.sessionHttpRequest => const _PlaybackFailure(
        'Playback service could not be reached',
        'Check your connection, then try again.',
      ),

      PlaybackDiagnosticStage.sessionHttpResponse => const _PlaybackFailure(
        'Playback authorization failed',
        'TOBY TV could not authorize this playback request.',
      ),

      PlaybackDiagnosticStage.sessionJsonParse => const _PlaybackFailure(
        'Playback response was invalid',
        'TOBY TV received an unexpected playback response.',
      ),

      PlaybackDiagnosticStage.sessionExpired => const _PlaybackFailure(
        'Playback session expired',
        'Request a fresh session to continue watching.',
      ),

      PlaybackDiagnosticStage.hlsControllerInitialize => const _PlaybackFailure(
        'Video stream could not start',
        'TOBY TV could not initialize the protected video stream.',
      ),

      PlaybackDiagnosticStage.hlsPlay => const _PlaybackFailure(
        'Playback could not start',
        'Try again to request a fresh playback session.',
      ),

      PlaybackDiagnosticStage.progressRestore => const _PlaybackFailure(
        'Resume position could not be restored',
        'Try playback again from the beginning.',
      ),
    };
  }

  return const _PlaybackFailure.generic();
}

class _VideoPlayerPlaybackDriver extends MoviePlaybackDriver {
  _VideoPlayerPlaybackDriver(Uri uri)
    : _controller = VideoPlayerController.networkUrl(
        uri,
        formatHint: VideoFormat.hls,
      ) {
    _controller.addListener(_relayChange);
  }

  final VideoPlayerController _controller;

  var _closed = false;

  @override
  MoviePlaybackSnapshot get snapshot {
    final value = _controller.value;

    return MoviePlaybackSnapshot(
      initialized: value.isInitialized,
      playing: value.isPlaying,
      buffering: value.isBuffering,
      position: value.position,
      duration: value.duration,
      aspectRatio: value.aspectRatio,
      captionText: value.caption.text,
      error: value.hasError ? value.errorDescription : null,
    );
  }

  @override
  Widget buildVideo() => VideoPlayer(_controller);

  @override
  Future<void> initialize() => _controller.initialize();

  @override
  Future<void> play() => _controller.play();

  @override
  Future<void> pause() => _controller.pause();

  @override
  Future<void> seekTo(Duration position) => _controller.seekTo(position);

  @override
  Future<void> setPlaybackSpeed(double speed) =>
      _controller.setPlaybackSpeed(speed);

  void _relayChange() {
    if (!_closed) {
      notifyListeners();
    }
  }

  @override
  Future<void> close() async {
    if (_closed) return;

    _closed = true;

    _controller.removeListener(_relayChange);

    await _controller.dispose();

    super.dispose();
  }
}
