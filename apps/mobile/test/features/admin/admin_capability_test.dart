import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toby_tv/features/admin/application/admin_controller.dart';
import 'package:toby_tv/features/auth/application/auth_controller.dart';
import 'package:toby_tv/features/auth/domain/auth_models.dart';
import 'package:toby_tv/features/messaging/application/message_controller.dart';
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
    'verified capability is reused on the first drawer frame for the session',
    (tester) async {
      var calls = 0;
      final container = ProviderContainer(
        overrides: [
          authControllerProvider.overrideWith(Session.new),
          messagingOwnerProvider.overrideWithValue(null),
          adminCapabilityLookupProvider.overrideWithValue(() async {
            calls++;
            return true;
          }),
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
      await tester.pumpAndSettle();
      expect(calls, 1);
      expect(find.text('Admin'), findsOneWidget);
    },
  );
  test(
    'account switch clears capability and a stale check cannot grant the next identity',
    () async {
      final delayed = Completer<bool>();
      var calls = 0;
      final container = ProviderContainer(
        overrides: [
          authControllerProvider.overrideWith(Session.new),
          adminCapabilityLookupProvider.overrideWithValue(() async {
            calls++;
            return calls == 1 ? true : delayed.future;
          }),
        ],
      );
      addTearDown(container.dispose);
      container.listen(adminAccessProvider, (_, _) {});
      await container.read(authControllerProvider.future);
      final controller = container.read(adminAccessProvider.notifier);
      await controller.revalidate();
      expect(container.read(adminAccessProvider), true);
      (container.read(authControllerProvider.notifier) as Session).set(
        signedIn('b'),
      );
      expect(container.read(adminAccessProvider), false);
      final pending = controller.revalidate();
      expect(calls, 2);
      (container.read(authControllerProvider.notifier) as Session).set(
        signedIn('c'),
      );
      expect(container.read(adminAccessProvider), false);
      delayed.complete(true);
      await pending;
      expect(container.read(adminAccessProvider), false);
    },
  );
  test(
    'concurrent transient failure is not cached and a later check retries',
    () async {
      var calls = 0;
      final container = ProviderContainer(
        overrides: [
          authControllerProvider.overrideWith(Session.new),
          adminCapabilityLookupProvider.overrideWithValue(() async {
            calls++;
            if (calls == 1) {
              throw const AuthApiException(
                code: 'NETWORK_ERROR',
                message: 'Offline',
              );
            }
            return true;
          }),
        ],
      );
      addTearDown(container.dispose);
      await container.read(authControllerProvider.future);
      final controller = container.read(adminAccessProvider.notifier);
      final a = controller.revalidate(), b = controller.revalidate();
      expect(calls, 1);
      await Future.wait([a, b]);
      expect(container.read(adminAccessProvider), false);
      await controller.revalidate();
      expect(calls, 2);
      expect(container.read(adminAccessProvider), true);
      await controller.revalidate();
      expect(calls, 2);
    },
  );
  test(
    'authoritative forbidden result is cached for the authenticated session',
    () async {
      var calls = 0;
      final container = ProviderContainer(
        overrides: [
          authControllerProvider.overrideWith(Session.new),
          adminCapabilityLookupProvider.overrideWithValue(() async {
            calls++;
            throw const AuthApiException(
              code: 'FORBIDDEN',
              message: 'Forbidden',
              statusCode: 403,
            );
          }),
        ],
      );
      addTearDown(container.dispose);
      await container.read(authControllerProvider.future);
      final controller = container.read(adminAccessProvider.notifier);
      await controller.revalidate();
      await controller.revalidate();
      expect(calls, 1);
      expect(container.read(adminAccessProvider), false);
    },
  );
}
