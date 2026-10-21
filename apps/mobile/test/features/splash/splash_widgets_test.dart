import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toby_tv/design_system/tokens/app_colors.dart';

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
  });
}
