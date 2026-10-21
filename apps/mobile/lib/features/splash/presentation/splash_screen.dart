import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:video_player/video_player.dart';

import '../../../design_system/tokens/app_colors.dart';
import '../splash_timeline.dart';
import 'widgets/toby_tv_strip_ident.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({required this.onCompleted, super.key});

  final VoidCallback onCompleted;

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  VideoPlayerController? _cinematicVideo;

  bool _hasStarted = false;
  bool _hasCompleted = false;
  bool _reducedMotion = false;
  bool _cinematicVideoReady = false;
  bool _cinematicVideoStarted = false;
  bool _cinematicPassageComplete = false;

  static const _cinematicVideoAsset =
      'assets/video/toby_cinematic_light_passage.mp4';
  static const _cinematicPassageDuration = Duration(milliseconds: 1200);

  @override
  void initState() {
    super.initState();
    _controller =
        AnimationController(
            vsync: this,
            duration: SplashTimeline.studioIdentDuration,
          )
          ..addStatusListener(_handleAnimationStatus)
          ..addListener(_syncCinematicPlayback);
    // First Flutter paint wins. Platform video setup starts on the next turn.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_prepareCinematicVideo());
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_hasStarted) {
      return;
    }

    _hasStarted = true;
    _reducedMotion = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    _controller.duration = _reducedMotion
        ? SplashTimeline.reducedMotionIdentDuration
        : SplashTimeline.studioIdentDuration;
    _controller.forward();
  }

  @override
  void dispose() {
    _controller
      ..removeStatusListener(_handleAnimationStatus)
      ..removeListener(_syncCinematicPlayback)
      ..dispose();
    _cinematicVideo?.removeListener(_syncVideoEnd);
    unawaited(_cinematicVideo?.dispose() ?? Future<void>.value());
    super.dispose();
  }

  void _handleAnimationStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed) {
      _completeOnce();
    }
  }

  Future<void> _prepareCinematicVideo() async {
    final controller = VideoPlayerController.asset(_cinematicVideoAsset);
    _cinematicVideo = controller;
    try {
      await controller.initialize();
      await controller.setVolume(0);
      await controller.seekTo(Duration.zero);
      if (!mounted || _reducedMotion) return;
      controller.addListener(_syncVideoEnd);
      setState(() => _cinematicVideoReady = true);
    } catch (_) {
      // The painter remains a complete splash if video initialization is not
      // supported by a platform or test harness.
      await controller.dispose();
      if (identical(_cinematicVideo, controller)) _cinematicVideo = null;
    }
  }

  void _syncCinematicPlayback() {
    final video = _cinematicVideo;
    if (_reducedMotion || !_cinematicVideoReady || video == null) return;

    if (!_cinematicVideoStarted &&
        _controller.value >= SplashTimeline.videoPrerollStart) {
      _cinematicVideoStarted = true;
      unawaited(_playCinematicPassage(video));
    }
    if (SplashTimeline.handoffAt(_controller.value) > 0 &&
        video.value.isPlaying) {
      unawaited(video.pause());
    }
  }

  void _syncVideoEnd() {
    final video = _cinematicVideo;
    if (video == null ||
        _cinematicPassageComplete ||
        video.value.position < _cinematicPassageDuration) {
      return;
    }
    _cinematicPassageComplete = true;
    unawaited(video.pause());
  }

  Future<void> _playCinematicPassage(VideoPlayerController video) async {
    await video.seekTo(Duration.zero);
    if (mounted && _controller.isAnimating) await video.play();
  }

  void _completeOnce() {
    if (_hasCompleted || !mounted) {
      return;
    }

    _hasCompleted = true;
    widget.onCompleted();
  }

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
        statusBarBrightness: Brightness.dark,
        systemNavigationBarColor: AppColors.splashBackground,
        systemNavigationBarDividerColor: AppColors.splashBackground,
        systemNavigationBarIconBrightness: Brightness.light,
        systemNavigationBarContrastEnforced: false,
      ),
      child: Scaffold(
        backgroundColor: AppColors.splashBackground,
        body: Semantics(
          container: true,
          label: 'TOBY TV splash screen',
          child: TobyTvStripIdent(
            timeline: _controller,
            cinematicLayer: _cinematicVideoReady && !_reducedMotion
                ? _CinematicVideoLayer(
                    controller: _cinematicVideo!,
                    timeline: _controller,
                  )
                : null,
            reducedMotion: _reducedMotion,
          ),
        ),
      ),
    );
  }
}

class _CinematicVideoLayer extends StatelessWidget {
  const _CinematicVideoLayer({
    required this.controller,
    required this.timeline,
  });

  final VideoPlayerController controller;
  final Animation<double> timeline;

  @override
  Widget build(BuildContext context) {
    if (!controller.value.isInitialized) {
      return const SizedBox.expand();
    }
    final videoSize = controller.value.size;
    if (videoSize.isEmpty) return const SizedBox.expand();

    final video = RepaintBoundary(
      child: IgnorePointer(
        child: LayoutBuilder(
          builder: (context, constraints) => ClipRect(
            child: FittedBox(
              fit: BoxFit.cover,
              child: SizedBox(
                width: videoSize.width,
                height: videoSize.height,
                child: VideoPlayer(controller),
              ),
            ),
          ),
        ),
      ),
    );
    return AnimatedBuilder(
      animation: timeline,
      child: video,
      builder: (context, child) => Opacity(
        opacity: SplashTimeline.videoOpacityAt(timeline.value),
        child: child,
      ),
    );
  }
}
