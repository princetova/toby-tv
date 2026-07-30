import 'package:flutter/material.dart';

import 'splash_timeline.dart';

enum SplashTransitionPhase {
  inactive,
  brushExpansion,
  diagonalFlood,
  largeTileReform,
  tileContraction,
  complete,
}

@immutable
class SplashTransitionFrame {
  const SplashTransitionFrame({
    required this.phase,
    required this.phaseProgress,
    required this.brushOpacity,
    required this.tileAlignment,
    required this.tileScale,
    required this.tileRotationTurns,
    required this.tileOpacity,
    required this.floodCoverage,
    required this.floodOpacity,
    required this.floodTravel,
    required this.cornerProgress,
    required this.orbSurfaceProgress,
    required this.glowMultiplier,
  });

  final SplashTransitionPhase phase;
  final double phaseProgress;
  final double brushOpacity;
  final Alignment tileAlignment;
  final double tileScale;
  final double tileRotationTurns;
  final double tileOpacity;
  final double floodCoverage;
  final double floodOpacity;
  final double floodTravel;
  final double cornerProgress;
  final double orbSurfaceProgress;
  final double glowMultiplier;
}

abstract final class SplashTransitionFrames {
  static const _expansionAlignment = Alignment(0.18, -0.12);
  static const _reformedAlignment = Alignment(0, -0.12);
  static const _orbAlignment = Alignment(-0.28, 0);
  static const _expandedScale = 4.6;
  static const _reformedScale = 3.15;
  static const _orbScale = 0.21;

  static SplashTransitionFrame at(double timelineValue) {
    final lastStage = SplashTimeline.stageConfigurations.last;
    final milliseconds = SplashTimeline.millisecondsAt(timelineValue);

    if (milliseconds < SplashTimeline.brushEnd) {
      return SplashTransitionFrame(
        phase: SplashTransitionPhase.inactive,
        phaseProgress: 0,
        brushOpacity: 1,
        tileAlignment: lastStage.tileAlignment,
        tileScale: lastStage.tileScale,
        tileRotationTurns: lastStage.tileRotationTurns,
        tileOpacity: 1,
        floodCoverage: 0,
        floodOpacity: 0,
        floodTravel: 0,
        cornerProgress: 0,
        orbSurfaceProgress: 0,
        glowMultiplier: 1,
      );
    }

    if (milliseconds < SplashTimeline.brushExpansionEnd) {
      return _expansionFrame(timelineValue, lastStage);
    }

    if (milliseconds < SplashTimeline.diagonalFloodEnd) {
      return _floodFrame(timelineValue);
    }

    if (milliseconds < SplashTimeline.largeTileReformEnd) {
      return _reformFrame(timelineValue);
    }

    if (milliseconds < SplashTimeline.tileToOrbEnd) {
      return _contractionFrame(timelineValue);
    }

    return const SplashTransitionFrame(
      phase: SplashTransitionPhase.complete,
      phaseProgress: 1,
      brushOpacity: 0,
      tileAlignment: _orbAlignment,
      tileScale: _orbScale,
      tileRotationTurns: 0,
      tileOpacity: 1,
      floodCoverage: 0,
      floodOpacity: 0,
      floodTravel: 1,
      cornerProgress: 1,
      orbSurfaceProgress: 1,
      glowMultiplier: 1,
    );
  }

  static SplashTransitionFrame _expansionFrame(
    double timelineValue,
    SplashStageConfiguration lastStage,
  ) {
    final progress = SplashTimeline.brushExpansion.transform(timelineValue);
    final floodEntry = Curves.easeOutCubic.transform(
      ((progress - 0.72) / 0.28).clamp(0.0, 1.0),
    );

    return SplashTransitionFrame(
      phase: SplashTransitionPhase.brushExpansion,
      phaseProgress: progress,
      brushOpacity: SplashTimeline.brushSixTransitionOpacityAt(timelineValue),
      tileAlignment: Alignment.lerp(
        lastStage.tileAlignment,
        _expansionAlignment,
        progress,
      )!,
      tileScale: _lerp(lastStage.tileScale, _expandedScale, progress),
      tileRotationTurns: _lerp(lastStage.tileRotationTurns, 0.17, progress),
      tileOpacity: 1,
      floodCoverage: 0.58 * floodEntry,
      floodOpacity: 0.35 * floodEntry,
      floodTravel: 0,
      cornerProgress: 0,
      orbSurfaceProgress: 0,
      glowMultiplier: _lerp(1, 1.10, progress),
    );
  }

  static SplashTransitionFrame _floodFrame(double timelineValue) {
    final progress = SplashTimeline.diagonalFlood.transform(timelineValue);
    final surfaceExit = Curves.easeOutCubic.transform(
      (progress / 0.22).clamp(0.0, 1.0),
    );
    final floodEntry = Curves.easeOutCubic.transform(
      (progress / 0.18).clamp(0.0, 1.0),
    );
    final coverageEntry = Curves.easeOutCubic.transform(
      (progress / 0.42).clamp(0.0, 1.0),
    );

    return SplashTransitionFrame(
      phase: SplashTransitionPhase.diagonalFlood,
      phaseProgress: progress,
      brushOpacity: 0,
      tileAlignment: _expansionAlignment,
      tileScale: _expandedScale,
      tileRotationTurns: _lerp(0.17, 0.20, progress),
      tileOpacity: 1 - surfaceExit,
      floodCoverage: _lerp(0.58, 1, coverageEntry),
      floodOpacity: _lerp(0.35, 1, floodEntry),
      floodTravel: progress,
      cornerProgress: 0,
      orbSurfaceProgress: 0,
      glowMultiplier: _lerp(1.10, 1.13, floodEntry),
    );
  }

  static SplashTransitionFrame _reformFrame(double timelineValue) {
    final progress = SplashTimeline.largeTileReform.transform(timelineValue);

    return SplashTransitionFrame(
      phase: SplashTransitionPhase.largeTileReform,
      phaseProgress: progress,
      brushOpacity: 0,
      tileAlignment: Alignment.lerp(
        _expansionAlignment,
        _reformedAlignment,
        progress,
      )!,
      tileScale: _lerp(_expandedScale, _reformedScale, progress),
      tileRotationTurns: _lerp(0.20, 0.13, progress),
      tileOpacity: progress,
      floodCoverage: _lerp(1, 0.58, progress),
      floodOpacity: 1 - progress,
      floodTravel: 1,
      cornerProgress: 0,
      orbSurfaceProgress: 0,
      glowMultiplier: _lerp(1.13, 1.06, progress),
    );
  }

  static SplashTransitionFrame _contractionFrame(double timelineValue) {
    final progress = SplashTimeline.tileContraction.transform(timelineValue);

    return SplashTransitionFrame(
      phase: SplashTransitionPhase.tileContraction,
      phaseProgress: progress,
      brushOpacity: 0,
      tileAlignment: Alignment.lerp(
        _reformedAlignment,
        _orbAlignment,
        progress,
      )!,
      tileScale: _lerp(_reformedScale, _orbScale, progress),
      tileRotationTurns: _lerp(0.13, 0, progress),
      tileOpacity: 1,
      floodCoverage: 0,
      floodOpacity: 0,
      floodTravel: 1,
      cornerProgress: progress,
      orbSurfaceProgress: progress,
      glowMultiplier: _lerp(1.06, 1, progress),
    );
  }

  static double _lerp(double start, double end, double progress) {
    return start + ((end - start) * progress.clamp(0.0, 1.0));
  }
}
