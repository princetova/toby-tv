import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toby_tv/app/presentation/app_error_surface.dart';

void main() {
  testWidgets('uses a branded safe surface without exposing error details', (
    tester,
  ) async {
    final details = FlutterErrorDetails(
      exception: StateError('private diagnostic detail'),
    );

    await tester.pumpWidget(
      SizedBox(
        width: 320,
        height: 568,
        child: buildTobyErrorSurface(details),
      ),
    );

    expect(find.byKey(const ValueKey('toby-error-surface')), findsOneWidget);
    expect(find.text('TOBY TV'), findsOneWidget);
    expect(find.textContaining('private diagnostic detail'), findsNothing);
  });

  testWidgets('remains layout-safe inside a very small failed subtree', (
    tester,
  ) async {
    await tester.pumpWidget(
      Center(
        child: SizedBox(
          width: 24,
          height: 12,
          child: buildTobyErrorSurface(
            FlutterErrorDetails(exception: Exception('transient failure')),
          ),
        ),
      ),
    );

    expect(tester.takeException(), isNull);
    expect(find.byKey(const ValueKey('toby-error-surface')), findsOneWidget);
  });
}
