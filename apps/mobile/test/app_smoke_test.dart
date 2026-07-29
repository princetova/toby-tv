import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toby_tv/app/app.dart';
import 'package:toby_tv/features/splash/presentation/splash_screen.dart';

void main() {
  testWidgets('application initially opens on SplashScreen', (tester) async {
    await tester.pumpWidget(const ProviderScope(child: TobyTvApp()));

    expect(find.byType(SplashScreen), findsOneWidget);
    expect(find.text('Development foundation screen'), findsNothing);
  });
}
