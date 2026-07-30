import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../splash_timeline.dart';
import '../../splash_transition_frame.dart';
import 'splash_luminous_shape.dart';

class SplashGlowingTile extends StatelessWidget {
  const SplashGlowingTile({
    required this.timelineValue,
    required this.viewport,
    super.key,
  });

  final double timelineValue;
  final Size viewport;

  @override
  Widget build(BuildContext context) {
    final shortestSide = math.min(viewport.width, viewport.height);
    final barWidth = (shortestSide * 0.48).clamp(148.0, 210.0);
    final barHeight = (shortestSide * 0.12).clamp(42.0, 58.0);
    final squareSize = (shortestSide * 0.30).clamp(94.0, 130.0);
    final orbSize = (shortestSide * 0.062).clamp(20.0, 28.0);
    final milliseconds = SplashTimeline.millisecondsAt(timelineValue);

    if (milliseconds >= SplashTimeline.brushEnd) {
      return _buildPostBrushTransition(
        squareSize: squareSize,
        orbSize: orbSize,
      );
    }

    return _buildOpeningAndBrushTile(
      barWidth: barWidth,
      barHeight: barHeight,
      squareSize: squareSize,
    );
  }

  Widget _buildOpeningAndBrushTile({
    required double barWidth,
    required double barHeight,
    required double squareSize,
  }) {
    final milliseconds = SplashTimeline.millisecondsAt(timelineValue);
    final barProgress = SplashTimeline.barTransition.transform(timelineValue);
    final Alignment alignment;
    final double rotationTurns;
    final double stageScale;

    if (milliseconds < SplashTimeline.barTransitionEnd) {
      final tileAlignment = SplashTimeline.tileAlignmentAt(timelineValue);
      final tileRotation = SplashTimeline.tileRotationAt(timelineValue);
      final tileScale = SplashTimeline.tileScaleAt(timelineValue);
      alignment = Alignment.lerp(
        const Alignment(0, 0.62),
        tileAlignment,
        barProgress,
      )!;
      rotationTurns = tileRotation * barProgress;
      stageScale = _lerp(1, tileScale, barProgress);
    } else if (milliseconds < SplashTimeline.brushEnd) {
      alignment = SplashTimeline.tileAlignmentAt(timelineValue);
      rotationTurns = SplashTimeline.tileRotationAt(timelineValue);
      stageScale = SplashTimeline.tileScaleAt(timelineValue);
    } else {
      alignment = SplashTimeline.stageConfigurations.last.tileAlignment;
      rotationTurns = SplashTimeline.stageConfigurations.last.tileRotationTurns;
      stageScale = SplashTimeline.stageConfigurations.last.tileScale;
    }

    final width = _lerp(barWidth, squareSize, barProgress);
    final height = _lerp(barHeight, squareSize, barProgress);
    final initialRadius = barHeight / 2;
    final squareRadius = squareSize * 0.24;
    final radius = _lerp(initialRadius, squareRadius, barProgress);
    final glowIntensity = SplashTimeline.glowIntensityAt(timelineValue);
    final barOpacity = 1 - barProgress;
    final tileOpacity = barProgress;

    return Positioned.fill(
      child: IgnorePointer(
        child: Opacity(
          opacity: SplashTimeline.tileOpacityAt(timelineValue),
          child: Align(
            alignment: alignment,
            child: Transform.rotate(
              angle: rotationTurns * math.pi * 2,
              child: Transform.scale(
                scale: stageScale,
                child: SizedBox(
                  key: const ValueKey('splash-glowing-tile'),
                  width: width,
                  height: height,
                  child: Stack(
                    alignment: Alignment.center,
                    clipBehavior: Clip.none,
                    children: [
                      Opacity(
                        opacity: barOpacity,
                        child: SplashLuminousShape(
                          width: width,
                          height: height,
                          surface: SplashLuminousSurface.bar,
                          debugLabel: 'opening-bar',
                          intensity: glowIntensity,
                          borderRadius: BorderRadius.circular(radius),
                        ),
                      ),
                      Opacity(
                        opacity: tileOpacity,
                        child: SplashLuminousShape(
                          width: width,
                          height: height,
                          surface: SplashLuminousSurface.tile,
                          debugLabel: 'moving-tile',
                          intensity: glowIntensity,
                          borderRadius: BorderRadius.circular(radius),
                        ),
                      ),
                      Opacity(
                        opacity: 0,
                        child: SplashLuminousShape(
                          width: width,
                          height: height,
                          surface: SplashLuminousSurface.orb,
                          debugLabel: 'transforming-orb',
                          intensity: glowIntensity,
                          shape: BoxShape.circle,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPostBrushTransition({
    required double squareSize,
    required double orbSize,
  }) {
    final frame = SplashTransitionFrames.at(timelineValue);
    final diagonal = math.sqrt(
      (viewport.width * viewport.width) + (viewport.height * viewport.height),
    );
    final floodWidth = _lerp(
      diagonal * 0.88,
      diagonal * 1.72,
      frame.floodCoverage,
    );
    final floodHeight = _lerp(
      diagonal * 0.46,
      diagonal * 1.22,
      frame.floodCoverage,
    );
    final floodOffset = Offset(
      viewport.width * _lerp(-0.22, 0.18, frame.floodTravel),
      viewport.height * _lerp(0.20, -0.16, frame.floodTravel),
    );
    final isContracting =
        frame.phase == SplashTransitionPhase.tileContraction ||
        frame.phase == SplashTransitionPhase.complete;
    final tileExtent = isContracting
        ? _lerp(squareSize * 3.15, orbSize, frame.cornerProgress)
        : squareSize * frame.tileScale;
    final tileRadius = _lerp(
      squareSize * 0.24,
      tileExtent / 2,
      frame.cornerProgress,
    );
    final glowIntensity =
        SplashTimeline.glowIntensityAt(timelineValue) * frame.glowMultiplier;

    return Positioned.fill(
      child: IgnorePointer(
        child: Opacity(
          opacity: SplashTimeline.tileOpacityAt(timelineValue),
          child: Stack(
            key: const ValueKey('splash-post-brush-transition'),
            fit: StackFit.expand,
            clipBehavior: Clip.none,
            children: [
              OverflowBox(
                alignment: Alignment.center,
                minWidth: 0,
                minHeight: 0,
                maxWidth: double.infinity,
                maxHeight: double.infinity,
                child: Transform.translate(
                  offset: floodOffset,
                  child: Transform.rotate(
                    angle: frame.tileRotationTurns * math.pi * 2,
                    child: Opacity(
                      key: const ValueKey('splash-transition-flood-opacity'),
                      opacity: frame.floodOpacity,
                      child: SizedBox(
                        key: const ValueKey(
                          'splash-transition-flood-surface-size',
                        ),
                        width: floodWidth,
                        height: floodHeight,
                        child: SplashLuminousShape(
                          width: floodWidth,
                          height: floodHeight,
                          surface: SplashLuminousSurface.tile,
                          debugLabel: 'transition-flood',
                          intensity: glowIntensity,
                          borderRadius: BorderRadius.circular(
                            floodHeight * 0.16,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              Align(
                alignment: frame.tileAlignment,
                child: Transform.rotate(
                  angle: frame.tileRotationTurns * math.pi * 2,
                  child: Opacity(
                    key: const ValueKey('splash-transition-tile-opacity'),
                    opacity: frame.tileOpacity,
                    child: SizedBox.square(
                      key: const ValueKey('splash-transition-large-tile'),
                      dimension: tileExtent,
                      child: Stack(
                        alignment: Alignment.center,
                        clipBehavior: Clip.none,
                        children: [
                          Opacity(
                            opacity: 1 - frame.orbSurfaceProgress,
                            child: SplashLuminousShape(
                              width: tileExtent,
                              height: tileExtent,
                              surface: SplashLuminousSurface.tile,
                              debugLabel: 'transitioning-tile',
                              intensity: glowIntensity,
                              borderRadius: BorderRadius.circular(tileRadius),
                            ),
                          ),
                          Opacity(
                            opacity: frame.orbSurfaceProgress,
                            child: SplashLuminousShape(
                              width: tileExtent,
                              height: tileExtent,
                              surface: SplashLuminousSurface.orb,
                              debugLabel: 'transforming-orb',
                              intensity: glowIntensity,
                              shape: BoxShape.circle,
                            ),
                          ),
                        ],
                      ),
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

  static double _lerp(double start, double end, double progress) {
    return start + ((end - start) * progress.clamp(0.0, 1.0));
  }
}
