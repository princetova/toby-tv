import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toby_tv/design_system/components/buttons/toby_primary_button.dart';

void main() {
  testWidgets('primary button is full width and invokes its callback', (
    tester,
  ) async {
    var callbackCount = 0;
    await tester.pumpWidget(
      _buttonHarness(
        TobyPrimaryButton(
          label: 'Continue',
          fullWidth: true,
          onPressed: () => callbackCount++,
        ),
      ),
    );

    final size = tester.getSize(
      find.byKey(const ValueKey('toby-primary-button')),
    );
    expect(size.width, 300);
    expect(size.height, greaterThanOrEqualTo(TobyPrimaryButton.minimumHeight));

    await tester.tap(find.text('Continue'));
    expect(callbackCount, 1);
  });

  testWidgets('disabled primary button cannot invoke its callback', (
    tester,
  ) async {
    var callbackCount = 0;
    await tester.pumpWidget(
      _buttonHarness(
        TobyPrimaryButton(
          label: 'Continue',
          isEnabled: false,
          onPressed: () => callbackCount++,
        ),
      ),
    );

    await tester.tap(find.text('Continue'));
    expect(callbackCount, 0);
  });

  testWidgets('loading primary button shows progress and disables presses', (
    tester,
  ) async {
    var callbackCount = 0;
    await tester.pumpWidget(
      _buttonHarness(
        TobyPrimaryButton(
          label: 'Continue',
          isLoading: true,
          onPressed: () => callbackCount++,
        ),
      ),
    );

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.text('Continue'), findsNothing);
    await tester.tap(find.byType(FilledButton));
    expect(callbackCount, 0);
  });
}

Widget _buttonHarness(Widget child) {
  return MaterialApp(
    home: Scaffold(
      body: Center(child: SizedBox(width: 300, child: child)),
    ),
  );
}
