import 'dart:async';
import 'dart:convert';

import '../../auth/data/auth_api_client.dart';
import '../../auth/data/firebase_auth_gateway.dart';
import '../../auth/domain/auth_models.dart';
import '../../social_media/domain/social_media_asset.dart';
import '../domain/message_models.dart';
import 'message_send_timing.dart';

abstract interface class MessageRepository {
  Future<ConversationPage> conversations({String? cursor});
  Future<MessageHistoryPage> history(String publicProfileId, {String? cursor});
  Future<PrivateTextMessage> send({
    required String recipientPublicProfileId,
    required String clientOperationId,
    required String body,
    String? replyToMessageId,
  });
  Future<PrivateTextMessage> sendMedia({
    required String recipientPublicProfileId,
    required String clientOperationId,
    required SocialMediaAsset media,
    String? replyToMessageId,
  });
  Future<PrivateTextMessage> sendImage({
    required String recipientPublicProfileId,
    required String clientOperationId,
    required String imageUploadId,
    String? replyToMessageId,
  });
  Future<PrivateTextMessage> sendImages({
    required String recipientPublicProfileId,
    required String clientOperationId,
    required List<String> imageUploadIds,
    String? replyToMessageId,
  });
  Future<PrivateTextMessage> edit({
    required String messageId,
    required String body,
  });
  Future<PrivateTextMessage> react({
    required String messageId,
    String? reaction,
  });
  Future<PrivateTextMessage> setPreference({
    required String messageId,
    required String kind,
    required bool enabled,
  });
  Future<PrivateTextMessage> deleteMessage({
    required String messageId,
    required String scope,
  });
  Future<PrivateMessageInfo> info(String messageId);
  Future<List<MessagePeer>> forwardTargets();
  Future<PrivateTextMessage> forward({
    required String messageId,
    required String recipientPublicProfileId,
    required String clientOperationId,
  });
  Future<int> unreadCount();
  Future<MessageReadState> markDelivered({
    required String publicProfileId,
    required String throughMessageId,
  });
  Future<MessageReadState> markRead({
    required String publicProfileId,
    required String throughMessageId,
  });
  Future<Stream<MessageRealtimeEvent>> events();
}

class HttpMessageRepository implements MessageRepository {
  const HttpMessageRepository(this._client, this._firebase);

  final AuthApiClient _client;
  final FirebaseAuthGateway _firebase;

  @override
  Future<ConversationPage> conversations({String? cursor}) => _authorized(
    (token) async => ConversationPage.fromJson(
      await _client.get(
        Uri(
          path: 'messages/conversations',
          queryParameters: {'limit': '20', 'cursor': ?cursor},
        ).toString(),
        bearerToken: token,
      ),
    ),
  );

  @override
  Future<MessageHistoryPage> history(
    String publicProfileId, {
    String? cursor,
  }) => _authorized(
    (token) async => MessageHistoryPage.fromJson(
      await _client.get(
        Uri(
          path: 'messages/with/${Uri.encodeComponent(publicProfileId)}',
          queryParameters: {'limit': '40', 'cursor': ?cursor},
        ).toString(),
        bearerToken: token,
      ),
    ),
  );

  @override
  Future<PrivateTextMessage> send({
    required String recipientPublicProfileId,
    required String clientOperationId,
    required String body,
    String? replyToMessageId,
  }) => _authorized(
    (token) async => PrivateTextMessage.fromJson(
      await _client.post(
        'messages',
        {
          'recipientPublicProfileId': recipientPublicProfileId,
          'clientOperationId': clientOperationId,
          'type': 'TEXT',
          'body': body,
          'replyToMessageId': ?replyToMessageId,
        },
        bearerToken: token,
        acceptedStatuses: const {200, 201},
      ),
    ).copyWith(clientOperationId: clientOperationId),
  );

