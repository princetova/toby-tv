import 'package:flutter/material.dart';

/// The short, silent metallic-T-to-cinematic-light startup sequence.
abstract final class SplashTimeline {
  static const studioIdentMilliseconds = 4000;
  static const studioIdentDuration = Duration(
    milliseconds: studioIdentMilliseconds,
  );
  static const reducedMotionIdentDuration = Duration(milliseconds: 700);

  // The compact T remains established while its geometry begins emitting
  // filaments. The video becomes visible only after that light has formed.
  static const blackIgnitionEnd = 0.05;
  static const logoEntranceEnd = 0.1625;
  static const logoHoldEnd = 0.3125;
  static const filamentBirthEnd = 0.4625;
  static const dissolveEnd = 0.55;
  static const centralBundleEnd = 0.6125;
  static const expansionEnd = 0.8125;
  static const videoFadeInEnd = 0.625;
  static const videoFadeOutStart = 0.8375;
  static const handoffStart = 0.925;
  // The video is silent and invisible while its first frame is decoded.
  static const videoPrerollStart = 0.4875;

  static double phase(double value, double start, double end, Curve curve) {
    return curve.transform(((value - start) / (end - start)).clamp(0.0, 1.0));
  }

  static double logoEntranceAt(double value) =>
      phase(value, blackIgnitionEnd, logoEntranceEnd, Curves.easeOutCubic);

  static double filamentBirthAt(double value) =>
      phase(value, logoHoldEnd, filamentBirthEnd, Curves.easeOutCubic);

  static double dissolutionAt(double value) => phase(
    value,
    filamentBirthEnd - 0.025,
    dissolveEnd,
    Curves.easeInOutCubic,
  );

  static double centralBundleAt(double value) => phase(
    value,
    dissolveEnd,
    centralBundleEnd,
    Curves.fastLinearToSlowEaseIn,
  );

  static double expansionAt(double value) => phase(
    value,
    centralBundleEnd,
    expansionEnd,
    Curves.fastLinearToSlowEaseIn,
  );

  static double videoOpacityAt(double value) {
    final fadeIn = phase(
      value,
      dissolveEnd - 0.0125,
      videoFadeInEnd,
      Curves.easeInOut,
    );
    final fadeOut = phase(
      value,
      videoFadeOutStart,
      handoffStart,
      Curves.easeInCubic,
    );
    return fadeIn * (1 - fadeOut);
  }

  static double handoffAt(double value) =>
      phase(value, handoffStart, 1, Curves.easeInCubic);
}
