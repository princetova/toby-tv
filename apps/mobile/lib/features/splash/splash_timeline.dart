import 'package:flutter/material.dart';

/// The single deterministic timeline for the Blue Aperture splash.
abstract final class SplashTimeline {
  static const studioIdentMilliseconds = 3200;
  static const studioIdentDuration = Duration(
    milliseconds: studioIdentMilliseconds,
  );
  static const reducedMotionIdentDuration = Duration(milliseconds: 750);
  static const normalFailsafeDuration = Duration(milliseconds: 3800);
  static const reducedMotionFailsafeDuration = Duration(milliseconds: 1200);

  static const blackEnd = 250 / studioIdentMilliseconds;
  static const bladesStart = blackEnd;
  static const bladesEnd = 900 / studioIdentMilliseconds;
  static const apertureStart = 850 / studioIdentMilliseconds;
  static const apertureWide = 1250 / studioIdentMilliseconds;
  static const apertureEnd = 2050 / studioIdentMilliseconds;
  static const wordmarkStart = 1350 / studioIdentMilliseconds;
  static const wordmarkGlyphStagger = 58 / studioIdentMilliseconds;
  static const wordmarkGlyphDuration = 575 / studioIdentMilliseconds;
  static const wordmarkGlyphCount = 6;
  static const wordmarkSettleEnd =
      wordmarkStart +
      (wordmarkGlyphStagger * (wordmarkGlyphCount - 1)) +
      wordmarkGlyphDuration;
  static const signatureStart = 2100 / studioIdentMilliseconds;
  static const signatureTravelEnd = 2350 / studioIdentMilliseconds;
  static const signatureEnd = 2600 / studioIdentMilliseconds;
  static const finalHoldStart = signatureEnd;
  static const finalHoldEnd = 3100 / studioIdentMilliseconds;
  static const handoffStart = finalHoldEnd;

  static double phase(double value, double start, double end, Curve curve) {
    return curve.transform(((value - start) / (end - start)).clamp(0.0, 1.0));
  }

  static double bladesAt(double value) =>
      phase(value, bladesStart, bladesEnd, Curves.easeInOutCubic);

  static double apertureIgnitionAt(double value) =>
      phase(value, apertureStart, apertureWide, Curves.easeOutCubic);

  static double apertureContractionAt(double value) =>
      phase(value, apertureWide, apertureEnd, Curves.easeInOutCubic);

  static double apertureWidthAt(double value) =>
      apertureIgnitionAt(value) * (1 - apertureContractionAt(value));

  static double apertureOpacityAt(double value) {
    final ignition = phase(
      value,
      apertureStart,
      apertureWide,
      Curves.easeOutCubic,
    );
    final release =
        1 - phase(value, wordmarkStart, apertureEnd, Curves.easeInCubic);
    return (ignition * release).clamp(0.0, 1.0);
  }

  static double wordmarkGlyphStartAt(int index) =>
      wordmarkStart + (wordmarkGlyphStagger * index);

  static double wordmarkGlyphProgressAt(double value, int index) => phase(
    value,
    wordmarkGlyphStartAt(index),
    wordmarkGlyphStartAt(index) + wordmarkGlyphDuration,
    Curves.easeOutCubic,
  );

  static double signatureTravelAt(double value) =>
      phase(value, signatureStart, signatureTravelEnd, Curves.easeOutCubic);

  static double signatureContractionAt(double value) =>
      phase(value, signatureTravelEnd, signatureEnd, Curves.easeInOutCubic);

  static double handoffAt(double value) =>
      phase(value, handoffStart, 1, Curves.easeInCubic);

  static Duration failsafeDurationFor({required bool reducedMotion}) =>
      reducedMotion ? reducedMotionFailsafeDuration : normalFailsafeDuration;
}
