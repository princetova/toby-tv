import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toby_tv/features/admin/application/admin_controller.dart';
import 'package:toby_tv/features/auth/application/auth_controller.dart';
import 'package:toby_tv/features/auth/domain/auth_models.dart';
import 'package:toby_tv/features/profile/presentation/more_sheet.dart';

AuthState signedIn(String id) => AuthState.authenticated(
  AuthUser(id: id, displayName: 'Viewer', email: 'fixture@example.test'),
  firebaseUid: 'fixture-$id',
);

class Session extends AuthController {
  @override
  Future<AuthState> build() async => signedIn('a');
  void set(AuthState value) => state = AsyncData(value);
}

void main() {
  testWidgets(
    'verified capability appears on first drawer frame during background revalidation',
    (tester) async {
      final second = Completer<bool>();
      var calls = 0;
      final container = ProviderContainer(
        overrides: [
          authControllerProvider.overrideWith(Session.new),
          adminCapabilityLookupProvider.overrideWithValue(
            () async => ++calls == 1 ? true : second.future,
          ),
        ],
      );
      addTearDown(container.dispose);
      await container.read(authControllerProvider.future);
      await container.read(adminAccessProvider.notifier).revalidate();
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: Scaffold(body: MoreSheet(resolveAdminAccess: true)),
          ),
        ),
      );
      expect(find.text('Admin'), findsOneWidget);
      await tester.pump();
      expect(calls, 2);
      expect(find.text('Admin'), findsOneWidget);
      second.complete(false);
      await tester.pumpAndSettle();
      expect(find.text('Admin'), findsNothing);
    },
  );
  test(
    'sign-out and account switch immediately clear confirmed capability; stale check cannot grant B',
    () async {
      final delayed = Completer<bool>();
      var calls = 0;
      final container = ProviderContainer(
        overrides: [
          authControllerProvider.overrideWith(Session.new),
          adminCapabilityLookupProvider.overrideWithValue(
            () async => ++calls == 1 ? true : delayed.future,
          ),
        ],
      );
      addTearDown(container.dispose);
      container.listen(adminAccessProvider, (_, _) {});
      await container.read(authControllerProvider.future);
      final controller = container.read(adminAccessProvider.notifier);
      await controller.revalidate();
      expect(container.read(adminAccessProvider), true);
      final pending = controller.revalidate();
      (container.read(authControllerProvider.notifier) as Session).set(
        const AuthState.unauthenticated(),
      );
      expect(container.read(adminAccessProvider), false);
      (container.read(authControllerProvider.notifier) as Session).set(
        signedIn('b'),
      );
      expect(container.read(adminAccessProvider), false);
      delayed.complete(true);
      await pending;
      expect(container.read(adminAccessProvider), false);
    },
  );
  test(
    'concurrent checks deduplicate; network failure preserves confirmed hint, 403 revokes',
    () async {
      final pending = Completer<bool>();
      var calls = 0;
      Future<bool> Function() lookup = () {
        calls++;
        return pending.future;
      };
      final container = ProviderContainer(
        overrides: [
          authControllerProvider.overrideWith(Session.new),
          adminCapabilityLookupProvider.overrideWithValue(() => lookup()),
        ],
      );
      addTearDown(container.dispose);
      await container.read(authControllerProvider.future);
      final controller = container.read(adminAccessProvider.notifier);
      final a = controller.revalidate(), b = controller.revalidate();
      expect(calls, 1);
      pending.complete(true);
      await Future.wait([a, b]);
      lookup = () async => throw const AuthApiException(
        code: 'NETWORK_ERROR',
        message: 'Offline',
      );
      await controller.revalidate();
      expect(container.read(adminAccessProvider), true);
      lookup = () async => throw const AuthApiException(
        code: 'FORBIDDEN',
        message: 'Forbidden',
        statusCode: 403,
      );
      await controller.revalidate();
      expect(container.read(adminAccessProvider), false);
    },
  );
}
