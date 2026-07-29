import 'package:flutter/material.dart';

@immutable
class SplashStageConfiguration {
  const SplashStageConfiguration({
    required this.brushAlignment,
    required this.brushScale,
    required this.tileAlignment,
    required this.tileScale,
    required this.tileRotationTurns,
  });

  final Alignment brushAlignment;
  final double brushScale;
  final Alignment tileAlignment;
  final double tileScale;
  final double tileRotationTurns;
}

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

abstract final class SplashTimeline {
  static const barRevealMilliseconds = 180;
  static const brushStart = 650;
  static const barTransitionStart = 950;
  static const barTransitionMilliseconds = 500;
  static const barTransitionEnd =
      barTransitionStart + barTransitionMilliseconds;
  static const brushStageMilliseconds = 670;
  static const brushCount = 6;
  static const brushSequenceMilliseconds = brushStageMilliseconds * brushCount;
  static const brushEnd = brushStart + brushSequenceMilliseconds;
  static const brushExpansionMilliseconds = 380;
  static const diagonalFloodMilliseconds = 720;
  static const largeTileReformMilliseconds = 360;
  static const tileContractionMilliseconds = 520;
  static const postBrushTransitionMilliseconds =
      brushExpansionMilliseconds +
      diagonalFloodMilliseconds +
      largeTileReformMilliseconds +
      tileContractionMilliseconds;
  static const wordmarkRevealMilliseconds = 800;
  static const wordmarkHoldMilliseconds = 1050;
  static const wordmarkRetractMilliseconds = 750;
  static const orbHoldMilliseconds = 200;
  static const diamondRevealMilliseconds = 2300;

  static const brushExpansionEnd = brushEnd + brushExpansionMilliseconds;
  static const diagonalFloodEnd = brushExpansionEnd + diagonalFloodMilliseconds;
  static const largeTileReformEnd =
      diagonalFloodEnd + largeTileReformMilliseconds;
  static const tileToOrbEnd = largeTileReformEnd + tileContractionMilliseconds;
  static const wordmarkRevealEnd = tileToOrbEnd + wordmarkRevealMilliseconds;
  static const wordmarkHoldEnd = wordmarkRevealEnd + wordmarkHoldMilliseconds;
  static const wordmarkRetractEnd =
      wordmarkHoldEnd + wordmarkRetractMilliseconds;
  static const orbHoldEnd = wordmarkRetractEnd + orbHoldMilliseconds;
  static const totalMilliseconds = orbHoldEnd + diamondRevealMilliseconds;

  static const totalDuration = Duration(milliseconds: totalMilliseconds);
  static const reducedMotionDuration = Duration(milliseconds: 650);

  static final barTransition = _interval(
    barTransitionStart,
    barTransitionEnd,
    Curves.easeInOutCubic,
  );
  static final brushExpansion = _interval(
    brushEnd,
    brushExpansionEnd,
    Curves.easeInOutCubic,
  );
  static final diagonalFlood = _interval(
    brushExpansionEnd,
    diagonalFloodEnd,
    Curves.easeInOutCubic,
  );
  static final largeTileReform = _interval(
    diagonalFloodEnd,
    largeTileReformEnd,
    Curves.easeInOutCubic,
  );
  static final tileContraction = _interval(
    largeTileReformEnd,
    tileToOrbEnd,
    Curves.easeInOutCubic,
  );
  static final wordmarkReveal = _interval(
    tileToOrbEnd,
    wordmarkRevealEnd,
    Curves.easeInOutCubic,
  );
  static final wordmarkRetract = _interval(
    wordmarkHoldEnd,
    wordmarkRetractEnd,
    Curves.easeInOutCubic,
  );
  static final diamondReveal = _interval(
    orbHoldEnd,
    totalMilliseconds,
    Curves.easeInOutCubic,
  );

