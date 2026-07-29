import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../design_system/tokens/app_spacing.dart';
import '../../splash_assets.dart';
import '../../splash_timeline.dart';
import 'splash_luminous_shape.dart';

abstract final class SplashWordmarkLayout {
  static const logoGroupAlignment = Alignment(0, 0.02);
  static const assetAspectRatio = 345 / 181;

  static double wordmarkWidthFor(double viewportWidth) {
    return (viewportWidth * 0.325).clamp(112.0, 180.0);
  }

  static double wordmarkHeightFor(double viewportWidth) {
    return wordmarkWidthFor(viewportWidth) / assetAspectRatio;
  }
}

class SplashWordmark extends StatelessWidget {
  const SplashWordmark({
    required this.timelineValue,
    required this.viewport,
    this.reducedMotion = false,
    super.key,
  });

  final double timelineValue;
  final Size viewport;
  final bool reducedMotion;

  @override
  Widget build(BuildContext context) {
    final shortestSide = math.min(viewport.width, viewport.height);
    final orbSize = (shortestSide * 0.062).clamp(20.0, 28.0);
    final wordmarkWidth = SplashWordmarkLayout.wordmarkWidthFor(viewport.width);
    final wordmarkHeight = SplashWordmarkLayout.wordmarkHeightFor(
      viewport.width,
    );
    final orbOpacity = reducedMotion
        ? 1.0
        : SplashTimeline.orbOpacityAt(timelineValue);
    final revealFactor = reducedMotion
        ? 1.0
        : SplashTimeline.wordmarkRevealFactorAt(timelineValue);
    final wordmarkOpacity = reducedMotion
        ? 1.0
        : SplashTimeline.wordmarkOpacityAt(timelineValue);
    final glowIntensity = reducedMotion
        ? 1.0
        : SplashTimeline.glowIntensityAt(timelineValue);
    final wordmarkLeft = orbSize * 0.72;
    final groupWidth = wordmarkLeft + wordmarkWidth + AppSpacing.extraSmall;
    final groupHeight = math.max(orbSize, wordmarkHeight);
    final wordmarkOffset =
        (-AppSpacing.small) +
        ((AppSpacing.small + AppSpacing.extraSmall) * revealFactor);

    return Positioned.fill(
      child: IgnorePointer(
        child: Align(
          alignment: SplashWordmarkLayout.logoGroupAlignment,
          child: SizedBox(
            key: const ValueKey('splash-logo-group'),
            width: groupWidth,
            height: groupHeight,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned(
                  left: wordmarkLeft,
                  top: (groupHeight - wordmarkHeight) / 2,
                  child: ExcludeSemantics(
                    excluding: wordmarkOpacity <= 0.01 || revealFactor <= 0.01,
                    child: Opacity(
                      key: const ValueKey('splash-wordmark-opacity'),
                      opacity: wordmarkOpacity,
                      child: ClipRect(
                        child: Align(
                          key: const ValueKey('splash-wordmark-reveal'),
                          alignment: Alignment.centerLeft,
                          widthFactor: revealFactor,
                          child: Transform.translate(
                            offset: Offset(wordmarkOffset, 0),
                            child: SizedBox(
                              key: const ValueKey('splash-wordmark'),
                              width: wordmarkWidth,
                              height: wordmarkHeight,
                              child: Image.asset(
                                SplashAssets.wordmark,
                                key: const ValueKey(SplashAssets.wordmark),
                                fit: BoxFit.contain,
                                alignment: Alignment.centerLeft,
                                filterQuality: FilterQuality.high,
                                semanticLabel: 'TOBY TV',
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                Positioned(
                  left: 0,
                  top: (groupHeight - orbSize) / 2,
                  child: ExcludeSemantics(
                    child: Opacity(
                      opacity: orbOpacity,
                      child: SplashLuminousShape(
                        key: const ValueKey('splash-orb'),
                        width: orbSize,
                        height: orbSize,
                        surface: SplashLuminousSurface.orb,
                        debugLabel: 'wordmark-orb',
                        intensity: glowIntensity,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
