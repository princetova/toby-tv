import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../splash_timeline.dart';
import 'splash_luminous_shape.dart';

class SplashDiamondReveal extends StatelessWidget {
  const SplashDiamondReveal({
    required this.timelineValue,
    required this.viewport,
    super.key,
  });

  final double timelineValue;
  final Size viewport;

  @override
  Widget build(BuildContext context) {
    final progress = SplashTimeline.diamondReveal.transform(timelineValue);
    final diagonal = math.sqrt(
      (viewport.width * viewport.width) + (viewport.height * viewport.height),
    );
    final baseSize = math.min(viewport.width, viewport.height);
    final targetSize = diagonal * 1.45;
    final scale = _lerp(68 / baseSize, targetSize / baseSize, progress);
    final horizontalOffset = viewport.width * 0.74 * (1 - progress);
    final revealOpacity = (progress / 0.16).clamp(0.0, 1.0);
    final glowIntensity = SplashTimeline.glowIntensityAt(timelineValue);

    return Positioned.fill(
      child: IgnorePointer(
        child: Opacity(
          opacity: revealOpacity,
          child: Transform.translate(
            offset: Offset(horizontalOffset, 0),
            child: Center(
              child: Transform.scale(
                scale: scale,
                child: Transform.rotate(
                  angle: (math.pi / 4) + (progress * 0.06),
                  child: SplashLuminousShape(
                    key: const ValueKey('splash-diamond'),
                    width: baseSize,
                    height: baseSize,
                    surface: SplashLuminousSurface.diamond,
                    debugLabel: 'final-diamond',
                    intensity: glowIntensity,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  double _lerp(double start, double end, double progress) {
    return start + ((end - start) * progress.clamp(0.0, 1.0));
  }
}
