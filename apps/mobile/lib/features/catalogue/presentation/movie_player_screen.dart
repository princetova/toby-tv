import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:video_player/video_player.dart';

import '../../../design_system/tokens/app_colors.dart';
import '../../../design_system/tokens/app_spacing.dart';

@immutable
class MoviePlaybackSnapshot {
  const MoviePlaybackSnapshot({
    this.initialized = false,
    this.playing = false,
    this.buffering = false,
    this.position = Duration.zero,
    this.duration = Duration.zero,
    this.aspectRatio = 16 / 9,
    this.error,
  });

  final bool initialized;
  final bool playing;
  final bool buffering;
  final Duration position;
  final Duration duration;
  final double aspectRatio;
  final String? error;
}

abstract class MoviePlaybackDriver extends ChangeNotifier {
  MoviePlaybackSnapshot get snapshot;
  Widget buildVideo();
  Future<void> initialize();
  Future<void> play();
  Future<void> pause();
  Future<void> seekTo(Duration position);
  Future<void> close();
}

typedef MoviePlaybackDriverFactory = MoviePlaybackDriver Function(Uri uri);

MoviePlaybackDriver createMoviePlaybackDriver(Uri uri) =>
    _VideoPlayerPlaybackDriver(uri);

class MoviePlayerScreen extends StatefulWidget {
  const MoviePlayerScreen({
    required this.title,
    required this.streamUri,
    this.driverFactory = createMoviePlaybackDriver,
    super.key,
  });

  final String title;
  final Uri streamUri;
  final MoviePlaybackDriverFactory driverFactory;

  @override
  State<MoviePlayerScreen> createState() => _MoviePlayerScreenState();
}

class _MoviePlayerScreenState extends State<MoviePlayerScreen>
    with WidgetsBindingObserver {
  MoviePlaybackDriver? _driver;
  Object? _startupError;
  var _starting = true;
  var _fullscreen = false;

  MoviePlaybackSnapshot get _snapshot =>
      _driver?.snapshot ?? const MoviePlaybackSnapshot();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_startPlayback());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed && _snapshot.playing) {
      unawaited(_driver?.pause());
    }
  }

  Future<void> _startPlayback() async {
    final previous = _driver;
    if (previous != null) {
      previous.removeListener(_onDriverChanged);
      await previous.close();
    }
    final driver = widget.driverFactory(widget.streamUri);
    driver.addListener(_onDriverChanged);
    if (!mounted) {
      await driver.close();
      return;
    }
    setState(() {
      _driver = driver;
      _startupError = null;
      _starting = true;
    });
    try {
      await driver.initialize();
      await driver.play();
    } catch (error) {
      if (mounted) setState(() => _startupError = error);
    } finally {
      if (mounted) setState(() => _starting = false);
    }
  }

  void _onDriverChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _toggleFullscreen() async {
    final next = !_fullscreen;
    setState(() => _fullscreen = next);
    if (next) {
      await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
      await SystemChrome.setPreferredOrientations(const [
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
      ]);
    } else {
      await _restoreSystemUi();
    }
  }

  Future<void> _restoreSystemUi() async {
    await SystemChrome.setPreferredOrientations(DeviceOrientation.values);
    await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  }

  @override
  Widget build(BuildContext context) {
    final error = _startupError ?? _snapshot.error;
    return PopScope(
      canPop: !_fullscreen,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _fullscreen) unawaited(_toggleFullscreen());
      },
      child: Scaffold(
        backgroundColor: Colors.black,
        appBar: _fullscreen
            ? null
            : AppBar(
                backgroundColor: Colors.black,
                foregroundColor: Colors.white,
                title: Text(widget.title, overflow: TextOverflow.ellipsis),
              ),
        body: SafeArea(
          top: !_fullscreen,
          bottom: !_fullscreen,
          child: Center(
            child: error != null
                ? _PlaybackError(
                    onRetry: _startPlayback,
                    onBack: () => Navigator.of(context).maybePop(),
                  )
                : _PlayerSurface(
                    driver: _driver,
                    snapshot: _snapshot,
                    starting: _starting,
                    fullscreen: _fullscreen,
                    onPlayPause: () => unawaited(
                      _snapshot.playing ? _driver?.pause() : _driver?.play(),
                    ),
                    onSeek: (position) => unawaited(_driver?.seekTo(position)),
                    onFullscreen: () => unawaited(_toggleFullscreen()),
                  ),
          ),
        ),
      ),
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    final driver = _driver;
    if (driver != null) {
      driver.removeListener(_onDriverChanged);
      unawaited(driver.close());
    }
    if (_fullscreen) unawaited(_restoreSystemUi());
    super.dispose();
  }
}

