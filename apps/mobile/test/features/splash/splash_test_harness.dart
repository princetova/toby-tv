import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toby_tv/features/splash/presentation/splash_screen.dart';

Widget splashHarness({
  VoidCallback? onCompleted,
  bool reducedMotion = false,
  bool disableTimeline = false,
  Widget? testOnlyContent,
}) {
  return MaterialApp(
    home: MediaQuery(
      data: MediaQueryData(disableAnimations: reducedMotion),
      child: SplashScreen(
        onCompleted: onCompleted ?? () {},
        testOnlyDisableTimeline: disableTimeline,
        testOnlyContent: testOnlyContent,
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
