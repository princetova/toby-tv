import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../design_system/tokens/app_colors.dart';

enum SplashLuminousSurface { bar, tile, orb, diamond }

abstract final class SplashGlowStyle {
  static const highlightBlue = Color(0xFF1594F6);
  static const darkCore = Color(0xFF000308);
  static const deepNavy = Color(0xFF001426);

  static const atmosphericBlurRadius = 30.0;
  static const atmosphericSpreadRadius = 3.0;
  static const concentratedBlurRadius = 12.0;
  static const concentratedSpreadRadius = 1.0;
  static const edgeThickness = 1.25;

  static Gradient surfaceGradientFor(SplashLuminousSurface surface) {
    return switch (surface) {
      SplashLuminousSurface.bar => const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          highlightBlue,
          AppColors.brandBlue,
          deepNavy,
          darkCore,
          AppColors.splashBackground,
        ],
        stops: [0, 0.08, 0.24, 0.56, 1],
      ),
      SplashLuminousSurface.tile => const LinearGradient(
        begin: Alignment.bottomLeft,
        end: Alignment.topRight,
        colors: [
          AppColors.splashBackground,
          darkCore,
          deepNavy,
          AppColors.brandBlue,
          highlightBlue,
        ],
        stops: [0, 0.32, 0.57, 0.86, 1],
      ),
      SplashLuminousSurface.orb => const RadialGradient(
        center: Alignment(-0.34, -0.34),
        focal: Alignment(-0.42, -0.42),
        focalRadius: 0.08,
        radius: 1.05,
        colors: [darkCore, deepNavy, AppColors.brandBlue, highlightBlue],
        stops: [0, 0.42, 0.82, 1],
      ),
      SplashLuminousSurface.diamond => const RadialGradient(
        center: Alignment(-0.22, -0.18),
        radius: 1,
        colors: [darkCore, deepNavy, AppColors.brandBlue, highlightBlue],
        stops: [0.08, 0.50, 0.84, 1],
      ),
    };
  }

  static double atmosphericOpacityFor(SplashLuminousSurface surface) {
    return switch (surface) {
      SplashLuminousSurface.bar => 0.16,
      SplashLuminousSurface.tile => 0.17,
      SplashLuminousSurface.orb => 0.20,
      SplashLuminousSurface.diamond => 0.18,
    };
  }

  static double concentratedOpacityFor(SplashLuminousSurface surface) {
    return switch (surface) {
      SplashLuminousSurface.bar => 0.36,
      SplashLuminousSurface.tile => 0.38,
      SplashLuminousSurface.orb => 0.44,
      SplashLuminousSurface.diamond => 0.40,
    };
  }

  static Offset concentratedOffsetFor(SplashLuminousSurface surface) {
    return switch (surface) {
      SplashLuminousSurface.bar => const Offset(0, -2),
      SplashLuminousSurface.tile => const Offset(2, -1),
      SplashLuminousSurface.orb => const Offset(2, 2),
      SplashLuminousSurface.diamond => const Offset(2, 0),
    };
  }

  static LinearGradient edgeGradientFor(
    SplashLuminousSurface surface,
    double intensity,
  ) {
    final (begin, end) = switch (surface) {
      SplashLuminousSurface.bar => (
        Alignment.topCenter,
        Alignment.bottomCenter,
      ),
      SplashLuminousSurface.tile => (Alignment.topRight, Alignment.bottomLeft),
      SplashLuminousSurface.orb => (Alignment.topLeft, Alignment.bottomRight),
      SplashLuminousSurface.diamond => (
        Alignment.topRight,
        Alignment.bottomLeft,
      ),
    };

    return LinearGradient(
      begin: begin,
      end: end,
      colors: [
        highlightBlue.withValues(alpha: 0.92 * intensity),
        AppColors.brandBlue.withValues(alpha: 0.52 * intensity),
        AppColors.brandBlue.withValues(alpha: 0),
      ],
      stops: const [0, 0.42, 1],
    );
  }
}

class SplashLuminousShape extends StatelessWidget {
  const SplashLuminousShape({
    required this.width,
    required this.height,
    required this.surface,
    required this.debugLabel,
    required this.intensity,
    this.borderRadius = BorderRadius.zero,
    this.shape = BoxShape.rectangle,
    super.key,
  });

