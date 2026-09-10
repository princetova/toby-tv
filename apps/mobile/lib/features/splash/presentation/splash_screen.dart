import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../design_system/tokens/app_colors.dart';
import '../splash_assets.dart';
import '../splash_timeline.dart';
import 'widgets/splash_brush_sequence.dart';
import 'widgets/splash_diamond_reveal.dart';
import 'widgets/splash_glowing_tile.dart';
import 'widgets/splash_wordmark.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({required this.onCompleted, super.key});

  final VoidCallback onCompleted;

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _timeline;

  bool _hasStarted = false;
  bool _hasCompleted = false;
  bool _reducedMotion = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: SplashTimeline.totalDuration,
    )..addStatusListener(_handleAnimationStatus);
    _timeline = Tween<double>(
      begin: 0,
      end: 1,
    ).animate(CurvedAnimation(parent: _controller, curve: Curves.linear));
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
        ? SplashTimeline.reducedMotionDuration
        : SplashTimeline.totalDuration;
    unawaited(_prepareAssetsAndStart());
  }

  @override
  void dispose() {
    _controller
      ..removeStatusListener(_handleAnimationStatus)
      ..dispose();
    super.dispose();
  }

  void _handleAnimationStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed) {
      _completeOnce();
    }
  }

  void _completeOnce() {
    if (_hasCompleted || !mounted) {
      return;
    }

    _hasCompleted = true;
    widget.onCompleted();
  }

  Future<void> _prepareAssetsAndStart() async {
    final assets = _reducedMotion
        ? const [SplashAssets.wordmark]
        : SplashAssets.all;

    try {
      await Future.wait<void>(
        assets.map((asset) => precacheImage(AssetImage(asset), context)),
      );
    } finally {
      if (mounted) {
        _controller.forward();
      }
    }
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
          child: AnimatedBuilder(
            animation: _timeline,
            builder: (context, child) {
              return LayoutBuilder(
                builder: (context, constraints) {
                  final viewport = Size(
                    constraints.maxWidth,
                    constraints.maxHeight,
                  );

                  if (_reducedMotion) {
                    return _ReducedMotionSplash(viewport: viewport);
                  }

                  return Stack(
                    key: const ValueKey('splash-screen'),
                    fit: StackFit.expand,
                    clipBehavior: Clip.none,
                    children: [
                      const ColoredBox(color: AppColors.splashBackground),
                      SplashGlowingTile(
                        timelineValue: _timeline.value,
                        viewport: viewport,
                      ),
                      SplashBrushSequence(
                        timelineValue: _timeline.value,
                        viewport: viewport,
                      ),
                      SplashWordmark(
                        timelineValue: _timeline.value,
                        viewport: viewport,
                      ),
                      SplashDiamondReveal(
                        timelineValue: _timeline.value,
                        viewport: viewport,
                      ),
                    ],
                  );
                },
              );
            },
          ),
        ),
      ),
    );
  }
}

class _ReducedMotionSplash extends StatelessWidget {
  const _ReducedMotionSplash({required this.viewport});

  final Size viewport;

  @override
  Widget build(BuildContext context) {
    return Stack(
      key: const ValueKey('splash-screen-reduced-motion'),
      fit: StackFit.expand,
      clipBehavior: Clip.none,
      children: [
        const ColoredBox(color: AppColors.splashBackground),
        SplashWordmark(
          timelineValue: 1,
          viewport: viewport,
          reducedMotion: true,
        ),
      ],
    );
  }
}
