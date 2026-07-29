import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toby_tv/app/app.dart';
import 'package:toby_tv/design_system/tokens/app_colors.dart';
import 'package:toby_tv/features/foundation/presentation/foundation_screen.dart';
import 'package:toby_tv/features/splash/presentation/splash_screen.dart';
import 'package:toby_tv/features/splash/presentation/widgets/splash_brush_sequence.dart';
import 'package:toby_tv/features/splash/presentation/widgets/splash_glowing_tile.dart';
import 'package:toby_tv/features/splash/presentation/widgets/splash_luminous_shape.dart';
import 'package:toby_tv/features/splash/presentation/widgets/splash_wordmark.dart';
import 'package:toby_tv/features/splash/splash_assets.dart';
import 'package:toby_tv/features/splash/splash_timeline.dart';

void main() {
  test('timeline centralizes the revised splash motion', () {
    expect(SplashTimeline.totalDuration, const Duration(milliseconds: 11750));
    expect(
      SplashTimeline.brushSequenceMilliseconds,
      inInclusiveRange(3800, 4200),
    );
    expect(
      SplashTimeline.postBrushTransitionMilliseconds,
      inInclusiveRange(1800, 2100),
    );
    expect(
      SplashTimeline.brushExpansionMilliseconds,
      inInclusiveRange(320, 400),
    );
    expect(
      SplashTimeline.diagonalFloodMilliseconds,
      inInclusiveRange(650, 750),
    );
    expect(
      SplashTimeline.largeTileReformMilliseconds,
      inInclusiveRange(300, 400),
    );
    expect(
      SplashTimeline.tileContractionMilliseconds,
      inInclusiveRange(450, 550),
    );
    expect(SplashTimeline.wordmarkRevealMilliseconds, 800);
    expect(SplashTimeline.wordmarkHoldMilliseconds, 1050);
    expect(SplashTimeline.wordmarkRetractMilliseconds, 750);
    expect(
      SplashTimeline.brushStart,
      lessThan(SplashTimeline.barTransitionStart),
    );
    expect(SplashTimeline.stageConfigurations, hasLength(6));
    expect(
      SplashTimeline.stageConfigurations.first.brushAlignment,
      Alignment.center,
    );
    expect(
      SplashTimeline.stageConfigurations[1].tileAlignment.x,
      greaterThan(0),
    );
    expect(SplashTimeline.stageConfigurations[3].tileAlignment.x, lessThan(0));
    expect(
      SplashTimeline.stageConfigurations.last.tileAlignment.y,
      greaterThan(0),
    );
    expect(SplashTimeline.glowIntensityAt(0), closeTo(0.88, 0.001));
    expect(SplashTimeline.glowIntensityAt(0.52), closeTo(1, 0.001));
    expect(SplashTimeline.glowIntensityAt(1), closeTo(0.92, 0.001));
  });

  test('adjacent brushes overlap in a smooth crossfade', () {
    final firstBoundary =
        SplashTimeline.brushStart + SplashTimeline.brushStageMilliseconds;
    final timelineValue = firstBoundary / SplashTimeline.totalMilliseconds;

    final outgoingOpacity = SplashTimeline.brushOpacityAt(timelineValue, 0);
    final incomingOpacity = SplashTimeline.brushOpacityAt(timelineValue, 1);

    expect(outgoingOpacity, inInclusiveRange(0.45, 0.55));
    expect(incomingOpacity, inInclusiveRange(0.45, 0.55));
    expect(outgoingOpacity + incomingOpacity, closeTo(1, 0.03));
  });

  test('post-brush phases coordinate brush, flood, tile, and orb motion', () {
    final transitionStart = SplashTimeline.transitionFrameAt(
      SplashTimeline.timelineValueAtMilliseconds(SplashTimeline.brushEnd),
    );
    final earlyExpansion = SplashTimeline.transitionFrameAt(
      SplashTimeline.timelineValueAtMilliseconds(
        SplashTimeline.brushEnd +
            (SplashTimeline.brushExpansionMilliseconds ~/ 2),
      ),
    );
    final peakFlood = SplashTimeline.transitionFrameAt(
      SplashTimeline.timelineValueAtMilliseconds(
        SplashTimeline.brushExpansionEnd +
            ((SplashTimeline.diagonalFloodMilliseconds * 3) ~/ 4),
      ),
    );
    final reform = SplashTimeline.transitionFrameAt(
      SplashTimeline.timelineValueAtMilliseconds(
        SplashTimeline.diagonalFloodEnd +
            (SplashTimeline.largeTileReformMilliseconds ~/ 2),
      ),
    );
    final contractionEarly = SplashTimeline.transitionFrameAt(
      SplashTimeline.timelineValueAtMilliseconds(
        SplashTimeline.largeTileReformEnd +
            (SplashTimeline.tileContractionMilliseconds ~/ 4),
      ),
    );
    final contractionLate = SplashTimeline.transitionFrameAt(
      SplashTimeline.timelineValueAtMilliseconds(
        SplashTimeline.largeTileReformEnd +
            ((SplashTimeline.tileContractionMilliseconds * 3) ~/ 4),
      ),
    );
    final complete = SplashTimeline.transitionFrameAt(
      SplashTimeline.timelineValueAtMilliseconds(SplashTimeline.tileToOrbEnd),
    );

    expect(transitionStart.phase, SplashTransitionPhase.brushExpansion);
    expect(transitionStart.brushOpacity, greaterThanOrEqualTo(0.95));
    expect(
      transitionStart.tileScale,
      closeTo(SplashTimeline.stageConfigurations.last.tileScale, 0.001),
    );

    expect(earlyExpansion.brushOpacity, lessThan(transitionStart.brushOpacity));
    expect(earlyExpansion.brushOpacity, greaterThan(0));
    expect(earlyExpansion.tileScale, greaterThan(transitionStart.tileScale));

    expect(peakFlood.phase, SplashTransitionPhase.diagonalFlood);
    expect(peakFlood.floodCoverage, greaterThanOrEqualTo(0.95));
    expect(peakFlood.floodOpacity, greaterThanOrEqualTo(0.95));
    expect(peakFlood.tileOpacity, closeTo(0, 0.001));

    expect(reform.phase, SplashTransitionPhase.largeTileReform);
    expect(reform.tileOpacity, greaterThan(0));
    expect(
      reform.tileScale,
      greaterThan(SplashTimeline.stageConfigurations.last.tileScale * 3),
    );
    expect(reform.tileRotationTurns.abs(), greaterThan(0.05));

    expect(contractionLate.tileScale, lessThan(contractionEarly.tileScale));
    expect(
      contractionLate.cornerProgress,
      greaterThan(contractionEarly.cornerProgress),
    );
    expect(
      (contractionLate.tileAlignment.x + 0.28).abs() +
          contractionLate.tileAlignment.y.abs(),
      lessThan(
        (contractionEarly.tileAlignment.x + 0.28).abs() +
            contractionEarly.tileAlignment.y.abs(),
      ),
    );

    expect(complete.phase, SplashTransitionPhase.complete);
    expect(complete.brushOpacity, 0);
    expect(complete.cornerProgress, 1);
    expect(complete.orbSurfaceProgress, 1);
    expect(complete.tileAlignment, const Alignment(-0.28, 0));
    expect(
      SplashTimeline.orbOpacityAt(
        SplashTimeline.timelineValueAtMilliseconds(SplashTimeline.tileToOrbEnd),
      ),
      1,
    );
    expect(
      SplashTimeline.wordmarkRevealFactorAt(
        SplashTimeline.timelineValueAtMilliseconds(SplashTimeline.tileToOrbEnd),
      ),
      0,
    );
  });

  testWidgets('orb has a radial dark-to-blue surface and layered glow', (
    tester,
  ) async {
    final holdMidpoint =
        SplashTimeline.wordmarkRevealEnd +
        (SplashTimeline.wordmarkHoldMilliseconds ~/ 2);
    await tester.pumpWidget(
      _wordmarkHarness(
        SplashTimeline.timelineValueAtMilliseconds(holdMidpoint),
      ),
    );

    final surface = tester.widget<DecoratedBox>(
      find.byKey(const ValueKey('wordmark-orb-surface')),
    );
    final decoration = surface.decoration as BoxDecoration;
    final gradient = decoration.gradient as RadialGradient;
    final glowStack = tester.widget<Stack>(
      find.byKey(const ValueKey('wordmark-orb-glow-stack')),
    );

    expect(gradient.colors, contains(SplashGlowStyle.darkCore));
    expect(gradient.colors, contains(AppColors.brandBlue));
    expect(
      find.byKey(const ValueKey('wordmark-orb-atmospheric-glow')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('wordmark-orb-concentrated-glow')),
      findsOneWidget,
    );
    expect(glowStack.clipBehavior, Clip.none);
  });

  testWidgets('opening bar and tile retain dark directional surfaces', (
    tester,
  ) async {
    await tester.pumpWidget(
      _glowingTileHarness(
        SplashTimeline.timelineValueAtMilliseconds(
          SplashTimeline.barRevealMilliseconds,
        ),
      ),
    );

    final barSurface = tester.widget<DecoratedBox>(
      find.byKey(const ValueKey('opening-bar-surface')),
    );
    final tileSurface = tester.widget<DecoratedBox>(
      find.byKey(const ValueKey('moving-tile-surface')),
    );
    final barGradient =
        (barSurface.decoration as BoxDecoration).gradient as LinearGradient;
    final tileGradient =
        (tileSurface.decoration as BoxDecoration).gradient as LinearGradient;

    expect(
      barGradient.colors,
      containsAll([
        AppColors.splashBackground,
        SplashGlowStyle.darkCore,
        SplashGlowStyle.deepNavy,
      ]),
    );
    expect(barGradient.stops![2], lessThanOrEqualTo(0.25));
    expect(tileGradient.colors, contains(SplashGlowStyle.darkCore));
    expect(tileGradient.colors, contains(AppColors.brandBlue));
    expect(tileGradient.begin, isNot(tileGradient.end));
  });

  testWidgets('splash and luminous stacks leave outer bloom unclipped', (
    tester,
  ) async {
    await tester.pumpWidget(_splashHarness());

    final splashStack = tester.widget<Stack>(
      find.byKey(const ValueKey('splash-screen')),
    );
    final luminousStack = tester.widget<Stack>(
      find.byKey(const ValueKey('opening-bar-glow-stack')),
    );

    expect(splashStack.clipBehavior, Clip.none);
    expect(luminousStack.clipBehavior, Clip.none);
  });

  testWidgets('peak flood is broad and has no visible separate small tile', (
    tester,
  ) async {
    const viewport = Size(393, 852);
    await _setSurfaceSize(tester, viewport);
    final peakFloodMilliseconds =
        SplashTimeline.brushExpansionEnd +
        ((SplashTimeline.diagonalFloodMilliseconds * 3) ~/ 4);

    await tester.pumpWidget(
      _glowingTileHarness(
        SplashTimeline.timelineValueAtMilliseconds(peakFloodMilliseconds),
      ),
    );

    final floodOpacity = tester.widget<Opacity>(
      find.byKey(const ValueKey('splash-transition-flood-opacity')),
    );
    final tileOpacity = tester.widget<Opacity>(
      find.byKey(const ValueKey('splash-transition-tile-opacity')),
    );
    final floodSize = tester.getSize(
      find.byKey(const ValueKey('splash-transition-flood-surface-size')),
    );

    expect(floodOpacity.opacity, greaterThanOrEqualTo(0.95));
    expect(tileOpacity.opacity, closeTo(0, 0.001));
    expect(floodSize.width, greaterThan(viewport.width * 1.5));
    expect(floodSize.height, greaterThan(viewport.height));
  });

  testWidgets('flood reforms large, then contracts toward the orb', (
    tester,
  ) async {
    const viewport = Size(393, 852);
    await _setSurfaceSize(tester, viewport);
    final reformMidpoint =
        SplashTimeline.diagonalFloodEnd +
        (SplashTimeline.largeTileReformMilliseconds ~/ 2);
    final contractionEarly =
        SplashTimeline.largeTileReformEnd +
        (SplashTimeline.tileContractionMilliseconds ~/ 4);
    final contractionLate =
        SplashTimeline.largeTileReformEnd +
        ((SplashTimeline.tileContractionMilliseconds * 3) ~/ 4);

    await tester.pumpWidget(
      _glowingTileHarness(
        SplashTimeline.timelineValueAtMilliseconds(reformMidpoint),
      ),
    );
    final reformedTileSize = tester.getSize(
      find.byKey(const ValueKey('splash-transition-large-tile')),
    );
    final normalTileSize =
        viewport.shortestSide *
        0.30 *
        SplashTimeline.stageConfigurations.last.tileScale;
    expect(reformedTileSize.width, greaterThan(normalTileSize * 3));

    await tester.pumpWidget(
      _glowingTileHarness(
        SplashTimeline.timelineValueAtMilliseconds(contractionEarly),
      ),
    );
    final earlySize = tester.getSize(
      find.byKey(const ValueKey('splash-transition-large-tile')),
    );

    await tester.pumpWidget(
      _glowingTileHarness(
        SplashTimeline.timelineValueAtMilliseconds(contractionLate),
      ),
    );
    final lateSize = tester.getSize(
      find.byKey(const ValueKey('splash-transition-large-tile')),
    );
    expect(lateSize.width, lessThan(earlySize.width));
  });

  testWidgets('transition completes on the orb before wordmark exposure', (
    tester,
  ) async {
    final completionValue = SplashTimeline.timelineValueAtMilliseconds(
      SplashTimeline.tileToOrbEnd,
    );
    await tester.pumpWidget(_transitionCompletionHarness(completionValue));

    final finalBrushOpacity = tester.widget<Opacity>(
      find.byKey(const ValueKey('splash-brush-opacity-5')),
    );
    final wordmarkReveal = tester.widget<Align>(
      find.byKey(const ValueKey('splash-wordmark-reveal')),
    );

    expect(finalBrushOpacity.opacity, 0);
    expect(find.byKey(const ValueKey('splash-orb')), findsOneWidget);
    expect(wordmarkReveal.widthFactor, 0);
  });

  for (var index = 0; index < SplashAssets.brushes.length; index++) {
    testWidgets(
      'brush ${(index + 1).toString().padLeft(2, '0')} is visible at its stage midpoint',
      (tester) async {
        final timelineValue = SplashTimeline.timelineValueAtMilliseconds(
          SplashTimeline.brushStageMidpointMilliseconds(index),
        );
        await tester.pumpWidget(_brushStageHarness(timelineValue));
        await tester.pump();

        final brushOpacity = tester.widget<Opacity>(
          find.byKey(ValueKey('splash-brush-opacity-$index')),
        );
        expect(
          find.byKey(ValueKey(SplashAssets.brushes[index])),
          findsOneWidget,
        );
        expect(brushOpacity.opacity, greaterThanOrEqualTo(0.95));

        for (
          var otherIndex = 0;
          otherIndex < SplashAssets.brushes.length;
          otherIndex++
        ) {
          if (otherIndex == index) {
            continue;
          }
          final otherOpacity = tester.widget<Opacity>(
            find.byKey(ValueKey('splash-brush-opacity-$otherIndex')),
          );
          expect(otherOpacity.opacity, lessThanOrEqualTo(0.05));
        }
      },
    );
  }

  testWidgets('splash assets are registered and render without exceptions', (
    tester,
  ) async {
    for (final asset in SplashAssets.all) {
      final data = await rootBundle.load(asset);
      expect(data.lengthInBytes, greaterThan(0), reason: asset);
    }

    await tester.pumpWidget(_splashHarness());
    await tester.pump();
    await tester.pump(
      const Duration(milliseconds: SplashTimeline.brushStart + 200),
    );

    for (final asset in SplashAssets.all) {
      expect(find.byKey(ValueKey(asset)), findsOneWidget);
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('brush sequence begins with splash_brush_01', (tester) async {
    await tester.pumpWidget(_splashHarness());
    await tester.pump();
    await tester.pump(
      const Duration(milliseconds: SplashTimeline.brushStart + 200),
    );

    final firstBrushOpacity = tester.widget<Opacity>(
      find.byKey(const ValueKey('splash-brush-opacity-0')),
    );
    final secondBrushOpacity = tester.widget<Opacity>(
      find.byKey(const ValueKey('splash-brush-opacity-1')),
    );

    expect(firstBrushOpacity.opacity, 1);
    expect(secondBrushOpacity.opacity, 0);
  });

  testWidgets('animation reaches the TOBY TV wordmark phase', (tester) async {
    await tester.pumpWidget(_splashHarness());
    await tester.pump();
    await tester.pump(
      const Duration(milliseconds: SplashTimeline.tileToOrbEnd + 300),
    );

    final wordmarkOpacity = tester.widget<Opacity>(
      find.byKey(const ValueKey('splash-wordmark-opacity')),
    );

    expect(find.byKey(const ValueKey('splash-wordmark')), findsOneWidget);
    expect(wordmarkOpacity.opacity, greaterThan(0));
    expect(tester.takeException(), isNull);
  });

  testWidgets('wordmark reveals, holds, and retracts through the orb', (
    tester,
  ) async {
    final revealStart = SplashTimeline.tileToOrbEnd;
    final revealMidpoint =
        revealStart + (SplashTimeline.wordmarkRevealMilliseconds ~/ 2);
    final revealEnd = SplashTimeline.wordmarkRevealEnd;
    final holdMidpoint =
        revealEnd + (SplashTimeline.wordmarkHoldMilliseconds ~/ 2);
    final retractMidpoint =
        SplashTimeline.wordmarkHoldEnd +
        (SplashTimeline.wordmarkRetractMilliseconds ~/ 2);
    final retractEnd = SplashTimeline.wordmarkRetractEnd;
    final checkpoints = <(int, double)>[
      (revealStart, 0),
      (revealMidpoint, 0.5),
      (revealEnd, 1),
      (holdMidpoint, 1),
      (retractMidpoint, 0.5),
      (retractEnd, 0),
    ];

    for (final (milliseconds, expectedFactor) in checkpoints) {
      await tester.pumpWidget(
        _wordmarkHarness(
          SplashTimeline.timelineValueAtMilliseconds(milliseconds),
        ),
      );
      final reveal = tester.widget<Align>(
        find.byKey(const ValueKey('splash-wordmark-reveal')),
      );

      expect(reveal.widthFactor, closeTo(expectedFactor, 0.03));
      expect(find.byKey(const ValueKey('splash-orb')), findsOneWidget);
    }

    expect(find.byType(ClipRect), findsOneWidget);
  });

  testWidgets('expanded logo group is centred with a larger wordmark', (
    tester,
  ) async {
    const viewport = Size(393, 852);
    await _setSurfaceSize(tester, viewport);
    final holdMidpoint =
        SplashTimeline.wordmarkRevealEnd +
        (SplashTimeline.wordmarkHoldMilliseconds ~/ 2);

    await tester.pumpWidget(
      _wordmarkHarness(
        SplashTimeline.timelineValueAtMilliseconds(holdMidpoint),
      ),
    );

    final groupRect = tester.getRect(
      find.byKey(const ValueKey('splash-logo-group')),
    );
    final wordmarkSize = tester.getSize(
      find.byKey(const ValueKey('splash-wordmark')),
    );
    final expectedGroupCenterY =
        (viewport.height / 2) +
        (SplashWordmarkLayout.logoGroupAlignment.y *
            (viewport.height - groupRect.height) /
            2);
    const previousRenderedWordmarkWidth = 45.2736 * (345 / 181);

    expect(groupRect.center.dx, closeTo(viewport.width / 2, 0.5));
    expect(groupRect.center.dy, closeTo(expectedGroupCenterY, 0.5));
    expect(wordmarkSize.width, inInclusiveRange(112, 128));
    expect(
      wordmarkSize.width,
      greaterThan(previousRenderedWordmarkWidth * 1.45),
    );
  });

  testWidgets('splash navigates to foundation after completion', (
    tester,
  ) async {
    await tester.pumpWidget(const ProviderScope(child: TobyTvApp()));
    await tester.pump();
    await tester.pump(
      SplashTimeline.totalDuration + const Duration(milliseconds: 1),
    );
    await tester.pumpAndSettle();

    expect(find.byType(FoundationScreen), findsOneWidget);
    expect(find.byType(SplashScreen), findsNothing);
  });

  testWidgets('completion callback runs only once', (tester) async {
    var completionCount = 0;
    await tester.pumpWidget(
      _splashHarness(onCompleted: () => completionCount++),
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
    var completionCount = 0;
    await tester.pumpWidget(
      _splashHarness(reducedMotion: true, onCompleted: () => completionCount++),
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
    await _setSurfaceSize(tester, const Size(393, 852));
    await tester.pumpWidget(_splashHarness());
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
    await _setSurfaceSize(tester, const Size(1200, 700));
    await tester.pumpWidget(_splashHarness());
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

Widget _splashHarness({VoidCallback? onCompleted, bool reducedMotion = false}) {
  return MaterialApp(
    home: MediaQuery(
      data: MediaQueryData(disableAnimations: reducedMotion),
      child: SplashScreen(onCompleted: onCompleted ?? () {}),
    ),
  );
}

Widget _brushStageHarness(double timelineValue) {
  return MaterialApp(
    home: Scaffold(
      backgroundColor: Colors.black,
      body: LayoutBuilder(
        builder: (context, constraints) {
          final viewport = Size(constraints.maxWidth, constraints.maxHeight);
          return Stack(
            fit: StackFit.expand,
            children: [
              SplashBrushSequence(
                timelineValue: timelineValue,
                viewport: viewport,
              ),
            ],
          );
        },
      ),
    ),
  );
}

Widget _glowingTileHarness(double timelineValue) {
  return MaterialApp(
    home: Scaffold(
      backgroundColor: Colors.black,
      body: LayoutBuilder(
        builder: (context, constraints) {
          final viewport = Size(constraints.maxWidth, constraints.maxHeight);
          return Stack(
            fit: StackFit.expand,
            clipBehavior: Clip.none,
            children: [
              SplashGlowingTile(
                timelineValue: timelineValue,
                viewport: viewport,
              ),
            ],
          );
        },
      ),
    ),
  );
}

Widget _wordmarkHarness(double timelineValue) {
  return MaterialApp(
    home: Scaffold(
      backgroundColor: Colors.black,
      body: LayoutBuilder(
        builder: (context, constraints) {
          final viewport = Size(constraints.maxWidth, constraints.maxHeight);
          return Stack(
            fit: StackFit.expand,
            children: [
              SplashWordmark(timelineValue: timelineValue, viewport: viewport),
            ],
          );
        },
      ),
    ),
  );
}

Widget _transitionCompletionHarness(double timelineValue) {
  return MaterialApp(
    home: Scaffold(
      backgroundColor: Colors.black,
      body: LayoutBuilder(
        builder: (context, constraints) {
          final viewport = Size(constraints.maxWidth, constraints.maxHeight);
          return Stack(
            fit: StackFit.expand,
            clipBehavior: Clip.none,
            children: [
              SplashGlowingTile(
                timelineValue: timelineValue,
                viewport: viewport,
              ),
              SplashBrushSequence(
                timelineValue: timelineValue,
                viewport: viewport,
              ),
              SplashWordmark(timelineValue: timelineValue, viewport: viewport),
            ],
          );
        },
      ),
    ),
  );
}

Future<void> _setSurfaceSize(WidgetTester tester, Size size) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
}
