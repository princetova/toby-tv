import 'dart:async';

import 'package:flutter/material.dart';

import '../../../design_system/tokens/app_colors.dart';
import '../../../design_system/tokens/app_spacing.dart';
import '../../playback/presentation/streaming_player_chrome.dart';
import '../../product/application/local_preferences.dart';
import 'offline_playback_driver.dart';
import 'offline_playback_factory.dart';

class OfflineMoviePlayerScreen extends StatefulWidget {
  const OfflineMoviePlayerScreen({
    required this.title,
    required this.localPath,
    required this.mediaAssetId,
    this.fileExists,
    this.onWatched,
    this.driverFactory = createOfflinePlaybackDriver,
    this.subtitleTracks = const [],
    this.onSubtitleTrackChanged,
    this.subtitleStyleStore,
    this.systemUiController = const SystemPlayerSystemUiController(),
    this.controlsHideDelay = const Duration(milliseconds: 2500),
    super.key,
  }) : assert(
         subtitleTracks.length == 0 || onSubtitleTrackChanged != null,
         'Subtitle tracks require a selection callback.',
       );

  final String title;
  final String localPath;
  final String mediaAssetId;
  final Future<bool> Function()? fileExists;
  final Future<void> Function()? onWatched;
  final OfflinePlaybackDriverFactory driverFactory;
  final List<PlayerSubtitleTrack> subtitleTracks;
  final Future<void> Function(PlayerSubtitleTrack? track)?
  onSubtitleTrackChanged;
  final LocalPreferenceStore? subtitleStyleStore;
  final PlayerSystemUiController systemUiController;
  final Duration controlsHideDelay;

  @override
  State<OfflineMoviePlayerScreen> createState() =>
      _OfflineMoviePlayerScreenState();
}

class _OfflineMoviePlayerScreenState extends State<OfflineMoviePlayerScreen> {
  OfflinePlaybackDriver? _driver;
  String? _error;
  var _starting = true;
  var _playbackSpeed = 1.0;
  var _exitRequested = false;
  var _systemUiRestored = false;
  var _systemUiRestoreScheduled = false;
  ModalRoute<dynamic>? _playerRoute;
  String? _selectedSubtitleId;
  var _reportedWatched = false;

  OfflinePlaybackSnapshot get _snapshot =>
      _driver?.snapshot ?? const OfflinePlaybackSnapshot();

  @override
  void initState() {
    super.initState();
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
    await _start();
  }

  Future<void> _start() async {
    if (!mounted) return;
    setState(() {
      _starting = true;
      _error = null;
    });
    final fileExists = widget.fileExists;
    if (fileExists != null && !await fileExists()) {
      if (mounted) {
        setState(() {
          _starting = false;
          _error = 'The saved video is missing. Delete it and download again.';
        });
      }
      return;
    }
    final previous = _driver;
    if (previous != null) {
      previous.removeListener(_changed);
      await previous.close();
      _driver = null;
    }
    OfflinePlaybackDriver? driver;
    try {
      driver = widget.driverFactory(widget.localPath);
      driver.addListener(_changed);
      _driver = driver;
      await driver.initialize();
      await driver.setPlaybackSpeed(_playbackSpeed);
      await driver.play();
      if (mounted) setState(() {});
    } catch (_) {
      if (driver != null) {
        driver.removeListener(_changed);
        await driver.close();
      }
      if (mounted) {
        setState(
          () => _error =
              'The saved video could not be opened. Delete it and download again.',
        );
      }
    } finally {
      if (mounted) setState(() => _starting = false);
    }
  }

  void _changed() {
    if (_snapshot.error != null) {
      _error = 'The saved video could not be played.';
    }
    final duration = _snapshot.duration;
    if (!_reportedWatched &&
        duration > Duration.zero &&
        _snapshot.position.inMilliseconds / duration.inMilliseconds >= 0.9) {
      _reportedWatched = true;
      unawaited(_reportWatched());
    }
    if (mounted) setState(() {});
  }

  Future<void> _reportWatched() async {
    try {
      await widget.onWatched?.call();
    } catch (_) {
      // Offline playback remains usable if manifest persistence fails.
    }
  }

  Future<void> _togglePlay() async {
    try {
      if (_snapshot.playing) {
        await _driver?.pause();
      } else {
        await _driver?.play();
      }
    } catch (_) {
      if (mounted) setState(() => _error = 'Playback could not continue.');
    }
  }

  Future<void> _setPlaybackSpeed(double speed) async {
    if (_playbackSpeed == speed) return;
    setState(() => _playbackSpeed = speed);
    try {
      await _driver?.setPlaybackSpeed(speed);
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Playback speed could not be changed.');
      }
    }
  }

  Future<void> _selectSubtitle(String? id) async {
    final track = id == null
        ? null
        : widget.subtitleTracks.where((item) => item.id == id).firstOrNull;
    if (id != null && track == null) return;
    final callback = widget.onSubtitleTrackChanged;
    if (track != null && callback == null) return;
    await callback?.call(track);
    if (mounted) setState(() => _selectedSubtitleId = id);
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
    _restoreSystemUiAfterRouteDismissal();
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final snapshot = _snapshot;
    return PopScope(
      canPop: true,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) {
          _exitRequested = true;
          _restoreSystemUiAfterRouteDismissal();
        }
      },
      child: Scaffold(
        backgroundColor: Colors.black,
        body: _error != null
            ? Center(
                child: _OfflinePlaybackError(
                  message: _error!,
                  onRetry: _start,
                  onBack: _exitPlayer,
                ),
              )
            : StreamingPlayerChrome(
                keyPrefix: 'offline-player',
                title: widget.title,
                video: snapshot.initialized && _driver != null
                    ? _driver!.buildVideo()
                    : null,
                initialized: snapshot.initialized,
                playing: snapshot.playing,
                buffering: snapshot.buffering,
                starting: _starting,
                position: snapshot.position,
                duration: snapshot.duration,
                aspectRatio: snapshot.aspectRatio,
                mediaAssetId: widget.mediaAssetId,
                captionText: snapshot.captionText,
                playbackSpeed: _playbackSpeed,
                controlsHideDelay: widget.controlsHideDelay,
                subtitleTracks: widget.subtitleTracks,
                selectedSubtitleId: _selectedSubtitleId,
                onSubtitleSelected: (id) => unawaited(_selectSubtitle(id)),
                subtitleStyleStore: widget.subtitleStyleStore,
                onBack: _exitPlayer,
                onPlayPause: () => unawaited(_togglePlay()),
                onSeek: (position) => unawaited(_driver?.seekTo(position)),
                onPlaybackSpeedChanged: (speed) =>
                    unawaited(_setPlaybackSpeed(speed)),
              ),
      ),
    );
  }

  @override
  void dispose() {
    _restoreSystemUiAfterRouteDismissal(waitForRoute: _exitRequested);
    _driver
      ?..removeListener(_changed)
      ..close();
    super.dispose();
  }
}

class _OfflinePlaybackError extends StatelessWidget {
  const _OfflinePlaybackError({
    required this.message,
    required this.onRetry,
    required this.onBack,
  });

  final String message;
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
        const Text(
          'Offline playback unavailable',
          style: TextStyle(
            color: Colors.white,
            fontSize: 22,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: AppSpacing.small),
        Text(
          message,
          textAlign: TextAlign.center,
          style: const TextStyle(color: AppColors.muted),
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
