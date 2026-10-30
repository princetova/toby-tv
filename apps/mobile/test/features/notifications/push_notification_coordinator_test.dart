import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toby_tv/features/auth/application/auth_controller.dart';
import 'package:toby_tv/features/auth/domain/auth_models.dart';
import 'package:toby_tv/features/notifications/application/push_notification_coordinator.dart';
import 'package:toby_tv/features/notifications/data/push_device_repository.dart';
import 'package:toby_tv/features/notifications/data/push_notification_gateway.dart';

void main() {
  test(
    'authenticated online session requests permission and registers FCM',
    () async {
      final gateway = _PushGateway();
      final repository = _PushRepository();
      final container = _container(gateway, repository);
      addTearDown(container.dispose);
      await container.read(authControllerProvider.future);

      await expectLater(
        container.read(pushNotificationManagerProvider).enableCurrentSession(),
        completion(true),
      );

      expect(gateway.permissionRequests, 1);
      expect(repository.registered, ['device-token']);
    },
  );

  test('denied permission never registers a device token', () async {
    final gateway = _PushGateway(permission: PushPermissionState.denied);
    final repository = _PushRepository();
    final container = _container(gateway, repository);
    addTearDown(container.dispose);
    await container.read(authControllerProvider.future);

    await expectLater(
      container.read(pushNotificationManagerProvider).enableCurrentSession(),
      completion(false),
    );

    expect(repository.registered, isEmpty);
  });

  test('offline session does not register push delivery', () async {
    final gateway = _PushGateway();
    final repository = _PushRepository();
    final container = _container(
      gateway,
      repository,
      state: const AuthState.authenticated(
        _user,
        firebaseUid: 'firebase-a',
        isOffline: true,
      ),
    );
    addTearDown(container.dispose);
    await container.read(authControllerProvider.future);

    await expectLater(
      container.read(pushNotificationManagerProvider).enableCurrentSession(),
      completion(false),
    );

    expect(gateway.permissionRequests, 0);
    expect(repository.registered, isEmpty);
  });

  test(
    'sign-out cleanup unregisters then revokes the local FCM token',
    () async {
      final gateway = _PushGateway();
      final repository = _PushRepository();
      final container = _container(gateway, repository);
      addTearDown(container.dispose);
      await container.read(authControllerProvider.future);

      await container
          .read(pushNotificationManagerProvider)
          .disableCurrentDevice();

      expect(repository.unregistered, ['device-token']);
      expect(gateway.deleteCalls, 1);
    },
  );

  test('notification open requests are consumed once', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final controller = container.read(pushOpenRequestProvider.notifier);

    controller.request(
      const PushOpenMessage(
        notificationId: 'notification-one',
        type: 'MESSAGE_RECEIVED',
      ),
    );
    final request = container.read(pushOpenRequestProvider)!;
    expect(request.notificationId, 'notification-one');
    controller.consume(request.sequence);
    expect(container.read(pushOpenRequestProvider), isNull);
  });
}

const _user = AuthUser(
  id: 'account-a',
  displayName: 'Account A',
  email: 'account-a@example.invalid',
);

ProviderContainer _container(
  _PushGateway gateway,
  _PushRepository repository, {
  AuthState state = const AuthState.authenticated(
    _user,
    firebaseUid: 'firebase-a',
  ),
}) => ProviderContainer(
  overrides: [
    authControllerProvider.overrideWith(() => _AuthController(state)),
    pushNotificationGatewayProvider.overrideWithValue(gateway),
    pushDeviceRepositoryProvider.overrideWithValue(repository),
  ],
);

class _AuthController extends AuthController {
  _AuthController(this.initialState);

  final AuthState initialState;

  @override
  Future<AuthState> build() async => initialState;
}

class _PushGateway implements PushNotificationGateway {
  _PushGateway({this.permission = PushPermissionState.granted});

  final PushPermissionState permission;
  final _tokenRefreshes = StreamController<String>.broadcast();
  final _opened = StreamController<PushOpenMessage>.broadcast();
  var permissionRequests = 0;
  var deleteCalls = 0;

  @override
  bool get supported => true;

  @override
  Stream<PushOpenMessage> get openedMessages => _opened.stream;

  @override
  Stream<String> get tokenRefreshes => _tokenRefreshes.stream;

  @override
  Future<void> deleteToken() async => deleteCalls++;

  @override
  Future<String?> getToken() async => 'device-token';

  @override
  Future<PushOpenMessage?> initialOpenMessage() async => null;

  @override
  Future<PushPermissionState> requestPermission() async {
    permissionRequests++;
    return permission;
  }
}

class _PushRepository implements PushDeviceRepository {
  final registered = <String>[];
  final unregistered = <String>[];

  @override
  Future<void> register(String token) async => registered.add(token);

  @override
  Future<void> unregister(String token) async => unregistered.add(token);
}
