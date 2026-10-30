import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

enum PushPermissionState { granted, denied }

class PushOpenMessage {
  const PushOpenMessage({required this.notificationId, required this.type});

  factory PushOpenMessage.fromRemoteMessage(RemoteMessage message) =>
      PushOpenMessage(
        notificationId:
            message.data['notificationId'] ?? message.messageId ?? '',
        type: message.data['type'] ?? '',
      );

  final String notificationId;
  final String type;
}

abstract interface class PushNotificationGateway {
  bool get supported;
  Stream<String> get tokenRefreshes;
  Stream<PushOpenMessage> get openedMessages;
  Future<PushOpenMessage?> initialOpenMessage();
  Future<PushPermissionState> requestPermission();
  Future<String?> getToken();
  Future<void> deleteToken();
}

class DisabledPushNotificationGateway implements PushNotificationGateway {
  const DisabledPushNotificationGateway();

  @override
  bool get supported => false;

  @override
  Stream<PushOpenMessage> get openedMessages => const Stream.empty();

  @override
  Stream<String> get tokenRefreshes => const Stream.empty();

  @override
  Future<void> deleteToken() async {}

  @override
  Future<String?> getToken() async => null;

  @override
  Future<PushOpenMessage?> initialOpenMessage() async => null;

  @override
  Future<PushPermissionState> requestPermission() async =>
      PushPermissionState.denied;
}

class FirebasePushNotificationGateway implements PushNotificationGateway {
  FirebasePushNotificationGateway(this._messaging);

  final FirebaseMessaging _messaging;

  @override
  bool get supported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  @override
  Stream<String> get tokenRefreshes => _messaging.onTokenRefresh;

  @override
  Stream<PushOpenMessage> get openedMessages => FirebaseMessaging
      .onMessageOpenedApp
      .map(PushOpenMessage.fromRemoteMessage);

  @override
  Future<PushOpenMessage?> initialOpenMessage() async {
    final message = await _messaging.getInitialMessage();
    return message == null ? null : PushOpenMessage.fromRemoteMessage(message);
  }

  @override
  Future<PushPermissionState> requestPermission() async {
    final settings = await _messaging.requestPermission(
      alert: true,
      badge: true,
      sound: true,
      provisional: false,
    );
    return switch (settings.authorizationStatus) {
      AuthorizationStatus.authorized ||
      AuthorizationStatus.provisional => PushPermissionState.granted,
      _ => PushPermissionState.denied,
    };
  }

  @override
  Future<String?> getToken() => _messaging.getToken();

  @override
  Future<void> deleteToken() => _messaging.deleteToken();
}
