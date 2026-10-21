import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toby_tv/app/app.dart';
import 'package:toby_tv/features/onboarding/presentation/onboarding_screen.dart';
import 'package:toby_tv/features/splash/presentation/splash_screen.dart';
import 'package:toby_tv/features/splash/splash_timeline.dart';

import 'splash_test_harness.dart';

void main() {
  testWidgets('splash navigates to onboarding after cinematic completion', (
    tester,
  ) async {
    await tester.pumpWidget(const ProviderScope(child: TobyTvApp()));
    await tester.pump();
    await tester.pump(
      SplashTimeline.studioIdentDuration + const Duration(milliseconds: 1),
    );
    await tester.pumpAndSettle();

    expect(find.byType(OnboardingScreen), findsOneWidget);
    expect(find.byType(SplashScreen), findsNothing);
  });

  testWidgets('metallic T filament completion callback runs once', (
    tester,
  ) async {
    var completionCount = 0;
    await tester.pumpWidget(
      splashHarness(onCompleted: () => completionCount++),
    );
    await tester.pump();

    expect(
      find.byKey(const ValueKey('splash-metallic-t-filament-ident')),
      findsOneWidget,
    );
    await tester.pump(
      SplashTimeline.studioIdentDuration + const Duration(milliseconds: 1),
    );
    await tester.pump(const Duration(seconds: 1));

    expect(completionCount, 1);
  });

  testWidgets('reduced motion keeps the metallic T without cinematic video', (
    tester,
  ) async {
    var completionCount = 0;
    await tester.pumpWidget(
      splashHarness(reducedMotion: true, onCompleted: () => completionCount++),
    );
    await tester.pump();

    expect(
      find.byKey(const ValueKey('splash-screen-reduced-motion')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('splash-metallic-t-filament-ident')),
      findsOneWidget,
    );
    await tester.pump(
      SplashTimeline.reducedMotionIdentDuration +
          const Duration(milliseconds: 1),
    );

    expect(completionCount, 1);
  });

  testWidgets('portrait and wide filament frames have no uncaught exception', (
    tester,
  ) async {
    await setSurfaceSize(tester, const Size(393, 852));
    await tester.pumpWidget(splashHarness());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 2300));
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(const SizedBox());
    await setSurfaceSize(tester, const Size(1200, 700));
    await tester.pumpWidget(splashHarness());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 2300));
    expect(tester.takeException(), isNull);
  });
}
