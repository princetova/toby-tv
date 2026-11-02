import 'dart:async';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/navigation/app_router.dart';
import '../../auth/application/auth_controller.dart';
import '../../auth/domain/auth_models.dart';
import '../data/push_device_repository.dart';
import '../data/push_notification_gateway.dart';

final pushNotificationGatewayProvider = Provider<PushNotificationGateway>(
  (ref) => Firebase.apps.isEmpty
      ? const DisabledPushNotificationGateway()
      : FirebasePushNotificationGateway(FirebaseMessaging.instance),
);

final pushDeviceRepositoryProvider = Provider<PushDeviceRepository>(
  (ref) => HttpPushDeviceRepository(
    ref.watch(authApiClientProvider),
    ref.watch(firebaseAuthGatewayProvider),
  ),
);

final pushNotificationManagerProvider = Provider<PushNotificationManager>(
  (ref) => PushNotificationManager(
    ref,
    ref.watch(pushNotificationGatewayProvider),
    ref.watch(pushDeviceRepositoryProvider),
  ),
);

class PushNotificationManager {
  const PushNotificationManager(this._ref, this._gateway, this._repository);

  final Ref _ref;
  final PushNotificationGateway _gateway;
  final PushDeviceRepository _repository;

  Future<bool> enableCurrentSession() async {
    final auth = _ref.read(authControllerProvider).value;
    if (!_eligible(auth) || !_gateway.supported) return false;
    final permission = await _gateway.requestPermission();
    if (permission != PushPermissionState.granted) return false;
    final token = await _gateway.getToken();
    if (token == null || token.isEmpty) return false;
    await _repository.register(token);
    return true;
  }

  Future<void> registerRefreshedToken(String token) async {
    final auth = _ref.read(authControllerProvider).value;
    if (!_eligible(auth) || token.isEmpty) return;
    await _repository.register(token);
  }

  Future<void> disableCurrentDevice() async {
    if (!_gateway.supported) return;
    final token = await _gateway.getToken();
    if (token == null || token.isEmpty) {
      await _gateway.deleteToken();
      return;
    }
    try {
      await _repository.unregister(token);
    } finally {
      await _gateway.deleteToken();
    }
  }

  bool _eligible(AuthState? auth) =>
      auth != null && auth.isAuthenticated && !auth.isOffline;
}

class PushOpenRequest {
  const PushOpenRequest({
    required this.sequence,
    required this.notificationId,
    required this.type,
  });

  final int sequence;
  final String notificationId;
  final String type;
}

final pushOpenRequestProvider =
    NotifierProvider<PushOpenRequestController, PushOpenRequest?>(
      PushOpenRequestController.new,
    );

class PushOpenRequestController extends Notifier<PushOpenRequest?> {
  var _sequence = 0;

  @override
  PushOpenRequest? build() => null;

  void request(PushOpenMessage message) {
    state = PushOpenRequest(
      sequence: ++_sequence,
      notificationId: message.notificationId,
      type: message.type,
    );
  }

  void consume(int sequence) {
    if (state?.sequence == sequence) state = null;
  }
}

class PushNotificationCoordinator extends ConsumerStatefulWidget {
  const PushNotificationCoordinator({required this.child, super.key});

  final Widget child;

  @override
  ConsumerState<PushNotificationCoordinator> createState() =>
      _PushNotificationCoordinatorState();
}

class _PushNotificationCoordinatorState
    extends ConsumerState<PushNotificationCoordinator> {
  StreamSubscription<String>? _tokenSubscription;
  StreamSubscription<PushOpenMessage>? _openSubscription;
  ProviderSubscription<AsyncValue<AuthState>>? _authSubscription;
  bool _enabledForAuthenticatedSession = false;
  bool _disabling = false;

  @override
  void initState() {
    super.initState();
    final gateway = ref.read(pushNotificationGatewayProvider);
    if (!gateway.supported) return;
    _authSubscription = ref.listenManual<AsyncValue<AuthState>>(
      authControllerProvider,
      _authChanged,
      fireImmediately: true,
    );
    _tokenSubscription = gateway.tokenRefreshes.listen((token) {
      unawaited(
        ref
            .read(pushNotificationManagerProvider)
            .registerRefreshedToken(token)
            .catchError((_) {}),
      );
    });
    _openSubscription = gateway.openedMessages.listen(_open);
    unawaited(_readInitialOpen(gateway));
  }

  @override
  void dispose() {
    _authSubscription?.close();
    unawaited(_tokenSubscription?.cancel());
    unawaited(_openSubscription?.cancel());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;

  void _authChanged(
    AsyncValue<AuthState>? previous,
    AsyncValue<AuthState> next,
  ) {
    final auth = next.value;
    final eligible = auth != null && auth.isAuthenticated && !auth.isOffline;
    if (eligible && !_enabledForAuthenticatedSession) {
      _enabledForAuthenticatedSession = true;
      unawaited(
        ref
            .read(pushNotificationManagerProvider)
            .enableCurrentSession()
            .catchError((_) => false),
      );
    } else if (!eligible && _enabledForAuthenticatedSession && !_disabling) {
      _enabledForAuthenticatedSession = false;
      _disabling = true;
      unawaited(
        ref
            .read(pushNotificationManagerProvider)
            .disableCurrentDevice()
            .catchError((_) {})
            .whenComplete(() => _disabling = false),
      );
    }
  }

  Future<void> _readInitialOpen(PushNotificationGateway gateway) async {
    try {
      final message = await gateway.initialOpenMessage();
      if (message != null && mounted) _open(message);
    } catch (_) {
      // Push navigation is fail-open; normal startup must always continue.
    }
  }

  void _open(PushOpenMessage message) {
    if (!mounted) return;
    ref.read(pushOpenRequestProvider.notifier).request(message);
    ref.read(appRouterProvider).goNamed(AppRoutes.foundationName);
  }
}
