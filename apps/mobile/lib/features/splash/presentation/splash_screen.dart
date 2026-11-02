import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../design_system/tokens/app_colors.dart';
import '../splash_timeline.dart';
import 'widgets/blue_aperture_splash.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({
    required this.onCompleted,
    this.testOnlyContent,
    this.testOnlyDisableTimeline = false,
    super.key,
  });

  final VoidCallback onCompleted;

  /// Lets bounded tests prove that navigation is owned by the root rather than
  /// by any presentation child. Application code never supplies this.
  @visibleForTesting
  final Widget? testOnlyContent;

  /// Leaves the root controller idle so tests can exercise the failsafe timer.
  @visibleForTesting
  final bool testOnlyDisableTimeline;

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  bool _hasStarted = false;
  bool _navigationRequested = false;
  bool _reducedMotion = false;
  Timer? _navigationFailsafe;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: SplashTimeline.studioIdentDuration,
    )..addStatusListener(_handleAnimationStatus);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_hasStarted) return;

    _hasStarted = true;
    _reducedMotion = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    _controller.duration = _reducedMotion
        ? SplashTimeline.reducedMotionIdentDuration
        : SplashTimeline.studioIdentDuration;
    _navigationFailsafe = Timer(
      SplashTimeline.failsafeDurationFor(reducedMotion: _reducedMotion),
      _requestNavigation,
    );
    if (!widget.testOnlyDisableTimeline) _controller.forward();
  }

  @override
  void dispose() {
    _navigationFailsafe?.cancel();
    _controller
      ..removeStatusListener(_handleAnimationStatus)
      ..dispose();
    super.dispose();
  }

  void _handleAnimationStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed) _requestNavigation();
  }

  void _requestNavigation() {
    if (_navigationRequested || !mounted) return;
    _navigationRequested = true;
    _navigationFailsafe?.cancel();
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
          child:
              widget.testOnlyContent ??
              BlueApertureSplash(
                timeline: _controller,
                reducedMotion: _reducedMotion,
              ),
        ),
      ),
    );
  }
}