  @override
  Future<PrivateTextMessage> sendMedia({
    required String recipientPublicProfileId,
    required String clientOperationId,
    required SocialMediaAsset media,
    String? replyToMessageId,
  }) => _authorized(
    (token) async => PrivateTextMessage.fromJson(
      await _client.post(
        'messages',
        {
          'recipientPublicProfileId': recipientPublicProfileId,
          'clientOperationId': clientOperationId,
          'type': media.type == SocialMediaAssetType.gif ? 'GIF' : 'STICKER',
          'media': {
            'provider': media.source == SocialMediaSource.tenor
                ? 'TENOR'
                : 'TOBY_TV',
            'mediaId': media.mediaId,
          },
          'replyToMessageId': ?replyToMessageId,
        },
        bearerToken: token,
        acceptedStatuses: const {200, 201},
      ),
    ).copyWith(clientOperationId: clientOperationId),
  );

  @override
  Future<PrivateTextMessage> sendImage({
    required String recipientPublicProfileId,
    required String clientOperationId,
    required String imageUploadId,
    String? replyToMessageId,
  }) => _authorized(
    (token) async => PrivateTextMessage.fromJson(
      await _client.post(
        'messages',
        {
          'recipientPublicProfileId': recipientPublicProfileId,
          'clientOperationId': clientOperationId,
          'type': 'IMAGE',
          'imageUploadId': imageUploadId,
          'replyToMessageId': ?replyToMessageId,
        },
        bearerToken: token,
        acceptedStatuses: const {200, 201},
      ),
    ).copyWith(clientOperationId: clientOperationId),
  );

  @override
  Future<PrivateTextMessage> sendImages({
    required String recipientPublicProfileId,
    required String clientOperationId,
    required List<String> imageUploadIds,
    String? replyToMessageId,
  }) => _authorized(
    (token) async => PrivateTextMessage.fromJson(
      await _client.post(
        'messages',
        {
          'recipientPublicProfileId': recipientPublicProfileId,
          'clientOperationId': clientOperationId,
          'type': 'IMAGE',
          'imageUploadIds': imageUploadIds,
          'replyToMessageId': ?replyToMessageId,
        },
        bearerToken: token,
        acceptedStatuses: const {200, 201},
      ),
    ).copyWith(clientOperationId: clientOperationId),
  );

  @override
  Future<PrivateTextMessage> edit({
    required String messageId,
    required String body,
  }) => _authorized(
    (token) async => PrivateTextMessage.fromJson(
      await _client.patch(
        'messages/${Uri.encodeComponent(messageId)}',
        {'body': body},
        bearerToken: token,
        acceptedStatuses: const {200},
      ),
    ),
  );

  @override
  Future<PrivateTextMessage> react({
    required String messageId,
    String? reaction,
  }) => _authorized(
    (token) async => PrivateTextMessage.fromJson(
      await _client.post(
        'messages/${Uri.encodeComponent(messageId)}/reaction',
        {'reaction': reaction},
        bearerToken: token,
        acceptedStatuses: const {200, 201},
      ),
    ),
  );

  @override
  Future<PrivateTextMessage> setPreference({
    required String messageId,
    required String kind,
    required bool enabled,
  }) => _authorized(
    (token) async => PrivateTextMessage.fromJson(
      await _client.post(
        'messages/${Uri.encodeComponent(messageId)}/preference',
        {'kind': kind, 'enabled': enabled},
        bearerToken: token,
        acceptedStatuses: const {200, 201},
      ),
    ),
  );

  @override
  Future<PrivateTextMessage> deleteMessage({
    required String messageId,
    required String scope,
  }) => _authorized(
    (token) async => PrivateTextMessage.fromJson(
      (await _client.post(
            'messages/${Uri.encodeComponent(messageId)}/delete',
            {'scope': scope},
            bearerToken: token,
            acceptedStatuses: const {200, 201},
          ))['message']
          as Map<String, dynamic>,
    ),
  );