  final double width;
  final double height;
  final SplashLuminousSurface surface;
  final String debugLabel;
  final double intensity;
  final BorderRadius borderRadius;
  final BoxShape shape;

  @override
  Widget build(BuildContext context) {
    final safeIntensity = intensity.clamp(0.0, 1.0);

    return SizedBox(
      width: width,
      height: height,
      child: Stack(
        key: ValueKey('$debugLabel-glow-stack'),
        alignment: Alignment.center,
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(
            child: DecoratedBox(
              key: ValueKey('$debugLabel-atmospheric-glow'),
              decoration: _decoration(
                boxShadow: [
                  BoxShadow(
                    color: AppColors.brandBlue.withValues(
                      alpha:
                          SplashGlowStyle.atmosphericOpacityFor(surface) *
                          safeIntensity,
                    ),
                    blurRadius: SplashGlowStyle.atmosphericBlurRadius,
                    spreadRadius: SplashGlowStyle.atmosphericSpreadRadius,
                  ),
                ],
              ),
            ),
          ),
          Positioned.fill(
            child: DecoratedBox(
              key: ValueKey('$debugLabel-concentrated-glow'),
              decoration: _decoration(
                boxShadow: [
                  BoxShadow(
                    color: AppColors.brandBlue.withValues(
                      alpha:
                          SplashGlowStyle.concentratedOpacityFor(surface) *
                          safeIntensity,
                    ),
                    offset: SplashGlowStyle.concentratedOffsetFor(surface),
                    blurRadius: SplashGlowStyle.concentratedBlurRadius,
                    spreadRadius: SplashGlowStyle.concentratedSpreadRadius,
                  ),
                ],
              ),
            ),
          ),
          Positioned.fill(
            child: DecoratedBox(
              key: ValueKey('$debugLabel-surface'),
              decoration: _decoration(
                gradient: SplashGlowStyle.surfaceGradientFor(surface),
              ),
            ),
          ),
          Positioned.fill(
            child: CustomPaint(
              key: ValueKey('$debugLabel-illuminated-edge'),
              painter: _SplashDirectionalEdgePainter(
                surface: surface,
                intensity: safeIntensity,
                borderRadius: borderRadius,
                shape: shape,
              ),
            ),
          ),
        ],
      ),
    );
  }

  BoxDecoration _decoration({Gradient? gradient, List<BoxShadow>? boxShadow}) {
    return BoxDecoration(
      shape: shape,
      borderRadius: shape == BoxShape.rectangle ? borderRadius : null,
      gradient: gradient,
      boxShadow: boxShadow,
    );
  }
}

class _SplashDirectionalEdgePainter extends CustomPainter {
  const _SplashDirectionalEdgePainter({
    required this.surface,
    required this.intensity,
    required this.borderRadius,
    required this.shape,
  });

  final SplashLuminousSurface surface;
  final double intensity;
  final BorderRadius borderRadius;
  final BoxShape shape;

  @override
  void paint(Canvas canvas, Size size) {
    final edgeInset = SplashGlowStyle.edgeThickness / 2;
    final edgeRect = (Offset.zero & size).deflate(edgeInset);
    final edgePaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = SplashGlowStyle.edgeThickness
      ..shader = SplashGlowStyle.edgeGradientFor(
        surface,
        intensity,
      ).createShader(edgeRect);

    if (shape == BoxShape.circle) {
      canvas.drawOval(edgeRect, edgePaint);

      final crescentPaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = SplashGlowStyle.edgeThickness * 1.15
        ..color = SplashGlowStyle.highlightBlue.withValues(
          alpha: 0.62 * intensity,
        );
      canvas.drawArc(
        edgeRect.deflate(SplashGlowStyle.edgeThickness),
        -math.pi * 0.22,
        math.pi * 0.62,
        false,
        crescentPaint,
      );
      return;
    }

    canvas.drawRRect(borderRadius.toRRect(edgeRect), edgePaint);
  }

  @override
  bool shouldRepaint(_SplashDirectionalEdgePainter oldDelegate) {
    return surface != oldDelegate.surface ||
        intensity != oldDelegate.intensity ||
        borderRadius != oldDelegate.borderRadius ||
        shape != oldDelegate.shape;
  }
}
