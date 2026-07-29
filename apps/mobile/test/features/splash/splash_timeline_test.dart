import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toby_tv/features/splash/splash_timeline.dart';
import 'package:toby_tv/features/splash/splash_transition_frame.dart';

void main() {
  test('timeline centralizes the revised splash motion', () {
    expect(SplashTimeline.totalDuration, const Duration(milliseconds: 11750));
    expect(
      SplashTimeline.brushSequenceMilliseconds,
      inInclusiveRange(3800, 4200),
    );
    expect(
      SplashTimeline.postBrushTransitionMilliseconds,
      inInclusiveRange(1800, 2100),
    );
    expect(
      SplashTimeline.brushExpansionMilliseconds,
      inInclusiveRange(320, 400),
    );
    expect(
      SplashTimeline.diagonalFloodMilliseconds,
      inInclusiveRange(650, 750),
    );
    expect(
      SplashTimeline.largeTileReformMilliseconds,
      inInclusiveRange(300, 400),
    );
    expect(
      SplashTimeline.tileContractionMilliseconds,
      inInclusiveRange(450, 550),
    );
    expect(SplashTimeline.wordmarkRevealMilliseconds, 800);
    expect(SplashTimeline.wordmarkHoldMilliseconds, 1050);
    expect(SplashTimeline.wordmarkRetractMilliseconds, 750);
    expect(
      SplashTimeline.brushStart,
      lessThan(SplashTimeline.barTransitionStart),
    );
    expect(SplashTimeline.stageConfigurations, hasLength(6));
    expect(
      SplashTimeline.stageConfigurations.first.brushAlignment,
      Alignment.center,
    );
    expect(
      SplashTimeline.stageConfigurations[1].tileAlignment.x,
      greaterThan(0),
    );
    expect(SplashTimeline.stageConfigurations[3].tileAlignment.x, lessThan(0));
    expect(
      SplashTimeline.stageConfigurations.last.tileAlignment.y,
      greaterThan(0),
    );
    expect(SplashTimeline.glowIntensityAt(0), closeTo(0.88, 0.001));
    expect(SplashTimeline.glowIntensityAt(0.52), closeTo(1, 0.001));
    expect(SplashTimeline.glowIntensityAt(1), closeTo(0.92, 0.001));
  });

  test('adjacent brushes overlap in a smooth crossfade', () {
    final firstBoundary =
        SplashTimeline.brushStart + SplashTimeline.brushStageMilliseconds;
    final timelineValue = firstBoundary / SplashTimeline.totalMilliseconds;

    final outgoingOpacity = SplashTimeline.brushOpacityAt(timelineValue, 0);
    final incomingOpacity = SplashTimeline.brushOpacityAt(timelineValue, 1);

    expect(outgoingOpacity, inInclusiveRange(0.45, 0.55));
    expect(incomingOpacity, inInclusiveRange(0.45, 0.55));
    expect(outgoingOpacity + incomingOpacity, closeTo(1, 0.03));
  });

  test('post-brush phases coordinate brush, flood, tile, and orb motion', () {
    final transitionStart = SplashTransitionFrames.at(
      SplashTimeline.timelineValueAtMilliseconds(SplashTimeline.brushEnd),
    );
    final earlyExpansion = SplashTransitionFrames.at(
      SplashTimeline.timelineValueAtMilliseconds(
        SplashTimeline.brushEnd +
            (SplashTimeline.brushExpansionMilliseconds ~/ 2),
      ),
    );
    final peakFlood = SplashTransitionFrames.at(
      SplashTimeline.timelineValueAtMilliseconds(
        SplashTimeline.brushExpansionEnd +
            ((SplashTimeline.diagonalFloodMilliseconds * 3) ~/ 4),
      ),
    );
    final reform = SplashTransitionFrames.at(
      SplashTimeline.timelineValueAtMilliseconds(
        SplashTimeline.diagonalFloodEnd +
            (SplashTimeline.largeTileReformMilliseconds ~/ 2),
      ),
    );
    final contractionEarly = SplashTransitionFrames.at(
      SplashTimeline.timelineValueAtMilliseconds(
        SplashTimeline.largeTileReformEnd +
            (SplashTimeline.tileContractionMilliseconds ~/ 4),
      ),
    );
    final contractionLate = SplashTransitionFrames.at(
      SplashTimeline.timelineValueAtMilliseconds(
        SplashTimeline.largeTileReformEnd +
            ((SplashTimeline.tileContractionMilliseconds * 3) ~/ 4),
      ),
    );
    final complete = SplashTransitionFrames.at(
      SplashTimeline.timelineValueAtMilliseconds(SplashTimeline.tileToOrbEnd),
    );

    expect(transitionStart.phase, SplashTransitionPhase.brushExpansion);
    expect(transitionStart.brushOpacity, greaterThanOrEqualTo(0.95));
    expect(
      transitionStart.tileScale,
      closeTo(SplashTimeline.stageConfigurations.last.tileScale, 0.001),
    );
    expect(earlyExpansion.brushOpacity, lessThan(transitionStart.brushOpacity));
    expect(earlyExpansion.brushOpacity, greaterThan(0));
    expect(earlyExpansion.tileScale, greaterThan(transitionStart.tileScale));

    expect(peakFlood.phase, SplashTransitionPhase.diagonalFlood);
    expect(peakFlood.floodCoverage, greaterThanOrEqualTo(0.95));
    expect(peakFlood.floodOpacity, greaterThanOrEqualTo(0.95));
    expect(peakFlood.tileOpacity, closeTo(0, 0.001));

    expect(reform.phase, SplashTransitionPhase.largeTileReform);
    expect(reform.tileOpacity, greaterThan(0));
    expect(
      reform.tileScale,
      greaterThan(SplashTimeline.stageConfigurations.last.tileScale * 3),
    );
    expect(reform.tileRotationTurns.abs(), greaterThan(0.05));

    expect(contractionLate.tileScale, lessThan(contractionEarly.tileScale));
    expect(
      contractionLate.cornerProgress,
      greaterThan(contractionEarly.cornerProgress),
    );
    expect(
      (contractionLate.tileAlignment.x + 0.28).abs() +
          contractionLate.tileAlignment.y.abs(),
      lessThan(
        (contractionEarly.tileAlignment.x + 0.28).abs() +
            contractionEarly.tileAlignment.y.abs(),
      ),
    );

    expect(complete.phase, SplashTransitionPhase.complete);
    expect(complete.brushOpacity, 0);
    expect(complete.cornerProgress, 1);
    expect(complete.orbSurfaceProgress, 1);
    expect(complete.tileAlignment, const Alignment(-0.28, 0));
    expect(
      SplashTimeline.orbOpacityAt(
        SplashTimeline.timelineValueAtMilliseconds(SplashTimeline.tileToOrbEnd),
      ),
      1,
    );
    expect(
      SplashTimeline.wordmarkRevealFactorAt(
        SplashTimeline.timelineValueAtMilliseconds(SplashTimeline.tileToOrbEnd),
      ),
      0,
    );
  });
}