  static const stageConfigurations = <SplashStageConfiguration>[
    SplashStageConfiguration(
      brushAlignment: Alignment.center,
      brushScale: 1.06,
      tileAlignment: Alignment(0.02, 0.16),
      tileScale: 0.92,
      tileRotationTurns: 0.03,
    ),
    SplashStageConfiguration(
      brushAlignment: Alignment(0.02, -0.03),
      brushScale: 1,
      tileAlignment: Alignment(0.48, -0.38),
      tileScale: 0.78,
      tileRotationTurns: 0.13,
    ),
    SplashStageConfiguration(
      brushAlignment: Alignment(0, 0.16),
      brushScale: 1.04,
      tileAlignment: Alignment(0.06, -0.48),
      tileScale: 0.82,
      tileRotationTurns: -0.08,
    ),
    SplashStageConfiguration(
      brushAlignment: Alignment(-0.03, 0.15),
      brushScale: 1.03,
      tileAlignment: Alignment(-0.48, -0.40),
      tileScale: 0.80,
      tileRotationTurns: 0.17,
    ),
    SplashStageConfiguration(
      brushAlignment: Alignment(0, 0.02),
      brushScale: 1.08,
      tileAlignment: Alignment(0, 0.02),
      tileScale: 0.94,
      tileRotationTurns: -0.06,
    ),
    SplashStageConfiguration(
      brushAlignment: Alignment(0.02, 0.07),
      brushScale: 1.04,
      tileAlignment: Alignment(0.12, 0.50),
      tileScale: 0.80,
      tileRotationTurns: 0.10,
    ),
  ];

  static double millisecondsAt(double timelineValue) {
    return timelineValue.clamp(0.0, 1.0) * totalMilliseconds;
  }

  static double timelineValueAtMilliseconds(int milliseconds) {
    return (milliseconds / totalMilliseconds).clamp(0.0, 1.0);
  }

  static int brushStageStartMilliseconds(int index) {
    assert(index >= 0 && index < brushCount);
    return brushStart + (index * brushStageMilliseconds);
  }

  static int brushStageMidpointMilliseconds(int index) {
    return brushStageStartMilliseconds(index) + (brushStageMilliseconds ~/ 2);
  }

  static int brushIndexAt(double timelineValue) {
    final milliseconds = millisecondsAt(timelineValue);
    if (milliseconds < brushStart || milliseconds >= brushEnd) {
      return -1;
    }

    return ((milliseconds - brushStart) ~/ brushStageMilliseconds).clamp(
      0,
      brushCount - 1,
    );
  }

  static double brushStageProgressAt(double timelineValue) {
    final index = brushIndexAt(timelineValue);
    if (index < 0) {
      return 0;
    }

    final stageStart = brushStageStartMilliseconds(index);
    return ((millisecondsAt(timelineValue) - stageStart) /
            brushStageMilliseconds)
        .clamp(0.0, 1.0);
  }

  static double brushOpacityAt(double timelineValue, int index) {
    final milliseconds = millisecondsAt(timelineValue);
    final stageStart = brushStageStartMilliseconds(index);
    const crossfadeHalfMilliseconds = 160.0;
    final fadeInStart = index == 0
        ? stageStart.toDouble()
        : stageStart - crossfadeHalfMilliseconds;
    final fadeInEnd = stageStart + crossfadeHalfMilliseconds;
    final isFinalBrush = index == brushCount - 1;
    final fadeOutStart =
        stageStart + brushStageMilliseconds - crossfadeHalfMilliseconds;
    final fadeOutEnd =
        stageStart + brushStageMilliseconds + crossfadeHalfMilliseconds;

    if (milliseconds < fadeInStart) {
      return 0;
    }
    if (milliseconds < fadeInEnd) {
      return Curves.easeInOutCubic.transform(
        ((milliseconds - fadeInStart) / (fadeInEnd - fadeInStart)).clamp(
          0.0,
          1.0,
        ),
      );
    }
    if (isFinalBrush) {
      if (milliseconds < brushEnd) {
        return 1;
      }
      return transitionFrameAt(timelineValue).brushOpacity;
    }
    if (milliseconds >= fadeOutEnd) {
      return 0;
    }
    if (milliseconds > fadeOutStart) {
      return 1 -
          Curves.easeInOutCubic.transform(
            ((milliseconds - fadeOutStart) / (fadeOutEnd - fadeOutStart)).clamp(
              0.0,
              1.0,
            ),
          );
    }
    return 1;
  }

