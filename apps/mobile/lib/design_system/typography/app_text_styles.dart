import 'package:flutter/material.dart';

abstract final class AppTextStyles {
  static const onboardingHeadline = TextStyle(
    color: Colors.white,
    fontSize: 32,
    fontWeight: FontWeight.w800,
    height: 1.08,
    letterSpacing: -0.6,
  );

  static const onboardingBody = TextStyle(
    color: Color(0xFFF2F4F8),
    fontSize: 16,
    fontWeight: FontWeight.w400,
    height: 1.4,
  );

  static const actionPrompt = TextStyle(
    color: Colors.white,
    fontSize: 16,
    fontWeight: FontWeight.w500,
    height: 1.3,
  );

  static const buttonLabel = TextStyle(
    color: Colors.white,
    fontSize: 17,
    fontWeight: FontWeight.w700,
    height: 1.2,
  );

  static const compactAction = TextStyle(
    color: Colors.white,
    fontSize: 15,
    fontWeight: FontWeight.w600,
    height: 1.2,
  );
}
