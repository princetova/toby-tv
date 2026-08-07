import 'dart:math' as math;

import 'package:flutter/material.dart';

class AbstractCatalogueArtwork extends StatelessWidget {
  const AbstractCatalogueArtwork({
    required this.seed,
    this.borderRadius = 18,
    this.icon,
    super.key,
  });

  final String seed;
  final double borderRadius;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final palette = catalogueArtworkPalette(seed);
    return ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: palette,
          ),
        ),
        child: CustomPaint(
          painter: _ArtworkPainter(palette.last),
          child: Center(
            child: Icon(
              icon ?? Icons.play_arrow_rounded,
              size: 38,
              color: Colors.white.withValues(alpha: 0.82),
            ),
          ),
        ),
      ),
    );
  }
}

List<Color> catalogueArtworkPalette(String seed) {
  const palettes = [
    [Color(0xFF143C91), Color(0xFF091126), Color(0xFF4D1A78)],
    [Color(0xFF006F8E), Color(0xFF081B2A), Color(0xFF163A8D)],
    [Color(0xFF5340B8), Color(0xFF11162D), Color(0xFF006C7A)],
    [Color(0xFF174D78), Color(0xFF0A1120), Color(0xFF6D245F)],
  ];
  return palettes[seed.hashCode.abs() % palettes.length];
}

class _ArtworkPainter extends CustomPainter {
  const _ArtworkPainter(this.accent);
  final Color accent;

  @override
  void paint(Canvas canvas, Size size) {
    final glow = Paint()
      ..color = accent.withValues(alpha: 0.34)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 28);
    canvas.drawCircle(
      Offset(size.width * 0.7, size.height * 0.26),
      math.min(size.width, size.height) * 0.32,
      glow,
    );
    final line = Paint()
      ..color = Colors.white.withValues(alpha: 0.13)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    for (var index = 0; index < 4; index++) {
      final inset = 18.0 + index * 20;
      canvas.drawOval(
        Rect.fromLTWH(
          -size.width * 0.18 + inset,
          size.height * 0.42 + index * 12,
          size.width * 1.12,
          size.height * 0.42,
        ),
        line,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _ArtworkPainter oldDelegate) =>
      oldDelegate.accent != accent;
}
