import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toby_tv/app/theme/app_theme.dart';
import 'package:toby_tv/design_system/components/branding/toby_wordmark.dart';
import 'package:toby_tv/features/onboarding/models/onboarding_page_data.dart';
import 'package:toby_tv/features/onboarding/presentation/onboarding_layout.dart';
import 'package:toby_tv/features/onboarding/presentation/onboarding_screen.dart';
import 'package:toby_tv/features/onboarding/presentation/widgets/onboarding_hero_shape.dart';

void main() {
  testWidgets('Onboarding Screen 1 renders only the approved content', (
    tester,
  ) async {
    await tester.pumpWidget(_onboardingHarness());
    await tester.pump();

    expect(find.byType(OnboardingScreen), findsOneWidget);
    expect(find.byKey(const ValueKey('toby-wordmark')), findsOneWidget);
    expect(find.text('Sign In'), findsOneWidget);
    expect(
      find.text('Movies and shows,\nready in just a few\ntaps'),
      findsOneWidget,
    );
    expect(
      find.text('Stream for free. No subscription required.'),
      findsOneWidget,
    );
    expect(find.text('New to TOBY TV?'), findsOneWidget);
    expect(find.text('Get Started'), findsOneWidget);
    expect(find.textContaining('Games'), findsNothing);
    expect(find.text('Plans start at just US\$0.00'), findsNothing);
    expect(find.byIcon(Icons.arrow_forward_rounded), findsOneWidget);
    expect(find.byIcon(Icons.more_vert), findsNothing);
    expect(find.byIcon(Icons.more_horiz), findsNothing);
  });

  testWidgets('wordmark announces TOBY TV', (tester) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(_onboardingHarness());

    expect(find.bySemanticsLabel('TOBY TV'), findsOneWidget);
    expect(find.byKey(const ValueKey(TobyWordmark.assetPath)), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('collage asset is registered and renders without exception', (
    tester,
  ) async {
    final data = await rootBundle.load(
      OnboardingPageData.pageOne.collageAssetPath,
    );
    expect(data.lengthInBytes, greaterThan(0));

    await tester.pumpWidget(_onboardingHarness());
    await tester.pump();

    expect(
      find.byKey(ValueKey(OnboardingPageData.pageOne.collageAssetPath)),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('collage has one meaningful semantic description', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(_onboardingHarness());

    expect(
      find.bySemanticsLabel(OnboardingPageData.pageOne.collageSemanticLabel),
      findsOneWidget,
    );
    semantics.dispose();
  });

  testWidgets('page indicator announces Page 1 of 2', (tester) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(_onboardingHarness());

    expect(find.bySemanticsLabel('Page 1 of 2'), findsOneWidget);
    expect(find.byKey(const ValueKey('onboarding-page-dot-0')), findsOneWidget);
    expect(find.byKey(const ValueKey('onboarding-page-dot-1')), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('Get Started callback fires', (tester) async {
    var callbackCount = 0;
    await tester.pumpWidget(
      _onboardingHarness(onGetStarted: () => callbackCount++),
    );

    await tester.ensureVisible(find.text('Get Started'));
    await tester.tap(find.text('Get Started'));

    expect(callbackCount, 1);
  });

  testWidgets('Sign In callback fires', (tester) async {
    var callbackCount = 0;
    await tester.pumpWidget(
      _onboardingHarness(onSignIn: () => callbackCount++),
    );

    await tester.tap(find.text('Sign In'));

    expect(callbackCount, 1);
  });

  testWidgets('393 by 852 portrait reference has no overflow', (tester) async {
    await _expectUsableAt(tester, const Size(393, 852));
  });

  testWidgets('reference geometry matches the cinematic composition', (
    tester,
  ) async {
    const viewport = Size(393, 852);
    const systemPadding = EdgeInsets.only(top: 44, bottom: 34);
    await _setSurfaceSize(tester, viewport);
    await tester.pumpWidget(_onboardingHarness(systemPadding: systemPadding));
    await tester.pump();

    final headerRect = tester.getRect(
      find.byKey(const ValueKey('onboarding-header')),
    );
    final wordmarkRect = tester.getRect(
      find.byKey(const ValueKey('toby-wordmark')),
    );
    final signInTouchRect = tester.getRect(
      find.byKey(const ValueKey('onboarding-sign-in')),
    );
    final signInVisualRect = tester.getRect(
      find.byKey(const ValueKey('onboarding-sign-in-visual')),
    );
    final heroRect = tester.getRect(
      find.byKey(const ValueKey('onboarding-hero-card')),
    );
    final primaryButtonRect = tester.getRect(
      find.byKey(const ValueKey('toby-primary-button')),
    );

    expect(headerRect.top - systemPadding.top, inInclusiveRange(22.0, 28.0));
    expect(wordmarkRect.width, inInclusiveRange(104.0, 112.0));
    expect(signInVisualRect.size, const Size(84, 42));
    expect(signInTouchRect.height, greaterThanOrEqualTo(48));
    expect(heroRect.top, inInclusiveRange(142.0, 153.0));
    expect(heroRect.width, closeTo(353, 0.5));
    expect(heroRect.height, inInclusiveRange(520.0, 545.0));
    expect(
      heroRect.width / heroRect.height,
      closeTo(OnboardingLayout.referenceHeroAspectRatio, 0.01),
    );
    expect(
      primaryButtonRect.bottom,
      lessThanOrEqualTo(viewport.height - systemPadding.bottom),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('hero uses one fading gradient-border painter', (tester) async {
    await tester.pumpWidget(_onboardingHarness());
    await tester.pump();

    final customPaint = tester.widget<CustomPaint>(
      find.byKey(const ValueKey('onboarding-hero-gradient-border')),
    );

    expect(customPaint.foregroundPainter, isA<OnboardingHeroBorderPainter>());
    expect(OnboardingHeroBorderPainter.strokeWidth, 1);
    expect(OnboardingHeroBorderPainter.borderStops.first, 0);
    expect(OnboardingHeroBorderPainter.borderStops.last, 1);
    expect(
      OnboardingHeroBorderPainter.borderColors.first,
      const Color(0xF5FFFFFF),
    );
    expect(
      OnboardingHeroBorderPainter.borderColors.last,
      const Color(0x00045DAB),
    );
    expect(OnboardingLayout.heroCurveDepth, inInclusiveRange(16.0, 22.0));
  });

  testWidgets('page dots use the compact connected geometry', (tester) async {
    await tester.pumpWidget(_onboardingHarness());
    await tester.pump();

    final selectedRect = tester.getRect(
      find.byKey(const ValueKey('onboarding-page-dot-0')),
    );
    final unselectedRect = tester.getRect(
      find.byKey(const ValueKey('onboarding-page-dot-1')),
    );

    expect(selectedRect.size, const Size.square(8));
    expect(unselectedRect.size, const Size.square(7.5));
    expect(
      unselectedRect.left - selectedRect.right,
      closeTo(OnboardingLayout.indicatorDotGap, 0.1),
    );
  });

  testWidgets('smaller phone viewport scrolls without overflow', (
    tester,
  ) async {
    await _expectUsableAt(tester, const Size(320, 568));
  });

  testWidgets('taller Android viewport has no overflow', (tester) async {
    await _expectUsableAt(tester, const Size(412, 915));
  });

  testWidgets('wide Chrome preview centres a bounded mobile column', (
    tester,
  ) async {
    const viewport = Size(1200, 700);
    await _setSurfaceSize(tester, viewport);
    await tester.pumpWidget(_onboardingHarness());
    await tester.pump();

    final contentRect = tester.getRect(
      find.byKey(const ValueKey('onboarding-content-column')),
    );
    expect(contentRect.width, lessThanOrEqualTo(460));
    expect(contentRect.center.dx, closeTo(viewport.width / 2, 0.5));

    await tester.ensureVisible(find.text('Get Started'));
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  testWidgets('large text scaling remains scrollable and usable', (
    tester,
  ) async {
    await _setSurfaceSize(tester, const Size(393, 852));
    await tester.pumpWidget(
      _onboardingHarness(textScaler: const TextScaler.linear(2)),
    );
    await tester.pump();

    await tester.ensureVisible(find.text('Get Started'));
    await tester.pump();

    expect(find.text('Get Started'), findsOneWidget);
    expect(find.text('Sign In'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

Widget _onboardingHarness({
  VoidCallback? onSignIn,
  VoidCallback? onGetStarted,
  TextScaler textScaler = TextScaler.noScaling,
  EdgeInsets systemPadding = EdgeInsets.zero,
}) {
  return MaterialApp(
    theme: AppTheme.dark,
    home: MediaQuery(
      data: MediaQueryData(
        padding: systemPadding,
        viewPadding: systemPadding,
        textScaler: textScaler,
      ),
      child: OnboardingScreen(
        onSignIn: onSignIn ?? () {},
        onGetStarted: onGetStarted ?? () {},
      ),
    ),
  );
}

Future<void> _expectUsableAt(WidgetTester tester, Size viewport) async {
  await _setSurfaceSize(tester, viewport);
  await tester.pumpWidget(_onboardingHarness());
  await tester.pump();

  expect(find.byKey(const ValueKey('onboarding-scroll-view')), findsOneWidget);
  expect(tester.takeException(), isNull);

  await tester.ensureVisible(find.text('Get Started'));
  await tester.pump();

  expect(find.text('Get Started'), findsOneWidget);
  expect(tester.takeException(), isNull);
}

Future<void> _setSurfaceSize(WidgetTester tester, Size size) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
}
