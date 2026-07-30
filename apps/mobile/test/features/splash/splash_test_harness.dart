import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toby_tv/features/splash/presentation/splash_screen.dart';
import 'package:toby_tv/features/splash/presentation/widgets/splash_brush_sequence.dart';
import 'package:toby_tv/features/splash/presentation/widgets/splash_diamond_reveal.dart';
import 'package:toby_tv/features/splash/presentation/widgets/splash_glowing_tile.dart';
import 'package:toby_tv/features/splash/presentation/widgets/splash_wordmark.dart';
import 'package:toby_tv/features/splash/splash_assets.dart';

Widget splashHarness({VoidCallback? onCompleted, bool reducedMotion = false}) {
  return MaterialApp(
    home: MediaQuery(
      data: MediaQueryData(disableAnimations: reducedMotion),
      child: SplashScreen(onCompleted: onCompleted ?? () {}),
    ),
  );
}

Widget brushStageHarness(double timelineValue) {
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

Widget glowingTileHarness(double timelineValue) {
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

Widget wordmarkHarness(double timelineValue) {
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

Widget diamondHarness(double timelineValue) {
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
              SplashDiamondReveal(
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

Widget transitionCompletionHarness(double timelineValue) {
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

Future<void> setSurfaceSize(WidgetTester tester, Size size) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
}

Future<void> precacheSplashAssetsForTest(WidgetTester tester) async {
  late BuildContext context;
  await tester.pumpWidget(
    MaterialApp(
      home: Builder(
        builder: (buildContext) {
          context = buildContext;
          return const SizedBox.shrink();
        },
      ),
    ),
  );
  await tester.runAsync(
    () => Future.wait<void>(
      SplashAssets.all.map(
        (asset) => precacheImage(AssetImage(asset), context),
      ),
    ),
  );
}