  static SplashTransitionFrame transitionFrameAt(double timelineValue) {
    const expansionAlignment = Alignment(0.18, -0.12);
    const reformedAlignment = Alignment(0, -0.12);
    const orbAlignment = Alignment(-0.28, 0);
    const expandedScale = 4.6;
    const reformedScale = 3.15;
    const orbScale = 0.21;
    final lastStage = stageConfigurations.last;
    final milliseconds = millisecondsAt(timelineValue);

    if (milliseconds < brushEnd) {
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

    if (milliseconds < brushExpansionEnd) {
      final progress = brushExpansion.transform(timelineValue);
      final brushOpacity = progress <= 0.5
          ? _lerp(1, 0.72, progress / 0.5)
          : _lerp(0.72, 0, (progress - 0.5) / 0.5);
      final floodEntry = Curves.easeOutCubic.transform(
        ((progress - 0.72) / 0.28).clamp(0.0, 1.0),
      );

      return SplashTransitionFrame(
        phase: SplashTransitionPhase.brushExpansion,
        phaseProgress: progress,
        brushOpacity: brushOpacity,
        tileAlignment: Alignment.lerp(
          lastStage.tileAlignment,
          expansionAlignment,
          progress,
        )!,
        tileScale: _lerp(lastStage.tileScale, expandedScale, progress),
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

    if (milliseconds < diagonalFloodEnd) {
      final progress = diagonalFlood.transform(timelineValue);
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
        tileAlignment: expansionAlignment,
        tileScale: expandedScale,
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

    if (milliseconds < largeTileReformEnd) {
      final progress = largeTileReform.transform(timelineValue);

      return SplashTransitionFrame(
        phase: SplashTransitionPhase.largeTileReform,
        phaseProgress: progress,
        brushOpacity: 0,
        tileAlignment: Alignment.lerp(
          expansionAlignment,
          reformedAlignment,
          progress,
        )!,
        tileScale: _lerp(expandedScale, reformedScale, progress),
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

    if (milliseconds < tileToOrbEnd) {
      final progress = tileContraction.transform(timelineValue);

      return SplashTransitionFrame(
        phase: SplashTransitionPhase.tileContraction,
        phaseProgress: progress,
        brushOpacity: 0,
        tileAlignment: Alignment.lerp(
          reformedAlignment,
          orbAlignment,
          progress,
        )!,
        tileScale: _lerp(reformedScale, orbScale, progress),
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

    return const SplashTransitionFrame(
      phase: SplashTransitionPhase.complete,
      phaseProgress: 1,
      brushOpacity: 0,
      tileAlignment: orbAlignment,
      tileScale: orbScale,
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

  static double brushScaleAt(double timelineValue, int index) {
    const crossfadeHalfMilliseconds = 160.0;
    final milliseconds = millisecondsAt(timelineValue);
    final stageStart = brushStageStartMilliseconds(index);
    final fadeInStart = index == 0
        ? stageStart.toDouble()
        : stageStart - crossfadeHalfMilliseconds;
    final fadeInEnd = stageStart + crossfadeHalfMilliseconds;
    final entryProgress = Curves.easeOutCubic.transform(
      ((milliseconds - fadeInStart) / (fadeInEnd - fadeInStart)).clamp(
        0.0,
        1.0,
      ),
    );
    final stageScale = stageConfigurations[index].brushScale;

    return stageScale * (0.94 + (0.06 * entryProgress));
  }

  static Alignment tileAlignmentAt(double timelineValue) {
    final index = brushIndexAt(timelineValue);
    if (index < 0) {
      return stageConfigurations.first.tileAlignment;
    }

    final current = stageConfigurations[index];
    final next = stageConfigurations[(index + 1).clamp(0, brushCount - 1)];
    return Alignment.lerp(
      current.tileAlignment,
      next.tileAlignment,
      _stageTransitionProgressAt(timelineValue),
    )!;
  }

  static double tileRotationAt(double timelineValue) {
    final index = brushIndexAt(timelineValue);
    if (index < 0) {
      return stageConfigurations.first.tileRotationTurns;
    }

    final current = stageConfigurations[index];
    final next = stageConfigurations[(index + 1).clamp(0, brushCount - 1)];
    final progress = _stageTransitionProgressAt(timelineValue);
    return current.tileRotationTurns +
        ((next.tileRotationTurns - current.tileRotationTurns) * progress);
  }

  static double tileScaleAt(double timelineValue) {
    final index = brushIndexAt(timelineValue);
    if (index < 0) {
      return stageConfigurations.first.tileScale;
    }

    final current = stageConfigurations[index];
    final next = stageConfigurations[(index + 1).clamp(0, brushCount - 1)];
    final progress = _stageTransitionProgressAt(timelineValue);
    return current.tileScale +
        ((next.tileScale - current.tileScale) * progress);
  }

  static double initialBarOpacityAt(double timelineValue) {
    return _phaseProgress(
      timelineValue,
      0,
      barRevealMilliseconds,
      Curves.easeOutCubic,
    );
  }

  static double tileOpacityAt(double timelineValue) {
    final milliseconds = millisecondsAt(timelineValue);
    if (milliseconds < barRevealMilliseconds) {
      return initialBarOpacityAt(timelineValue);
    }
    if (milliseconds < tileToOrbEnd - 180) {
      return 1;
    }

    return (1 - ((milliseconds - (tileToOrbEnd - 180)) / 180)).clamp(0.0, 1.0);
  }

  static double glowIntensityAt(double timelineValue) {
    final progress = timelineValue.clamp(0.0, 1.0);
    if (progress <= 0.52) {
      final rise = Curves.easeInOutSine.transform(progress / 0.52);
      return 0.88 + (0.12 * rise);
    }

    final settle = Curves.easeInOutSine.transform((progress - 0.52) / 0.48);
    return 1 - (0.08 * settle);
  }

  static double orbOpacityAt(double timelineValue) {
    return _phaseProgress(
      timelineValue,
      tileToOrbEnd - 200,
      tileToOrbEnd,
      Curves.easeOutCubic,
    );
  }

  static double wordmarkOpacityAt(double timelineValue) {
    final milliseconds = millisecondsAt(timelineValue);
    if (milliseconds < tileToOrbEnd) {
      return 0;
    }
    if (milliseconds < wordmarkRevealEnd) {
      final revealFactor = wordmarkRevealFactorAt(timelineValue);
      return 0.35 + (0.65 * revealFactor);
    }
    if (milliseconds <= wordmarkHoldEnd) {
      return 1;
    }
    if (milliseconds < wordmarkRetractEnd) {
      final revealFactor = wordmarkRevealFactorAt(timelineValue);
      return revealFactor >= 0.20 ? 1 : revealFactor / 0.20;
    }
    return 0;
  }

  static double wordmarkRevealFactorAt(double timelineValue) {
    final milliseconds = millisecondsAt(timelineValue);
    if (milliseconds < tileToOrbEnd) {
      return 0;
    }
    if (milliseconds < wordmarkRevealEnd) {
      return wordmarkReveal.transform(timelineValue);
    }
    if (milliseconds <= wordmarkHoldEnd) {
      return 1;
    }
    if (milliseconds < wordmarkRetractEnd) {
      return 1 - wordmarkRetract.transform(timelineValue);
    }
    return 0;
  }

  static double _stageTransitionProgressAt(double timelineValue) {
    final stageProgress = brushStageProgressAt(timelineValue);
    return Curves.easeInOutCubic.transform(
      ((stageProgress - 0.55) / 0.45).clamp(0.0, 1.0),
    );
  }

  static Interval _interval(int start, int end, Curve curve) {
    return Interval(
      start / totalMilliseconds,
      end / totalMilliseconds,
      curve: curve,
    );
  }

  static double _phaseProgress(
    double timelineValue,
    int start,
    int end,
    Curve curve,
  ) {
    final milliseconds = millisecondsAt(timelineValue);
    final linearProgress = ((milliseconds - start) / (end - start)).clamp(
      0.0,
      1.0,
    );
    return curve.transform(linearProgress);
  }

  static double _lerp(double start, double end, double progress) {
    return start + ((end - start) * progress.clamp(0.0, 1.0));
  }
}
