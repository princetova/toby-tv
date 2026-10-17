import 'dart:async';

import 'package:flutter/material.dart';

import '../../../design_system/tokens/app_colors.dart';
import '../../../design_system/tokens/app_spacing.dart';
import '../../discovery/application/playback_progress_coordinator.dart';
import '../../discovery/domain/discovery_models.dart';
import '../../playback/domain/playback_diagnostics.dart';
import '../../playback/domain/playback_session.dart';
import '../../playback/presentation/movie_playback_driver.dart';
import '../../playback/presentation/movie_playback_driver_factory.dart';
import '../../playback/presentation/streaming_player_chrome.dart';
import '../../product/application/local_preferences.dart';
import '../../share_cards/application/movie_share_service.dart';
import '../../share_cards/domain/movie_share_card_models.dart';
import '../../share_cards/presentation/movie_share_button.dart';
import '../application/episode_playback_navigation.dart';
import '../application/movie_ambient_resolver.dart';
import '../domain/catalogue_models.dart';
import 'widgets/catalogue_artwork.dart';
import 'widgets/movie_ambient_surface.dart';

export '../../playback/presentation/movie_playback_driver.dart'
    show MoviePlaybackDriver, MoviePlaybackDriverFactory, MoviePlaybackSnapshot;

typedef PlaybackProgressLoader = Future<ContinueWatchingItem?> Function();
typedef PlaybackSessionLoader = Future<PlaybackSession> Function();

typedef PlaybackQualitySessionLoader =
    Future<PlaybackSession> Function(PlaybackQuality quality);

typedef PlaybackConfigurationSessionLoader =
    Future<PlaybackSession> Function(
      PlaybackQuality quality,
      String? subtitleTrackId,
    );

/// Series-only playback wiring. Movies leave this unset and keep their
/// existing single-session behavior unchanged.
class EpisodePlaybackContext {
  const EpisodePlaybackContext({
    required this.target,
    required this.loadSession,
    required this.loadProgress,
    required this.saveProgress,
    required this.loadNeighbors,
    this.initialProgress,
  });

  final EpisodePlaybackTarget target;
  final Future<PlaybackSession> Function(
    EpisodePlaybackTarget target,
    PlaybackQuality quality,
    String? subtitleTrackId,
  )
  loadSession;
  final Future<ContinueWatchingItem?> Function(EpisodePlaybackTarget target)
  loadProgress;
  final Future<void> Function(
    EpisodePlaybackTarget target,
    Duration position,
    Duration duration,
  )
  saveProgress;
  final Future<EpisodePlaybackNeighbors> Function(EpisodePlaybackTarget target)
  loadNeighbors;
  final ContinueWatchingItem? initialProgress;
}

