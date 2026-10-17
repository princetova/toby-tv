import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toby_tv/app/theme/app_theme.dart';
import 'package:toby_tv/features/profile/presentation/toby_bottom_navigation.dart';

void main() {
  testWidgets(
    'desktop navigation exposes catalogue links without a second rail',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1200, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      var selected = -1;
      var movies = 0;
      var series = 0;

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark,
          home: Scaffold(
            body: TobyDesktopNavigation(
              currentIndex: 0,
              onSelected: (index) => selected = index,
              onBrowseMovies: () => movies++,
              onBrowseSeries: () => series++,
            ),
          ),
        ),
      );

      for (final label in ['Home', 'Movies', 'Series', 'My List', 'Search']) {
        expect(find.text(label), findsOneWidget);
      }
      await tester.tap(find.text('Movies'));
      await tester.tap(find.text('Series'));
      await tester.tap(find.text('My List'));
      expect(movies, 1);
      expect(series, 1);
      expect(selected, 2);
    },
  );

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