  @override
  Future<PrivateMessageInfo> info(String messageId) => _authorized(
    (token) async => PrivateMessageInfo.fromJson(
      await _client.get(
        'messages/${Uri.encodeComponent(messageId)}/info',
        bearerToken: token,
      ),
    ),
  );

  @override
  Future<List<MessagePeer>> forwardTargets() => _authorized(
    (token) async =>
        (await _client.get(
              'messages/forward-targets',
              bearerToken: token,
            ))['items']
            .cast<Map<String, dynamic>>()
            .map<MessagePeer>(MessagePeer.fromJson)
            .toList(growable: false),
  );

  @override
  Future<PrivateTextMessage> forward({
    required String messageId,
    required String recipientPublicProfileId,
    required String clientOperationId,
  }) => _authorized(
    (token) async => PrivateTextMessage.fromJson(
      await _client.post(
        'messages/${Uri.encodeComponent(messageId)}/forward',
        {
          'recipientPublicProfileId': recipientPublicProfileId,
          'clientOperationId': clientOperationId,
        },
        bearerToken: token,
        acceptedStatuses: const {200, 201},
      ),
    ),
  );

  @override
  Future<int> unreadCount() => _authorized(
    (token) async =>
        (await _client.get(
              'messages/unread-count',
              bearerToken: token,
            ))['count']
            as int,
  );

  @override
  Future<MessageReadState> markRead({
    required String publicProfileId,
    required String throughMessageId,
  }) => _authorized(
    (token) async => MessageReadState.fromJson(
      await _client.post(
        'messages/with/${Uri.encodeComponent(publicProfileId)}/read',
        {'throughMessageId': throughMessageId},
        bearerToken: token,
        acceptedStatuses: const {200, 201},
      ),
    ),
  );

  @override
  Future<MessageReadState> markDelivered({
    required String publicProfileId,
    required String throughMessageId,
  }) => _authorized(
    (token) async => MessageReadState.fromJson(
      await _client.post(
        'messages/with/${Uri.encodeComponent(publicProfileId)}/delivered',
        {'throughMessageId': throughMessageId},
        bearerToken: token,
        acceptedStatuses: const {200, 201},
      ),
    ),
  );

  @override
  Future<Stream<MessageRealtimeEvent>> events() async {
    try {
      return await _eventStream(await _firebase.getIdToken());
    } on AuthApiException catch (error) {
      if (error.statusCode != 401) rethrow;
      return _eventStream(await _firebase.getIdToken(forceRefresh: true));
    }
  }

  Future<Stream<MessageRealtimeEvent>> _eventStream(String token) async {
    final response = await _client.openEventStream(
      'messages/events',
      bearerToken: token,
    );
    return response.stream
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .where((line) => line.startsWith('data:'))
        .map((line) => line.substring(5).trim())
        .where((line) => line.isNotEmpty)
        .map(jsonDecode)
        .where((value) => value is Map<String, dynamic>)
        .cast<Map<String, dynamic>>()
        .where(
          (value) =>
              value['type'] == 'MESSAGE_CREATED' ||
              value['type'] == 'CONVERSATION_RECEIPT_UPDATED' ||
              value['type'] == 'MESSAGE_UPDATED' ||
              value['type'] == 'MESSAGE_DELETED' ||
              value['type'] == 'MESSAGE_REACTION_UPDATED',
        )
        .map(MessageRealtimeEvent.fromJson);
  }

  Future<T> _authorized<T>(Future<T> Function(String token) request) async {
    final timing = MessageSendTiming.current;
    timing?.mark('T3 repository start');
    try {
      final token = await _firebase.getIdToken();
      timing?.mark('T4 token ready');
      final response = await request(token);
      timing?.mark('T8 response parsed');
      return response;
    } on AuthApiException catch (error) {
      if (error.statusCode != 401) rethrow;
      final token = await _firebase.getIdToken(forceRefresh: true);
      timing?.mark('T4 token refreshed after 401');
      final response = await request(token);
      timing?.mark('T8 response parsed after retry');
      return response;
    }
  }
}
