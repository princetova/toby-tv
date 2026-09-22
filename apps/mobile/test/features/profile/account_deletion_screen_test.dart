import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toby_tv/app/theme/app_theme.dart';
import 'package:toby_tv/features/auth/domain/auth_models.dart';
import 'package:toby_tv/features/legal/legal_urls.dart';
import 'package:toby_tv/features/profile/domain/viewing_profile.dart';
import 'package:toby_tv/features/profile/presentation/account_screen.dart';

const user = AuthUser(
  id: 'account-id',
  displayName: 'Toby Viewer',
  email: 'viewer@example.com',
);
const profile = ViewingProfile(id: 'profile-id', name: 'Toby Viewer');

void main() {
  testWidgets('account deletion requires typed destructive confirmation', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(900, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    var deletionCalls = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: AccountScreen(
          user: user,
          profile: profile,
          onSignOut: () {},
          onDeleteAccount: () async {
            deletionCalls++;
          },
        ),
      ),
    );
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('delete-account')),
      500,
    );
    await tester.tap(find.byKey(const ValueKey('delete-account')));
    await tester.pumpAndSettle();

    final confirm = find.byKey(const ValueKey('confirm-delete-account'));
    expect(tester.widget<FilledButton>(confirm).onPressed, isNull);
    await tester.enterText(
      find.byKey(const ValueKey('delete-account-confirmation')),
      'delete',
    );
    await tester.pump();
    expect(tester.widget<FilledButton>(confirm).onPressed, isNull);
    await tester.enterText(
      find.byKey(const ValueKey('delete-account-confirmation')),
      'DELETE',
    );
    await tester.pump();
    expect(tester.widget<FilledButton>(confirm).onPressed, isNotNull);
    await tester.tap(confirm);
    await tester.pumpAndSettle();

    expect(deletionCalls, 1);
  });

  test(
    'public legal resources use stable HTTPS routes without identifiers',
    () {
      for (final url in [
        TobyLegalUrls.privacy,
        TobyLegalUrls.terms,
        TobyLegalUrls.accountDeletion,
      ]) {
        expect(url.scheme, 'https');
        expect(url.host, 'toby-tv.onrender.com');
        expect(url.query, isEmpty);
        expect(url.toString(), isNot(contains('account-id')));
        expect(url.toString(), isNot(contains('profile-id')));
      }
    },
  );
}
