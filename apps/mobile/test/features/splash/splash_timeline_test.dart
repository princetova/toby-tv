import 'package:flutter_test/flutter_test.dart';
import 'package:toby_tv/features/splash/presentation/widgets/toby_tv_strip_ident.dart';
import 'package:toby_tv/features/splash/splash_timeline.dart';

void main() {
  test('metallic T cinematic ident stays concise', () {
    expect(
      SplashTimeline.studioIdentDuration,
      const Duration(milliseconds: 4000),
    );
    expect(
      SplashTimeline.reducedMotionIdentDuration,
      const Duration(milliseconds: 700),
    );
  });

  test('T overlaps filament birth, bundle, expansion, video, and handoff', () {
    final birthMidpoint =
        (SplashTimeline.logoHoldEnd + SplashTimeline.filamentBirthEnd) / 2;
    final dissolveMidpoint =
        (SplashTimeline.filamentBirthEnd + SplashTimeline.dissolveEnd) / 2;
    final expansionMidpoint =
        (SplashTimeline.centralBundleEnd + SplashTimeline.expansionEnd) / 2;

    expect(SplashTimeline.logoEntranceAt(0), 0);
    expect(SplashTimeline.logoEntranceAt(SplashTimeline.logoEntranceEnd), 1);
    expect(SplashTimeline.filamentBirthAt(SplashTimeline.logoHoldEnd), 0);
    expect(
      SplashTimeline.filamentBirthAt(birthMidpoint),
      inExclusiveRange(0, 1),
    );
    expect(
      SplashTimeline.dissolutionAt(SplashTimeline.filamentBirthEnd),
      inExclusiveRange(0, 1),
    );
    expect(
      SplashTimeline.dissolutionAt(dissolveMidpoint),
      inExclusiveRange(0, 1),
    );
    expect(SplashTimeline.centralBundleAt(SplashTimeline.dissolveEnd), 0);
    expect(SplashTimeline.expansionAt(SplashTimeline.centralBundleEnd), 0);
    expect(
      SplashTimeline.expansionAt(expansionMidpoint),
      inExclusiveRange(0, 1),
    );
    expect(
      SplashTimeline.videoOpacityAt(SplashTimeline.dissolveEnd),
      inExclusiveRange(0, 1),
    );
    expect(
      SplashTimeline.videoPrerollStart,
      lessThan(SplashTimeline.dissolveEnd - 0.0125),
    );
    expect(
      SplashTimeline.videoOpacityAt(SplashTimeline.videoFadeInEnd),
      closeTo(1, 0.001),
    );
    expect(SplashTimeline.handoffAt(SplashTimeline.handoffStart), 0);
    expect(SplashTimeline.handoffAt(1), 1);
  });

  test(
    'filament model stays dense enough to avoid a panel-like transition',
    () {
      expect(TobyTvStripIdent.filamentCount, inInclusiveRange(80, 120));
    },
  );
}
