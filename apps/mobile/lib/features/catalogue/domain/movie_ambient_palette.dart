import 'package:flutter/material.dart';

import '../../../design_system/tokens/app_colors.dart';

@immutable
class MovieAmbientPalette {
  const MovieAmbientPalette({
    required this.accent,
    required this.softAccent,
    required this.surfaceTint,
    required this.onAccent,
  });

  final Color accent;
  final Color softAccent;
  final Color surfaceTint;
  final Color onAccent;

  static MovieAmbientPalette fallback(Brightness brightness) =>
      normalizeMovieAmbientPalette(AppColors.brandBlue, brightness);

  static MovieAmbientPalette lerp(
    MovieAmbientPalette from,
    MovieAmbientPalette to,
    double amount,
  ) => MovieAmbientPalette(
    accent: Color.lerp(from.accent, to.accent, amount)!,
    softAccent: Color.lerp(from.softAccent, to.softAccent, amount)!,
    surfaceTint: Color.lerp(from.surfaceTint, to.surfaceTint, amount)!,
    onAccent: Color.lerp(from.onAccent, to.onAccent, amount)!,
  );
}

MovieAmbientPalette normalizeMovieAmbientPalette(
  Color candidate,
  Brightness brightness,
) {
  final hsl = HSLColor.fromColor(candidate);
  final validCandidate =
      hsl.saturation >= 0.12 && hsl.lightness >= 0.08 && hsl.lightness <= 0.92;
  final source = validCandidate ? hsl : HSLColor.fromColor(AppColors.brandBlue);
  final isDark = brightness == Brightness.dark;
  final accent = source
      .withSaturation(source.saturation.clamp(0.34, isDark ? 0.58 : 0.52))
      .withLightness(
        source.lightness.clamp(isDark ? 0.40 : 0.34, isDark ? 0.52 : 0.46),
      )
      .toColor();
  final softAccent = Color.lerp(
    AppColors.brandBlue,
    accent,
    isDark ? 0.62 : 0.26,
  )!;
  final base = isDark ? AppColors.background : const Color(0xFFF2F5F9);
  final surfaceTint = Color.lerp(base, softAccent, isDark ? 0.46 : 0.12)!;
  final onAccent = _contrastRatio(accent, Colors.white) >= 4.5
      ? Colors.white
      : const Color(0xFF07101D);

  return MovieAmbientPalette(
    accent: accent,
    softAccent: softAccent,
    surfaceTint: surfaceTint,
    onAccent: onAccent,
  );
}

double movieAmbientContrastRatio(Color first, Color second) =>
    _contrastRatio(first, second);

double _contrastRatio(Color first, Color second) {
  final lighter = first.computeLuminance() > second.computeLuminance()
      ? first
      : second;
  final darker = identical(lighter, first) ? second : first;
  return (lighter.computeLuminance() + 0.05) /
      (darker.computeLuminance() + 0.05);
}
