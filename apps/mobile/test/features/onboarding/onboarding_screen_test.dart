import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toby_tv/app/theme/app_theme.dart';
import 'package:toby_tv/features/onboarding/models/onboarding_page_data.dart';
import 'package:toby_tv/features/onboarding/presentation/onboarding_layout.dart';
import 'package:toby_tv/features/onboarding/presentation/onboarding_screen.dart';
import 'package:toby_tv/features/onboarding/presentation/pages/onboarding_benefits_page.dart';
import 'package:toby_tv/features/onboarding/presentation/pages/onboarding_intro_page.dart';
import 'package:toby_tv/features/onboarding/presentation/widgets/onboarding_actions.dart';
import 'package:toby_tv/features/onboarding/presentation/widgets/onboarding_header.dart';
import 'package:toby_tv/features/onboarding/presentation/widgets/onboarding_hero_shape.dart';
import 'package:toby_tv/features/onboarding/presentation/widgets/onboarding_page_indicator.dart';

void main() {
  testWidgets('static shell renders approved Screen 1 content exactly once', (
    tester,
  ) async {
    await tester.pumpWidget(_onboardingHarness());
    await tester.pump();

    expect(find.byType(OnboardingScreen), findsOneWidget);
    expect(find.byType(OnboardingHeader), findsOneWidget);
    expect(find.byType(OnboardingActions), findsOneWidget);
    expect(find.byType(OnboardingPageIndicator), findsOneWidget);
    expect(find.text('Sign In'), findsOneWidget);
    expect(find.text('New to TOBY TV?'), findsOneWidget);
    expect(find.text('Get Started'), findsOneWidget);
    expect(find.byType(PageView), findsOneWidget);
    expect(find.byKey(const ValueKey('onboarding-intro-page')), findsOneWidget);
    expect(
      find.byKey(const ValueKey('onboarding-benefits-page')),
      findsNothing,
    );
    expect(
      find.text('Movies and shows,\nready in just a few\ntaps'),
      findsOneWidget,
    );
    expect(
      find.text('Stream for free. No subscription required.'),
      findsOneWidget,
    );
    expect(find.textContaining('Games'), findsNothing);
    expect(find.text('Plans start at just US\$0.00'), findsNothing);
    expect(find.byIcon(Icons.arrow_forward_rounded), findsOneWidget);
    expect(find.byIcon(Icons.more_vert), findsNothing);
    expect(find.byIcon(Icons.more_horiz), findsNothing);
  });

  testWidgets('PageView contains only the two card slides', (tester) async {
    await tester.pumpWidget(_onboardingHarness());

    final pageViewFinder = find.byKey(const ValueKey('onboarding-page-view'));
    final pageView = tester.widget<PageView>(pageViewFinder);
    final delegate = pageView.childrenDelegate as SliverChildListDelegate;

    expect(delegate.children, hasLength(2));
    expect(delegate.children[0], isA<OnboardingIntroPage>());
    expect(delegate.children[1], isA<OnboardingBenefitsPage>());
    expect(
      find.descendant(
        of: pageViewFinder,
        matching: find.byType(OnboardingHeader),
        skipOffstage: false,
      ),
      findsNothing,
    );
    expect(
      find.descendant(
        of: pageViewFinder,
        matching: find.byType(OnboardingPageIndicator),
        skipOffstage: false,
      ),
      findsNothing,
    );
    expect(
      find.descendant(
        of: pageViewFinder,
        matching: find.byType(OnboardingActions),
        skipOffstage: false,
      ),
      findsNothing,
    );
  });

  testWidgets('card swipe updates state without moving static elements', (
    tester,
  ) async {
    const viewport = Size(393, 852);
    const systemPadding = EdgeInsets.only(top: 44, bottom: 34);
    final semantics = tester.ensureSemantics();
    await _setSurfaceSize(tester, viewport);
    await tester.pumpWidget(_onboardingHarness(systemPadding: systemPadding));
    await tester.pump();

    final headerBefore = _rectFor(tester, 'onboarding-header');
    final carouselBefore = _rectFor(tester, 'onboarding-carousel-viewport');
    final indicatorBefore = _rectFor(tester, 'onboarding-page-indicator');
    final promptBefore = _rectFor(tester, 'onboarding-account-prompt');
    final buttonBefore = _rectFor(tester, 'toby-primary-button');
    final introCardBefore = _rectFor(tester, 'onboarding-hero-card');

    expect(find.bySemanticsLabel('Page 1 of 2'), findsOneWidget);
    await _swipeToBenefits(tester, ensureCarouselVisible: false);

    expect(find.bySemanticsLabel('Page 2 of 2'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('onboarding-benefits-page')),
      findsOneWidget,
    );
    expect(_rectFor(tester, 'onboarding-header'), headerBefore);
    expect(_rectFor(tester, 'onboarding-carousel-viewport'), carouselBefore);
    expect(_rectFor(tester, 'onboarding-page-indicator'), indicatorBefore);
    expect(_rectFor(tester, 'onboarding-account-prompt'), promptBefore);
    expect(_rectFor(tester, 'toby-primary-button'), buttonBefore);
    expect(
      _rectFor(tester, 'onboarding-benefits-page').size,
      introCardBefore.size,
    );

    await tester.drag(
      find.byKey(const ValueKey('onboarding-carousel-viewport')),
      const Offset(320, 0),
    );
    await _pumpPageTransition(tester);

    expect(find.byKey(const ValueKey('onboarding-intro-page')), findsOneWidget);
    expect(find.bySemanticsLabel('Page 1 of 2'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('horizontal drag over Get Started does not change the card', (
    tester,
  ) async {
    await _setSurfaceSize(tester, const Size(393, 852));
    await tester.pumpWidget(_onboardingHarness());
    await tester.pump();
    await tester.ensureVisible(find.text('Get Started'));
    await tester.pump();

    final buttonRect = tester.getRect(find.text('Get Started'));
    await tester.dragFrom(buttonRect.center, const Offset(-300, 0));
    await _pumpPageTransition(tester);

    expect(find.byKey(const ValueKey('onboarding-intro-page')), findsOneWidget);
    expect(find.bySemanticsLabel('Page 1 of 2'), findsOneWidget);
  });

  testWidgets('Screen 2 card renders only the approved copy and iconography', (
    tester,
  ) async {
    await tester.pumpWidget(_onboardingHarness());
    await _swipeToBenefits(tester);

    expect(find.text('Ready for endless\nentertainment?'), findsOneWidget);
    expect(find.text('Watch movies and shows offline'), findsOneWidget);
    expect(find.text('Fresh titles added regularly'), findsOneWidget);
    expect(find.text('No subscription required'), findsOneWidget);
    expect(find.text('Cancel anytime'), findsNothing);
    expect(find.text('New releases added weekly'), findsNothing);
    expect(find.text('Create an account'), findsNothing);
    expect(find.textContaining('Games'), findsNothing);
    expect(find.byIcon(Icons.check_rounded), findsNWidgets(3));
    expect(find.byIcon(Icons.arrow_forward_rounded), findsOneWidget);
    expect(find.byIcon(Icons.more_vert), findsNothing);
    expect(find.byIcon(Icons.more_horiz), findsNothing);
    expect(find.text('Sign In'), findsOneWidget);
    expect(find.text('New to TOBY TV?'), findsOneWidget);
    expect(find.text('Get Started'), findsOneWidget);
  });

  testWidgets('Screen 2 heading and benefits expose focused semantics', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(_onboardingHarness());
    await _swipeToBenefits(tester);

    final heading = tester.getSemantics(
      find.byKey(const ValueKey('onboarding-benefits-headline')),
    );
    expect(heading.flagsCollection.isHeader, isTrue);
    expect(
      find.bySemanticsLabel('Watch movies and shows offline'),
      findsOneWidget,
    );
    expect(
      find.bySemanticsLabel('Fresh titles added regularly'),
      findsOneWidget,
    );
    expect(find.bySemanticsLabel('No subscription required'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('Screen 2 reuses the collage without the Screen 1 border', (
    tester,
  ) async {
    final data = await rootBundle.load(
      OnboardingPageData.pageTwo.collageAssetPath,
    );
    expect(data.lengthInBytes, greaterThan(0));

    await tester.pumpWidget(_onboardingHarness());
    await _swipeToBenefits(tester);

    final collage = tester.widget<Image>(
      find.byKey(const ValueKey('onboarding-benefits-collage')),
    );
    expect(collage.image, isA<AssetImage>());
    expect(
      (collage.image as AssetImage).assetName,
      OnboardingPageData.pageOne.collageAssetPath,
    );
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('onboarding-benefits-page')),
        matching: find.byKey(const ValueKey('onboarding-hero-gradient-border')),
        skipOffstage: false,
      ),
      findsNothing,
    );
    expect(
      tester.getRect(find.byKey(const ValueKey('onboarding-benefits-collage'))),
      tester.getRect(find.byKey(const ValueKey('onboarding-benefits-page'))),
    );
  });

  testWidgets('compact header monogram announces TOBY TV', (tester) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(_onboardingHarness());

    expect(find.bySemanticsLabel('TOBY TV'), findsOneWidget);
    expect(find.byKey(const ValueKey('toby-monogram')), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('Screen 1 collage asset renders with one description', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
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
    expect(
      find.bySemanticsLabel(
        RegExp(OnboardingPageData.pageOne.collageSemanticLabel),
      ),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
    semantics.dispose();
  });

  testWidgets('page indicator initially announces Page 1 of 2', (tester) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(_onboardingHarness());

    expect(find.bySemanticsLabel('Page 1 of 2'), findsOneWidget);
    expect(find.byKey(const ValueKey('onboarding-page-dot-0')), findsOneWidget);
    expect(find.byKey(const ValueKey('onboarding-page-dot-1')), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('shared Get Started callback fires after a card swipe', (
    tester,
  ) async {
    var callbackCount = 0;
    await tester.pumpWidget(
      _onboardingHarness(onGetStarted: () => callbackCount++),
    );
    await _swipeToBenefits(tester);

    await tester.ensureVisible(find.text('Get Started'));
    await tester.pump();
    await tester.tap(find.text('Get Started'));

    expect(callbackCount, 1);
  });

  testWidgets('static Sign In callback fires after a card swipe', (
    tester,
  ) async {
    var callbackCount = 0;
    await tester.pumpWidget(
      _onboardingHarness(onSignIn: () => callbackCount++),
    );
    await _swipeToBenefits(tester);

    await tester.ensureVisible(find.text('Sign In'));
    await tester.pump();
    await tester.tap(find.text('Sign In'));

    expect(callbackCount, 1);
  });

  testWidgets('rapid Get Started taps request navigation only once', (
    tester,
  ) async {
    var callbackCount = 0;
    await tester.pumpWidget(
      _onboardingHarness(onGetStarted: () => callbackCount++),
    );
    await tester.ensureVisible(find.text('Get Started'));
    await tester.pump();

    await tester.tap(find.text('Get Started'));
    await tester.tap(find.text('Get Started'));

    expect(callbackCount, 1);
  });

  testWidgets('rapid Sign In taps request navigation only once', (
    tester,
  ) async {
    var callbackCount = 0;
    await tester.pumpWidget(
      _onboardingHarness(onSignIn: () => callbackCount++),
    );

    await tester.tap(find.text('Sign In'));
    await tester.tap(find.text('Sign In'));

    expect(callbackCount, 1);
  });

  testWidgets('393 by 852 keeps both slides usable without overflow', (
    tester,
  ) async {
    await _expectBothSlidesUsableAt(tester, const Size(393, 852));
  });

  testWidgets('reference geometry preserves the approved Screen 1 result', (
    tester,
  ) async {
    const viewport = Size(393, 852);
    const systemPadding = EdgeInsets.only(top: 44, bottom: 34);
    await _setSurfaceSize(tester, viewport);
    await tester.pumpWidget(_onboardingHarness(systemPadding: systemPadding));
    await tester.pump();

    final headerRect = _rectFor(tester, 'onboarding-header');
    final wordmarkRect = _rectFor(tester, 'toby-monogram');
    final signInTouchRect = _rectFor(tester, 'onboarding-sign-in');
    final signInVisualRect = _rectFor(tester, 'onboarding-sign-in-visual');
    final carouselRect = _rectFor(tester, 'onboarding-carousel-viewport');
    final heroRect = _rectFor(tester, 'onboarding-hero-card');
    final primaryButtonRect = _rectFor(tester, 'toby-primary-button');

    expect(headerRect.top - systemPadding.top, inInclusiveRange(22.0, 28.0));
    expect(wordmarkRect.size, const Size(54, 54));
    expect(signInVisualRect.size, const Size(84, 42));
    expect(signInTouchRect.height, greaterThanOrEqualTo(48));
    expect(carouselRect.top, inInclusiveRange(142.0, 153.0));
    expect(carouselRect.width, closeTo(353, 0.5));
    expect(carouselRect.height, inInclusiveRange(520.0, 545.0));
    expect(heroRect, carouselRect);
    expect(
      carouselRect.width / carouselRect.height,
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

  testWidgets('page dots keep the approved animated geometry', (tester) async {
    await tester.pumpWidget(_onboardingHarness());
    await tester.pump();

    var firstRect = _rectFor(tester, 'onboarding-page-dot-0');
    var secondRect = _rectFor(tester, 'onboarding-page-dot-1');
    expect(firstRect.size, const Size.square(8));
    expect(secondRect.size, const Size.square(7.5));
    expect(
      secondRect.left - firstRect.right,
      closeTo(OnboardingLayout.indicatorDotGap, 0.1),
    );

    await _swipeToBenefits(tester);
    firstRect = _rectFor(tester, 'onboarding-page-dot-0');
    secondRect = _rectFor(tester, 'onboarding-page-dot-1');
    expect(firstRect.size, const Size.square(7.5));
    expect(secondRect.size, const Size.square(8));
  });

  testWidgets('reduced motion removes the page indicator animation', (
    tester,
  ) async {
    await tester.pumpWidget(_onboardingHarness(disableAnimations: true));

    final dots = tester.widgetList<AnimatedContainer>(
      find.descendant(
        of: find.byKey(const ValueKey('onboarding-page-indicator')),
        matching: find.byType(AnimatedContainer),
      ),
    );

    expect(dots, hasLength(2));
    expect(dots.every((dot) => dot.duration == Duration.zero), isTrue);
  });

  testWidgets('smaller phone remains scrollable and overflow-free', (
    tester,
  ) async {
    await _expectBothSlidesUsableAt(tester, const Size(320, 568));
  });

  testWidgets('taller Android viewport has no overflow', (tester) async {
    await _expectBothSlidesUsableAt(tester, const Size(412, 915));
  });

  testWidgets('wide Chrome preview centres a bounded carousel', (tester) async {
    const viewport = Size(1200, 700);
    await _setSurfaceSize(tester, viewport);
    await tester.pumpWidget(_onboardingHarness());
    await tester.pump();

    final contentRect = _rectFor(tester, 'onboarding-content-column');
    final carouselRect = _rectFor(tester, 'onboarding-carousel-viewport');
    expect(contentRect.width, lessThanOrEqualTo(460));
    expect(contentRect.center.dx, closeTo(viewport.width / 2, 0.5));
    expect(carouselRect.width, closeTo(460, 0.5));
    expect(carouselRect.center.dx, closeTo(viewport.width / 2, 0.5));

    await _swipeToBenefits(tester);
    final benefitsSize = _rectFor(tester, 'onboarding-benefits-page').size;
    expect(benefitsSize.width, closeTo(carouselRect.width, 0.01));
    expect(benefitsSize.height, closeTo(carouselRect.height, 0.01));
    await tester.ensureVisible(find.text('Get Started'));
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  testWidgets('200 percent text scale remains usable and scrollable', (
    tester,
  ) async {
    await _setSurfaceSize(tester, const Size(393, 852));
    await tester.pumpWidget(
      _onboardingHarness(textScaler: const TextScaler.linear(2)),
    );
    await tester.pump();

    await tester.ensureVisible(find.text('Get Started'));
    await tester.pump();
    expect(tester.takeException(), isNull);

    await _swipeToBenefits(tester);
    await tester.ensureVisible(find.text('Get Started'));
    await tester.pump();

    expect(find.text('Ready for endless\nentertainment?'), findsOneWidget);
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
  bool disableAnimations = false,
}) {
  return MaterialApp(
    theme: AppTheme.dark,
    home: MediaQuery(
      data: MediaQueryData(
        padding: systemPadding,
        viewPadding: systemPadding,
        textScaler: textScaler,
        disableAnimations: disableAnimations,
      ),
      child: OnboardingScreen(
        onSignIn: onSignIn ?? () {},
        onGetStarted: onGetStarted ?? () {},
      ),
    ),
  );
}

Future<void> _expectBothSlidesUsableAt(
  WidgetTester tester,
  Size viewport,
) async {
  await _setSurfaceSize(tester, viewport);
  await tester.pumpWidget(_onboardingHarness());
  await tester.pump();

  expect(find.byKey(const ValueKey('onboarding-scroll-view')), findsOneWidget);
  expect(tester.takeException(), isNull);

  await tester.ensureVisible(find.text('Get Started'));
  await tester.pump();
  expect(find.text('Get Started'), findsOneWidget);
  expect(tester.takeException(), isNull);

  await _swipeToBenefits(tester);
  await tester.ensureVisible(find.text('Get Started'));
  await tester.pump();

  expect(find.text('Ready for endless\nentertainment?'), findsOneWidget);
  expect(find.text('Get Started'), findsOneWidget);
  expect(tester.takeException(), isNull);
}

Future<void> _swipeToBenefits(
  WidgetTester tester, {
  bool ensureCarouselVisible = true,
}) async {
  final carouselFinder = find.byKey(
    const ValueKey('onboarding-carousel-viewport'),
  );
  if (ensureCarouselVisible) {
    await tester.ensureVisible(carouselFinder);
    await tester.pump();
  }
  await tester.drag(carouselFinder, const Offset(-320, 0));
  await _pumpPageTransition(tester);
}

Future<void> _pumpPageTransition(WidgetTester tester) async {
  await tester.pump(const Duration(milliseconds: 500));
  await tester.pump(const Duration(milliseconds: 200));
}

Rect _rectFor(WidgetTester tester, String key) {
  return tester.getRect(find.byKey(ValueKey(key)));
}

Future<void> _setSurfaceSize(WidgetTester tester, Size size) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
}
