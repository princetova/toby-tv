import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../design_system/tokens/app_radius.dart';
import '../onboarding_layout.dart';

class OnboardingHeroShape extends StatelessWidget {
  const OnboardingHeroShape({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      key: const ValueKey('onboarding-hero-gradient-border'),
      foregroundPainter: const OnboardingHeroBorderPainter(),
      child: ClipPath(clipper: const _OnboardingHeroClipper(), child: child),
    );
  }
}

class _OnboardingHeroClipper extends CustomClipper<Path> {
  const _OnboardingHeroClipper();

  @override
  Path getClip(Size size) => _heroPath(size);

  @override
  bool shouldReclip(_OnboardingHeroClipper oldClipper) => false;
}

class OnboardingHeroBorderPainter extends CustomPainter {
  const OnboardingHeroBorderPainter();

  static const strokeWidth = 1.0;
  static const borderStops = [0.0, 0.35, 0.58, 0.75, 1.0];
  static const borderColors = [
    Color(0xF5FFFFFF),
    Color(0xCCFFFFFF),
    Color(0x708FC4EE),
    Color(0x29045DAB),
    Color(0x00045DAB),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: borderColors,
        stops: borderStops,
      ).createShader(Offset.zero & size);

    canvas.drawPath(_heroPath(size), paint);
  }

  @override
  bool shouldRepaint(OnboardingHeroBorderPainter oldDelegate) => false;
}

Path _heroPath(Size size) {
  final upperRadius = math.min(
    AppRadius.large,
    math.min(size.width, size.height) / 2,
  );
  final lowerRadius = math.min(18.0, upperRadius);
  final curveDepth = math.min(
    OnboardingLayout.heroCurveDepth,
    size.height * 0.05,
  );
  final centreX = size.width / 2;

  return Path()
    ..moveTo(upperRadius, 0)
    ..lineTo(size.width - upperRadius, 0)
    ..quadraticBezierTo(size.width, 0, size.width, upperRadius)
    ..lineTo(size.width, size.height - lowerRadius)
    ..quadraticBezierTo(
      size.width,
      size.height,
      size.width - lowerRadius,
      size.height,
    )
    ..cubicTo(
      size.width * 0.78,
      size.height,
      size.width * 0.62,
      size.height - curveDepth,
      centreX,
      size.height - curveDepth,
    )
    ..cubicTo(
      size.width * 0.38,
      size.height - curveDepth,
      size.width * 0.22,
      size.height,
      lowerRadius,
      size.height,
    )
    ..quadraticBezierTo(0, size.height, 0, size.height - lowerRadius)
    ..lineTo(0, upperRadius)
    ..quadraticBezierTo(0, 0, upperRadius, 0)
    ..close();
}
