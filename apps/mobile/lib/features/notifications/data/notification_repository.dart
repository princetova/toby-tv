import '../../auth/data/auth_api_client.dart';
import '../../auth/data/firebase_auth_gateway.dart';
import '../../auth/domain/auth_models.dart';
import '../domain/notification_models.dart';

abstract interface class NotificationRepository {
  Future<NotificationPage> list({String? cursor});
  Future<int> unreadCount();
  Future<void> markRead(String id);
  Future<void> markAllRead();
  Future<void> publishAnnouncement(String title, String message);
}

class HttpNotificationRepository implements NotificationRepository {
  const HttpNotificationRepository(this._client, this._firebase);
  final AuthApiClient _client;
  final FirebaseAuthGateway _firebase;

  @override
  Future<NotificationPage> list({String? cursor}) => _authorized((token) async {
    final response = await _client.get(
      Uri(
        path: 'notifications',
        queryParameters: {'limit': '20', 'cursor': ?cursor},
      ).toString(),
      bearerToken: token,
    );
    return NotificationPage(
      items: (response['items'] as List<dynamic>? ?? const [])
          .map(
            (item) => TobyNotification.fromJson(item as Map<String, dynamic>),
          )
          .toList(growable: false),
      nextCursor: response['nextCursor'] as String?,
    );
  });

  @override
  Future<int> unreadCount() => _authorized(
    (token) async =>
        (await _client.get(
              'notifications/unread-count',
              bearerToken: token,
            ))['count']
            as int,
  );

  @override
  Future<void> markRead(String id) => _authorized((token) async {
    await _client.post(
      'notifications/${Uri.encodeComponent(id)}/read',
      const {},
      bearerToken: token,
      acceptedStatuses: const {200, 201},
    );
  });

  @override
  Future<void> markAllRead() => _authorized((token) async {
    await _client.post(
      'notifications/read-all',
      const {},
      bearerToken: token,
      acceptedStatuses: const {200, 201},
    );
  });

  @override
  Future<void> publishAnnouncement(String title, String message) =>
      _authorized((token) async {
        await _client.post(
          'admin/announcements',
          {'title': title, 'message': message},
          bearerToken: token,
          acceptedStatuses: const {200, 201},
        );
      });

  Future<T> _authorized<T>(Future<T> Function(String token) request) async {
    try {
      return await request(await _firebase.getIdToken());
    } on AuthApiException catch (error) {
      if (error.statusCode != 401) rethrow;
      return request(await _firebase.getIdToken(forceRefresh: true));
    }
  }
}
