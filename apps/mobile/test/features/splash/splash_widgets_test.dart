import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toby_tv/design_system/tokens/app_colors.dart';
import 'package:toby_tv/features/splash/presentation/widgets/splash_luminous_shape.dart';
import 'package:toby_tv/features/splash/presentation/widgets/splash_wordmark.dart';
import 'package:toby_tv/features/splash/splash_assets.dart';
import 'package:toby_tv/features/splash/splash_timeline.dart';

import 'splash_test_harness.dart';

void main() {
  testWidgets('splash owns a dark Android navigation system area', (
    tester,
  ) async {
    await tester.pumpWidget(splashHarness());
    await tester.pump();

    final region = tester.widget<AnnotatedRegion<SystemUiOverlayStyle>>(
      find
          .ancestor(
            of: find.byKey(const ValueKey('splash-screen')),
            matching: find.byType(AnnotatedRegion<SystemUiOverlayStyle>),
          )
          .first,
    );
    expect(region.value.systemNavigationBarColor, AppColors.splashBackground);
    expect(
      region.value.systemNavigationBarDividerColor,
      AppColors.splashBackground,
    );
    expect(region.value.systemNavigationBarIconBrightness, Brightness.light);
    expect(region.value.systemNavigationBarContrastEnforced, isFalse);
    expect(find.byKey(const ValueKey('splash-screen')), findsOneWidget);
  });

  testWidgets('orb has a radial dark-to-blue surface and layered glow', (
    tester,
  ) async {
    final holdMidpoint =
        SplashTimeline.wordmarkRevealEnd +
        (SplashTimeline.wordmarkHoldMilliseconds ~/ 2);
    await tester.pumpWidget(
      wordmarkHarness(SplashTimeline.timelineValueAtMilliseconds(holdMidpoint)),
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
      glowingTileHarness(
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
    await tester.pumpWidget(splashHarness());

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
    await setSurfaceSize(tester, viewport);
    final peakFloodMilliseconds =
        SplashTimeline.brushExpansionEnd +
        ((SplashTimeline.diagonalFloodMilliseconds * 3) ~/ 4);

    await tester.pumpWidget(
      glowingTileHarness(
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
    await setSurfaceSize(tester, viewport);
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
      glowingTileHarness(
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
      glowingTileHarness(
        SplashTimeline.timelineValueAtMilliseconds(contractionEarly),
      ),
    );
    final earlySize = tester.getSize(
      find.byKey(const ValueKey('splash-transition-large-tile')),
    );

    await tester.pumpWidget(
      glowingTileHarness(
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
    await tester.pumpWidget(transitionCompletionHarness(completionValue));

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
        await tester.pumpWidget(brushStageHarness(timelineValue));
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

    await tester.pumpWidget(splashHarness());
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
    await tester.pumpWidget(splashHarness());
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
    await tester.pumpWidget(splashHarness());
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
        wordmarkHarness(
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
    await setSurfaceSize(tester, viewport);
    final holdMidpoint =
        SplashTimeline.wordmarkRevealEnd +
        (SplashTimeline.wordmarkHoldMilliseconds ~/ 2);

    await tester.pumpWidget(
      wordmarkHarness(SplashTimeline.timelineValueAtMilliseconds(holdMidpoint)),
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

  testWidgets('final diamond starts on the right and fully covers the screen', (
    tester,
  ) async {
    const viewport = Size(393, 852);
    await setSurfaceSize(tester, viewport);

    Rect paintedDiamondBounds() {
      final diamond = tester.renderObject<RenderBox>(
        find.byKey(const ValueKey('splash-diamond')),
      );
      return MatrixUtils.transformRect(
        diamond.getTransformTo(null),
        Offset.zero & diamond.size,
      );
    }

    await tester.pumpWidget(
      diamondHarness(
        SplashTimeline.timelineValueAtMilliseconds(SplashTimeline.orbHoldEnd),
      ),
    );
    final startBounds = paintedDiamondBounds();
    final diamond = tester.widget<SplashLuminousShape>(
      find.byKey(const ValueKey('splash-diamond')),
    );

    expect(diamond.surface, SplashLuminousSurface.diamond);
    expect(startBounds.center.dx, greaterThan(viewport.width / 2));
    expect(startBounds.center.dy, closeTo(viewport.height / 2, 0.5));

    await tester.pumpWidget(
      diamondHarness(
        SplashTimeline.timelineValueAtMilliseconds(
          SplashTimeline.orbHoldEnd +
              (SplashTimeline.diamondRevealMilliseconds ~/ 2),
        ),
      ),
    );
    final midpointBounds = paintedDiamondBounds();

    expect(midpointBounds.width, greaterThan(startBounds.width));
    expect(midpointBounds.center.dx, lessThan(startBounds.center.dx));

    await tester.pumpWidget(
      diamondHarness(
        SplashTimeline.timelineValueAtMilliseconds(
          SplashTimeline.totalMilliseconds,
        ),
      ),
    );
    final finalBounds = paintedDiamondBounds();

    expect(finalBounds.left, lessThanOrEqualTo(0));
    expect(finalBounds.top, lessThanOrEqualTo(0));
    expect(finalBounds.right, greaterThanOrEqualTo(viewport.width));
    expect(finalBounds.bottom, greaterThanOrEqualTo(viewport.height));
  });
}
