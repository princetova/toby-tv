import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toby_tv/app/theme/app_theme.dart';
import 'package:toby_tv/features/profile/presentation/more_sheet.dart';

void main() {
  testWidgets('More uses one bounded glass surface with grouped actions', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: AppTheme.dark,
          home: const Scaffold(body: MoreSheet(showAdmin: true)),
        ),
      ),
    );
    await tester.pump();

    expect(
      find.byKey(const ValueKey('more-sheet-backdrop-filter')),
      findsOneWidget,
    );
    expect(find.byType(BackdropFilter), findsOneWidget);
    expect(
      find.ancestor(
        of: find.byKey(const ValueKey('more-sheet-backdrop-filter')),
        matching: find.byType(ClipRRect),
      ),
      findsOneWidget,
    );
    expect(find.text('YOUR SPACE'), findsOneWidget);
    expect(find.text('DISCOVER'), findsOneWidget);
    expect(find.text('SETTINGS & SUPPORT'), findsOneWidget);
    for (final label in [
      'Manage Profile',
      'Messages',
      'Chat Requests',
      'Blocked Viewers',
      'Admin',
      'Coming Soon',
      'App Settings',
      'Account',
      'Help',
      'Sign Out',
    ]) {
      expect(find.text(label), findsOneWidget);
    }
    final surface = tester.widget<Material>(
      find.byKey(const ValueKey('more-sheet-theme-surface')),
    );
    expect(surface.color!.computeLuminance(), lessThan(0.02));
  });

  testWidgets('More remains scroll-safe with large text on a small screen', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 560);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: AppTheme.dark,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: const TextScaler.linear(1.8)),
            child: child!,
          ),
          home: const Scaffold(body: MoreSheet(showAdmin: true)),
        ),
      ),
    );
    await tester.pump();

    expect(find.byType(SingleChildScrollView), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
