import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toby_tv/app/theme/app_theme.dart';
import 'package:toby_tv/features/profile/presentation/toby_bottom_navigation.dart';

void main() {
  testWidgets('bottom navigation is a clipped translucent glass surface', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: Scaffold(
          extendBody: true,
          body: const ColoredBox(color: Colors.red),
          bottomNavigationBar: TobyBottomNavigation(
            currentIndex: 0,
            onSelected: (_) {},
          ),
        ),
      ),
    );

    final blurFinder = find.byKey(
      const ValueKey('toby-bottom-navigation-blur'),
    );
    expect(blurFinder, findsOneWidget);
    expect(
      tester.widget<BackdropFilter>(blurFinder).filter,
      isA<ui.ImageFilter>(),
    );

    final glass = tester.widget<ColoredBox>(
      find.descendant(of: blurFinder, matching: find.byType(ColoredBox)).first,
    );
    expect(glass.color.a, lessThan(1));
  });
}
