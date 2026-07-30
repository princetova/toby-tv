import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toby_tv/app/app.dart';
import 'package:toby_tv/features/onboarding/presentation/onboarding_screen.dart';
import 'package:toby_tv/features/splash/presentation/splash_screen.dart';
import 'package:toby_tv/features/splash/splash_timeline.dart';

import 'splash_test_harness.dart';

void main() {
  testWidgets('splash navigates to onboarding after completion', (
    tester,
  ) async {
    await precacheSplashAssetsForTest(tester);
    await tester.pumpWidget(const ProviderScope(child: TobyTvApp()));
    await tester.pump();
    await tester.pump(
      SplashTimeline.totalDuration + const Duration(milliseconds: 1),
    );
    await tester.pumpAndSettle();

    expect(find.byType(OnboardingScreen), findsOneWidget);
    expect(find.byType(SplashScreen), findsNothing);
  });

  testWidgets('completion callback runs only once', (tester) async {
    await precacheSplashAssetsForTest(tester);
    var completionCount = 0;
    await tester.pumpWidget(
      splashHarness(onCompleted: () => completionCount++),
    );
    await tester.pump();

    await tester.pump(
      SplashTimeline.totalDuration + const Duration(milliseconds: 1),
    );
    await tester.pump(const Duration(seconds: 2));

    expect(completionCount, 1);
  });

  testWidgets('reduced motion completes without the full timeline', (
    tester,
  ) async {
    await precacheSplashAssetsForTest(tester);
    var completionCount = 0;
    await tester.pumpWidget(
      splashHarness(reducedMotion: true, onCompleted: () => completionCount++),
    );
    await tester.pump();

    expect(
      find.byKey(const ValueKey('splash-screen-reduced-motion')),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('splash-wordmark')), findsOneWidget);

    await tester.pump(
      SplashTimeline.reducedMotionDuration + const Duration(milliseconds: 1),
    );

    expect(completionCount, 1);
    expect(
      SplashTimeline.reducedMotionDuration,
      lessThan(SplashTimeline.totalDuration),
    );
  });

  testWidgets('portrait timeline has no overflow or uncaught exception', (
    tester,
  ) async {
    await precacheSplashAssetsForTest(tester);
    await setSurfaceSize(tester, const Size(393, 852));
    await tester.pumpWidget(splashHarness());
    await tester.pump();

    await tester.pump(
      const Duration(milliseconds: SplashTimeline.barTransitionStart),
    );
    expect(tester.takeException(), isNull);
    await tester.pump(
      const Duration(
        milliseconds:
            SplashTimeline.brushEnd - SplashTimeline.barTransitionStart,
      ),
    );
    expect(tester.takeException(), isNull);
    await tester.pump(
      const Duration(
        milliseconds: SplashTimeline.wordmarkHoldEnd - SplashTimeline.brushEnd,
      ),
    );
    expect(tester.takeException(), isNull);
    await tester.pump(
      const Duration(
        milliseconds:
            SplashTimeline.totalMilliseconds -
            SplashTimeline.wordmarkHoldEnd +
            1,
      ),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('wide preview has no overflow or uncaught exception', (
    tester,
  ) async {
    await precacheSplashAssetsForTest(tester);
    await setSurfaceSize(tester, const Size(1200, 700));
    await tester.pumpWidget(splashHarness());
    await tester.pump();

    await tester.pump(
      const Duration(milliseconds: SplashTimeline.brushStart + 200),
    );
    expect(tester.takeException(), isNull);
    await tester.pump(
      const Duration(
        milliseconds:
            SplashTimeline.totalMilliseconds - SplashTimeline.brushStart - 199,
      ),
    );
    expect(tester.takeException(), isNull);
  });
}