class _PlayerSurface extends StatelessWidget {
  const _PlayerSurface({
    required this.driver,
    required this.snapshot,
    required this.starting,
    required this.fullscreen,
    required this.onPlayPause,
    required this.onSeek,
    required this.onFullscreen,
  });

  final MoviePlaybackDriver? driver;
  final MoviePlaybackSnapshot snapshot;
  final bool starting;
  final bool fullscreen;
  final VoidCallback onPlayPause;
  final ValueChanged<Duration> onSeek;
  final VoidCallback onFullscreen;

  @override
  Widget build(BuildContext context) {
    final durationMilliseconds = snapshot.duration.inMilliseconds;
    final maximum = durationMilliseconds <= 0
        ? 1.0
        : durationMilliseconds.toDouble();
    final value = snapshot.position.inMilliseconds
        .clamp(0, maximum.toInt())
        .toDouble();
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 1280),
      child: AspectRatio(
        aspectRatio: snapshot.aspectRatio > 0 ? snapshot.aspectRatio : 16 / 9,
        child: ColoredBox(
          color: Colors.black,
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (snapshot.initialized && driver != null) driver!.buildVideo(),
              if (starting || !snapshot.initialized)
                const Center(
                  child: CircularProgressIndicator(
                    key: ValueKey('movie-player-loading'),
                    color: AppColors.brandBlue,
                  ),
                ),
              if (snapshot.buffering && snapshot.initialized)
                const Center(
                  child: CircularProgressIndicator(color: Colors.white),
                ),
              if (snapshot.initialized)
                Align(
                  alignment: Alignment.bottomCenter,
                  child: DecoratedBox(
                    decoration: const BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Colors.transparent, Color(0xE6000000)],
                      ),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(
                        AppSpacing.small,
                        AppSpacing.large,
                        AppSpacing.small,
                        AppSpacing.small,
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Slider(
                            key: const ValueKey('movie-player-seek'),
                            min: 0,
                            max: maximum,
                            value: value,
                            onChanged: (next) =>
                                onSeek(Duration(milliseconds: next.round())),
                          ),
                          Row(
                            children: [
                              IconButton(
                                key: const ValueKey('movie-player-play-pause'),
                                tooltip: snapshot.playing ? 'Pause' : 'Play',
                                onPressed: onPlayPause,
                                icon: Icon(
                                  snapshot.playing
                                      ? Icons.pause_rounded
                                      : Icons.play_arrow_rounded,
                                ),
                              ),
                              Expanded(
                                child: Text(
                                  '${_formatDuration(snapshot.position)} / '
                                  '${_formatDuration(snapshot.duration)}',
                                  key: const ValueKey('movie-player-time'),
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontFeatures: [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                              ),
                              IconButton(
                                key: const ValueKey('movie-player-fullscreen'),
                                tooltip: fullscreen
                                    ? 'Exit fullscreen'
                                    : 'Fullscreen',
                                onPressed: onFullscreen,
                                icon: Icon(
                                  fullscreen
                                      ? Icons.fullscreen_exit_rounded
                                      : Icons.fullscreen_rounded,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PlaybackError extends StatelessWidget {
  const _PlaybackError({required this.onRetry, required this.onBack});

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
          'We couldn’t play this video',
          style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: AppSpacing.small),
        const Text(
          'Check your connection and try again.',
          style: TextStyle(color: AppColors.muted),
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

String _formatDuration(Duration value) {
  final hours = value.inHours;
  final minutes = value.inMinutes.remainder(60).toString().padLeft(2, '0');
  final seconds = value.inSeconds.remainder(60).toString().padLeft(2, '0');
  return hours > 0 ? '$hours:$minutes:$seconds' : '${value.inMinutes}:$seconds';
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

  void _relayChange() {
    if (!_closed) notifyListeners();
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
