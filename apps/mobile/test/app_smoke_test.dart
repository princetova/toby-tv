import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toby_tv/app/app.dart';

void main() {
  testWidgets('shows the temporary development foundation screen', (
    tester,
  ) async {
    await tester.pumpWidget(const ProviderScope(child: TobyTvApp()));
    await tester.pumpAndSettle();

    expect(find.text('TOBY TV'), findsOneWidget);
    expect(find.text('Version 0.1.0 Foundation'), findsOneWidget);
    expect(find.text('Development foundation screen'), findsOneWidget);
    expect(
      find.text(
        'The design system and real TOBY TV screens will be introduced '
        'in the next milestone.',
      ),
      findsOneWidget,
    );
  });
}
