import '../../auth/data/auth_api_client.dart';
import '../../auth/data/firebase_auth_gateway.dart';
import '../../auth/domain/auth_models.dart';
import '../domain/chat_request_models.dart';

abstract interface class ChatRequestRepository {
  Future<ChatRelationship> relationship(String publicId);
  Future<ChatRelationship> mutate(
    String publicId,
    ChatRequestAction action, {
    String? requestId,
  });
  Future<IncomingChatPage> incoming({String? cursor});
}

class HttpChatRequestRepository implements ChatRequestRepository {
  const HttpChatRequestRepository(this._client, this._firebase);
  final AuthApiClient _client;
  final FirebaseAuthGateway _firebase;
  @override
  Future<ChatRelationship> relationship(String publicId) => _authorized(
    (token) async => ChatRelationship.fromJson(
      await _client.get(
        'chat-requests/relationships/${Uri.encodeComponent(publicId)}',
        bearerToken: token,
      ),
    ),
  );
  @override
  Future<IncomingChatPage> incoming({String? cursor}) => _authorized(
    (token) async => IncomingChatPage.fromJson(
      await _client.get(
        Uri(
          path: 'chat-requests/incoming',
          queryParameters: {'limit': '20', 'cursor': ?cursor},
        ).toString(),
        bearerToken: token,
      ),
    ),
  );
  @override
  Future<ChatRelationship> mutate(
    String publicId,
    ChatRequestAction action, {
    String? requestId,
  }) => _authorized((token) async {
    if (action != ChatRequestAction.send && requestId == null) {
      throw const FormatException('Missing request.');
    }
    final path = action == ChatRequestAction.send
        ? 'chat-requests'
        : 'chat-requests/${Uri.encodeComponent(requestId!)}/${action.name}';
    return ChatRelationship.fromJson(
      await _client.post(
        path,
        action == ChatRequestAction.send
            ? {'recipientPublicProfileId': publicId}
            : {},
        bearerToken: token,
        acceptedStatuses: const {200, 201},
      ),
    );
  });
  Future<T> _authorized<T>(Future<T> Function(String) request) async {
    final token = await _firebase.getIdToken();
    try {
      return await request(token);
    } on AuthApiException catch (error) {
      if (error.statusCode != 401) rethrow;
      return request(await _firebase.getIdToken(forceRefresh: true));
    }
  }
}