MoviePlaybackDriver createMoviePlaybackDriver(Uri uri) =>
    createPlatformMoviePlaybackDriver(uri);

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
    this.seriesTitle,
    this.shareAction = shareMovie,
    this.ambientResolver,
    this.episodePlayback,
    this.autoplayNextEpisodes = true,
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

  /// Episode playback retains the Series context for the compact player chrome.
  final String? seriesTitle;
  final MovieShareAction shareAction;
  final MovieAmbientResolver? ambientResolver;
  final EpisodePlaybackContext? episodePlayback;
  final bool autoplayNextEpisodes;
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
  String? _preferredSubtitleLanguage;
  String? _sessionMediaAssetId;
  List<PlayerSubtitleTrack> _sessionSubtitleTracks = const [];

  List<PlayerSubtitleTrack> get _subtitleTracks => _sessionMediaAssetId == null
      ? widget.subtitleTracks
      : _sessionSubtitleTracks;

  String get _mediaAssetId =>
      _sessionMediaAssetId ?? widget.mediaAssetId ?? widget.titleId;

  Duration? _initialResumePosition;

  EpisodePlaybackContext? _activeEpisodePlayback;
  EpisodePlaybackTarget? _upNext;
  Timer? _autoplayTimer;
  int _autoplaySecondsRemaining = 10;
  var _completionHandled = false;

  PlaybackProgressCoordinator? _progressCoordinator;

  MoviePlaybackSnapshot get _snapshot =>
      _driver?.snapshot ?? const MoviePlaybackSnapshot();

  String get _title =>
      _activeEpisodePlayback?.target.episode.title ?? widget.title;

  Future<PlaybackSession> _loadPlaybackSession() {
    final episodePlayback = _activeEpisodePlayback;
    if (episodePlayback != null) {
      return episodePlayback.loadSession(
        episodePlayback.target,
        _quality,
        _selectedSubtitleId,
      );
    }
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

    _activeEpisodePlayback = widget.episodePlayback;

    if (widget.saveProgress != null || _activeEpisodePlayback != null) {
      _progressCoordinator = PlaybackProgressCoordinator(
        save: (position, duration) async {
          final episodePlayback = _activeEpisodePlayback;
          if (episodePlayback != null) {
            await episodePlayback.saveProgress(
              episodePlayback.target,
              position,
              duration,
            );
            return;
          }
          await widget.saveProgress?.call(position, duration);
        },
      );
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
          final preferredLanguage = _preferredSubtitleLanguage;
          final matchingTrack = preferredLanguage == null
              ? null
              : _sessionSubtitleTracks
                    .where((track) => track.languageCode == preferredLanguage)
                    .firstOrNull;
          if (!_sessionSubtitleTracks.any(
            (track) => track.id == _selectedSubtitleId,
          )) {
            _selectedSubtitleId = matchingTrack?.id;
          }
        }
      });

      await driver.initialize();

      final selectedTrack = _subtitleTracks
          .where((track) => track.id == _selectedSubtitleId)
          .firstOrNull;
      if (selectedTrack != null && driver.supportsInPlaceSubtitleSelection) {
        await driver.setSubtitleTrack(selectedTrack);
      }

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
      if (_activeEpisodePlayback != null &&
          !_completionHandled &&
          snapshot.position >= snapshot.duration - const Duration(seconds: 1)) {
        _completionHandled = true;
        unawaited(_showEpisodeCompletion());
      }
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

    final progress =
        _activeEpisodePlayback?.initialProgress ??
        widget.initialProgress ??
        await _loadProgressSafely();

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
      final episodePlayback = _activeEpisodePlayback;
      if (episodePlayback != null) {
        return await episodePlayback.loadProgress(episodePlayback.target);
      }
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

  Future<void> _dismissCompletionAndReplay() async {
    if (mounted) {
      setState(() {
        _completionHandled = false;
        _upNext = null;
      });
    }
    await _replay();
  }

  Future<void> _showEpisodeCompletion() async {
    final episodePlayback = _activeEpisodePlayback;
    if (episodePlayback == null) return;

    await _forceSave();
    try {
      final neighbors = await episodePlayback.loadNeighbors(
        episodePlayback.target,
      );
      if (!mounted || _activeEpisodePlayback != episodePlayback) return;
      setState(() {
        _upNext = neighbors.next;
        _autoplaySecondsRemaining = 10;
      });
      if (neighbors.next != null && widget.autoplayNextEpisodes) {
        _startAutoplayCountdown();
      }
    } catch (_) {
      // The completed episode remains playable if a fresh catalogue lookup is
      // unavailable. We deliberately never guess a next episode.
    }
  }

  void _startAutoplayCountdown() {
    _autoplayTimer?.cancel();
    _autoplayTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted || _upNext == null) {
        timer.cancel();
        return;
      }
      if (_autoplaySecondsRemaining <= 1) {
        timer.cancel();
        unawaited(_playEpisode(_upNext!));
        return;
      }
      setState(() => _autoplaySecondsRemaining--);
    });
  }

  void _cancelAutoplay() {
    _autoplayTimer?.cancel();
    _autoplayTimer = null;
    if (mounted) setState(() => _upNext = null);
  }

  Future<void> _playEpisode(EpisodePlaybackTarget target) async {
    final current = _activeEpisodePlayback;
    if (current == null) return;
    _autoplayTimer?.cancel();
    _autoplayTimer = null;
    await _forceSave();

    final selectedTrack = _subtitleTracks
        .where((track) => track.id == _selectedSubtitleId)
        .firstOrNull;
    final preferredLanguage = selectedTrack?.languageCode;

    if (!mounted) return;
    setState(() {
      _activeEpisodePlayback = EpisodePlaybackContext(
        target: target,
        loadSession: current.loadSession,
        loadProgress: current.loadProgress,
        saveProgress: current.saveProgress,
        loadNeighbors: current.loadNeighbors,
      );
      _upNext = null;
      _preferredSubtitleLanguage = preferredLanguage;
      _selectedSubtitleId = null;
      _sessionMediaAssetId = null;
      _sessionSubtitleTracks = const [];
      _initialProgressResolved = false;
      _initialResumePosition = null;
      _completionHandled = false;
      _automaticSessionRefreshUsed = false;
    });
    await _startPlayback();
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
    final driver = _driver;
    final selectsTrackInPlace =
        driver?.supportsInPlaceSubtitleSelection ?? false;
    final callback = widget.onSubtitleTrackChanged;
    final canRefreshConfiguredSession =
        widget.loadPlaybackSessionForConfiguration != null ||
        _activeEpisodePlayback != null;
    if (track != null &&
        callback == null &&
        !canRefreshConfiguredSession &&
        !selectsTrackInPlace) {
      return;
    }
    final changed = _selectedSubtitleId != id;
    setState(() {
      _selectedSubtitleId = id;
      _preferredSubtitleLanguage = track?.languageCode;
    });

    await callback?.call(track);
    if (!mounted) return;

    if (selectsTrackInPlace) {
      // The browser receives the actual HLS text tracks. Selecting one in
      // place avoids restarting protected playback and makes the choice take
      // effect as soon as hls.js exposes the track.
      await driver?.setSubtitleTrack(track);
      return;
    }

    if (changed && canRefreshConfiguredSession) {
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
            : Stack(
                fit: StackFit.expand,
                children: [
                  MovieAmbientSurface(
                    backdropRef: widget.shareTitle?.backdropRef,
                    posterRef: widget.shareTitle?.posterRef,
                    resolver: widget.ambientResolver,
                    builder: (context, palette) => StreamingPlayerChrome(
                      keyPrefix: 'movie-player',
                      ambientAccent: palette.accent,
                      title: _activeEpisodePlayback == null
                          ? _title
                          : widget.seriesTitle ?? 'Series',
                      subtitle: _activeEpisodePlayback == null
                          ? null
                          : 'S${_activeEpisodePlayback!.target.episode.seasonNumber} E${_activeEpisodePlayback!.target.episode.episodeNumber} · $_title',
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
                          _activeEpisodePlayback == null &&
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
                      onSubtitleSelected: (id) =>
                          unawaited(_selectSubtitle(id)),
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
                      onSeek: (position) =>
                          unawaited(_driver?.seekTo(position)),
                      onPlaybackSpeedChanged: (speed) =>
                          unawaited(_setPlaybackSpeed(speed)),
                      onReplay: () => unawaited(_replay()),
                    ),
                  ),
                  if (_activeEpisodePlayback != null && _completionHandled)
                    _EpisodeCompletionCard(
                      next: _upNext,
                      secondsRemaining: _autoplaySecondsRemaining,
                      autoplayEnabled: widget.autoplayNextEpisodes,
                      onPlayNext: _upNext == null
                          ? null
                          : () => unawaited(_playEpisode(_upNext!)),
                      onCancel: _upNext == null ? null : _cancelAutoplay,
                      onReplay: _upNext == null
                          ? () => unawaited(_dismissCompletionAndReplay())
                          : null,
                    ),
                ],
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
    _autoplayTimer?.cancel();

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

class _EpisodeCompletionCard extends StatelessWidget {
  const _EpisodeCompletionCard({
    required this.next,
    required this.secondsRemaining,
    required this.autoplayEnabled,
    required this.onPlayNext,
    required this.onCancel,
    required this.onReplay,
  });

  final EpisodePlaybackTarget? next;
  final int secondsRemaining;
  final bool autoplayEnabled;
  final VoidCallback? onPlayNext;
  final VoidCallback? onCancel;
  final VoidCallback? onReplay;

  @override
  Widget build(BuildContext context) {
    final nextEpisode = next;
    return ColoredBox(
      color: const Color(0xD9000000),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: Card(
            color: const Color(0xFF111827),
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.large),
              child: nextEpisode == null
                  ? Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.check_circle_outline_rounded, size: 38),
                        SizedBox(height: AppSpacing.small),
                        Text(
                          'Season complete',
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        SizedBox(height: AppSpacing.small),
                        Text(
                          'You’ve finished every available episode.',
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: AppSpacing.medium),
                        FilledButton(
                          key: const ValueKey('episode-replay'),
                          onPressed: onReplay,
                          child: const Text('Replay'),
                        ),
                      ],
                    )
                  : Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(
                          width: 116,
                          child: AspectRatio(
                            aspectRatio: 16 / 9,
                            child: CatalogueArtwork(
                              reference: nextEpisode.episode.artworkRef,
                              expiresAt: nextEpisode.episode.artworkExpiresAt,
                              variant: CatalogueArtworkVariant.backdrop,
                              borderRadius: 8,
                            ),
                          ),
                        ),
                        const SizedBox(width: AppSpacing.medium),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Text(
                                'Up next',
                                style: TextStyle(fontWeight: FontWeight.w800),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                nextEpisode.label,
                                style: const TextStyle(
                                  fontSize: 17,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                              if (autoplayEnabled) ...[
                                const SizedBox(height: 3),
                                Text('Playing in $secondsRemaining seconds'),
                              ],
                              const SizedBox(height: AppSpacing.medium),
                              Wrap(
                                spacing: AppSpacing.small,
                                runSpacing: AppSpacing.small,
                                children: [
                                  FilledButton(
                                    key: const ValueKey('episode-play-next'),
                                    onPressed: onPlayNext,
                                    child: const Text('Play now'),
                                  ),
                                  OutlinedButton(
                                    key: const ValueKey('episode-cancel-next'),
                                    onPressed: onCancel,
                                    child: const Text('Cancel'),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
            ),
          ),
        ),
      ),
    );
  }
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
