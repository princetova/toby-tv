import 'package:flutter_test/flutter_test.dart';
import 'package:toby_tv/features/splash/splash_timeline.dart';

void main() {
  test('Blue Aperture durations stay inside the release target', () {
    expect(
      SplashTimeline.studioIdentDuration,
      const Duration(milliseconds: 3200),
    );
    expect(
      SplashTimeline.reducedMotionIdentDuration,
      const Duration(milliseconds: 750),
    );
    expect(
      SplashTimeline.normalFailsafeDuration,
      greaterThan(SplashTimeline.studioIdentDuration),
    );
    expect(
      SplashTimeline.normalFailsafeDuration,
      lessThanOrEqualTo(const Duration(seconds: 4)),
    );
  });

  test('root timeline reaches every Blue Aperture phase in order', () {
    expect(SplashTimeline.bladesAt(0), 0);
    expect(SplashTimeline.bladesAt(SplashTimeline.bladesStart), 0);
    expect(SplashTimeline.bladesAt(.18), inExclusiveRange(0, 1));
    expect(SplashTimeline.bladesAt(SplashTimeline.bladesEnd), 1);

    expect(SplashTimeline.apertureIgnitionAt(SplashTimeline.apertureStart), 0);
    expect(SplashTimeline.apertureWidthAt(.36), greaterThan(0));
    expect(SplashTimeline.apertureOpacityAt(.44), greaterThan(0));
    expect(SplashTimeline.apertureWidthAt(SplashTimeline.apertureEnd), 0);

    expect(
      SplashTimeline.wordmarkGlyphProgressAt(SplashTimeline.wordmarkStart, 0),
      0,
    );
    expect(
      SplashTimeline.wordmarkGlyphProgressAt(
        SplashTimeline.wordmarkSettleEnd,
        SplashTimeline.wordmarkGlyphCount - 1,
      ),
      1,
    );

    expect(SplashTimeline.signatureTravelAt(SplashTimeline.signatureStart), 0);
    expect(
      SplashTimeline.signatureTravelAt(SplashTimeline.signatureTravelEnd),
      1,
    );
    expect(
      SplashTimeline.signatureContractionAt(SplashTimeline.signatureEnd),
      1,
    );
    expect(
      SplashTimeline.finalHoldEnd - SplashTimeline.finalHoldStart,
      closeTo(500 / SplashTimeline.studioIdentMilliseconds, .0001),
    );
    expect(SplashTimeline.handoffAt(SplashTimeline.handoffStart), 0);
    expect(SplashTimeline.handoffAt(1), 1);
  });

  test('wordmark glyphs condense in an overlapping left-to-right wave', () {
    expect(SplashTimeline.wordmarkGlyphCount, 6);
    for (var index = 1; index < SplashTimeline.wordmarkGlyphCount; index++) {
      expect(
        SplashTimeline.wordmarkGlyphStartAt(index),
        greaterThan(SplashTimeline.wordmarkGlyphStartAt(index - 1)),
      );
      expect(
        SplashTimeline.wordmarkGlyphStartAt(index),
        lessThan(
          SplashTimeline.wordmarkGlyphStartAt(index - 1) +
              SplashTimeline.wordmarkGlyphDuration,
        ),
      );
    }
  });
}
