import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toby_tv/features/onboarding/presentation/onboarding_screen.dart';
import 'package:toby_tv/features/splash/presentation/splash_screen.dart';
import 'package:toby_tv/features/splash/presentation/widgets/blue_aperture_splash.dart';
import 'package:toby_tv/features/splash/splash_timeline.dart';

import 'splash_test_harness.dart';

void main() {
  testWidgets('active splash mounts only the Blue Aperture architecture', (
    tester,
  ) async {
    await tester.pumpWidget(splashHarness());
    await tester.pump();

    expect(find.byType(BlueApertureSplash), findsOneWidget);
    expect(
      find.byKey(const ValueKey('splash-metallic-t-shard-ident')),
      findsNothing,
    );
    expect(find.byKey(const ValueKey('splash-cinematic-atlas')), findsNothing);
    expect(
      find.byKey(const ValueKey('splash-cinematic-atlas-fallback')),
      findsNothing,
    );
    expect(find.byKey(const ValueKey('splash-screen')), findsOneWidget);
  });

  testWidgets('root timeline visibly enters each normal-motion phase', (
    tester,
  ) async {
    await tester.pumpWidget(splashHarness());
    await tester.pump();

    expect(find.byKey(const ValueKey('splash-light-blades')), findsNothing);
    expect(find.byKey(const ValueKey('splash-blue-aperture')), findsNothing);
    expect(find.byKey(const ValueKey('splash-wordmark')), findsNothing);

    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byKey(const ValueKey('splash-light-blades')), findsNWidgets(4));

    await tester.pump(const Duration(milliseconds: 650));
    expect(find.byKey(const ValueKey('splash-blue-aperture')), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 650));
    expect(find.byKey(const ValueKey('splash-wordmark')), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byKey(const ValueKey('splash-signature-line')), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byKey(const ValueKey('splash-signature-line')), findsNothing);
    expect(find.byKey(const ValueKey('splash-wordmark')), findsOneWidget);
  });

  testWidgets('root navigation occurs exactly once', (tester) async {
    var completionCount = 0;
    await tester.pumpWidget(
      splashHarness(onCompleted: () => completionCount++),
    );
    await tester.pump();
    await tester.pump(
      SplashTimeline.studioIdentDuration + const Duration(milliseconds: 1),
    );
    await tester.pump();

    expect(completionCount, 1);
    await tester.pump(const Duration(seconds: 2));
    expect(completionCount, 1);
  });

  testWidgets('navigation does not depend on child completion', (tester) async {
    var completionCount = 0;
    await tester.pumpWidget(
      splashHarness(
        onCompleted: () => completionCount++,
        testOnlyContent: const SizedBox(key: ValueKey('inert-splash-child')),
      ),
    );
    await tester.pump();
    expect(find.byKey(const ValueKey('inert-splash-child')), findsOneWidget);

    await tester.pump(
      SplashTimeline.studioIdentDuration + const Duration(milliseconds: 1),
    );
    await tester.pump();
    expect(completionCount, 1);
  });

  testWidgets('root failsafe navigates when the controller is idle', (
    tester,
  ) async {
    var completionCount = 0;
    await tester.pumpWidget(
      splashHarness(
        onCompleted: () => completionCount++,
        disableTimeline: true,
      ),
    );
    await tester.pump();
    await tester.pump(
      SplashTimeline.normalFailsafeDuration + const Duration(milliseconds: 1),
    );

    expect(completionCount, 1);
    await tester.pump(const Duration(seconds: 1));
    expect(completionCount, 1);
  });

  testWidgets('reduced-motion path completes without travelling blades', (
    tester,
  ) async {
    var completionCount = 0;
    await tester.pumpWidget(
      splashHarness(reducedMotion: true, onCompleted: () => completionCount++),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(
      find.byKey(const ValueKey('splash-screen-reduced-motion')),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('splash-light-blades')), findsNothing);
    expect(find.byKey(const ValueKey('splash-wordmark')), findsOneWidget);

    await tester.pump(
      SplashTimeline.reducedMotionIdentDuration -
          const Duration(milliseconds: 399),
    );
    await tester.pump();
    expect(completionCount, 1);
  });

  testWidgets('splash route hands off to onboarding after final hold', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => SplashScreen(
            testOnlyContent: const SizedBox(),
            onCompleted: () => Navigator.of(context).pushReplacement(
              MaterialPageRoute<void>(
                builder: (_) =>
                    OnboardingScreen(onSignIn: () {}, onGetStarted: () {}),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(
      Duration(
        milliseconds:
            (SplashTimeline.studioIdentMilliseconds *
                    SplashTimeline.finalHoldStart)
                .round(),
      ),
    );
    expect(find.byType(OnboardingScreen), findsNothing);

    await tester.pump(const Duration(milliseconds: 601));
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.byType(OnboardingScreen), findsOneWidget);
  });

  testWidgets('portrait and wide layouts render without exceptions', (
    tester,
  ) async {
    await setSurfaceSize(tester, const Size(393, 852));
    await tester.pumpWidget(splashHarness());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1800));
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(const SizedBox());
    await setSurfaceSize(tester, const Size(1200, 700));
    await tester.pumpWidget(splashHarness());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1800));
    expect(tester.takeException(), isNull);
  });
}
