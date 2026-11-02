import 'dart:async';

import 'package:toby_tv/features/messaging/data/message_repository.dart';
import 'package:toby_tv/features/messaging/domain/message_models.dart';
import 'package:toby_tv/features/social_media/domain/social_media_asset.dart';

MessagePeer peer([String id = 'peer-b']) => MessagePeer(
  publicProfileId: id,
  displayName: id == 'peer-b' ? 'Bola' : 'Chidi',
);

PrivateTextMessage message(
  String id, {
  String body = 'Hello',
  bool isMine = false,
  DateTime? createdAt,
  PrivateMessageType type = PrivateMessageType.text,
  SocialMediaAsset? media,
  PrivateMessageImageAsset? image,
  List<PrivateMessageImageAsset> images = const [],
}) => PrivateTextMessage(
  id: id,
  body: body,
  type: type,
  media: media,
  image: image,
  images: images,
  createdAt: createdAt ?? DateTime.utc(2026, 9, 4, 12),
  isMine: isMine,
);

class FakeMessageRepository implements MessageRepository {
  int conversationCalls = 0;
  int historyCalls = 0;
  int sendCalls = 0;
  int unreadCalls = 0;
  int deliveryCalls = 0;
  int readCalls = 0;
  int unread = 0;
  Completer<int>? unreadGate;
  final realtime = StreamController<MessageRealtimeEvent>.broadcast();
  final operations = <String>[];
  final sentMedia = <SocialMediaAsset>[];
  final sentImageUploads = <String>[];
  final actionMessages = <String, PrivateTextMessage>{};
  int editCalls = 0;
  int reactionCalls = 0;
  int preferenceCalls = 0;
  int deleteCalls = 0;
  int forwardCalls = 0;
  final forwardOperations = <String>[];
  Future<ConversationPage> Function(String? cursor)? onConversations;
  Future<MessageHistoryPage> Function(String id, String? cursor)? onHistory;
  Future<PrivateTextMessage> Function(
    String recipient,
    String operation,
    String body,
  )?
  onSend;
  Future<PrivateTextMessage> Function(
    String recipient,
    String operation,
    SocialMediaAsset media,
  )?
  onSendMedia;
  Future<PrivateTextMessage> Function(
    String recipient,
    String operation,
    String uploadId,
  )?
  onSendImage;
  Future<MessageReadState> Function(String peer, String message)? onDelivered;
  Future<MessageReadState> Function(String peer, String message)? onRead;
  Future<PrivateTextMessage> Function(
    String messageId,
    String recipient,
    String operation,
  )?
  onForward;
  List<MessagePeer> forwardTargetItems = const [];

  @override
  Future<ConversationPage> conversations({String? cursor}) async {
    conversationCalls++;
    return onConversations?.call(cursor) ?? const ConversationPage(items: []);
  }

  @override
  Future<MessageHistoryPage> history(
    String publicProfileId, {
    String? cursor,
  }) async {
    historyCalls++;
    final result = onHistory == null
        ? MessageHistoryPage(
            peer: peer(publicProfileId),
            canSend: true,
            items: const [],
          )
        : await onHistory!(publicProfileId, cursor);
    for (final item in result.items) {
      actionMessages[item.id] = item;
    }
    return result;
  }

  @override
  Future<PrivateTextMessage> send({
    required String recipientPublicProfileId,
    required String clientOperationId,
    required String body,
    String? replyToMessageId,
  }) async {
    sendCalls++;
    operations.add(clientOperationId);
    var result = onSend == null
        ? message(
            'message-$sendCalls',
            body: body,
            isMine: true,
            createdAt: DateTime.utc(2026, 9, 4, 12, sendCalls),
          )
        : await onSend!(recipientPublicProfileId, clientOperationId, body);
    if (replyToMessageId != null) {
      result = result.copyWith(replyTo: _replyPreview(replyToMessageId));
    }
    result = result.copyWith(clientOperationId: clientOperationId);
    actionMessages[result.id] = result;
    return result;
  }

  @override
  Future<PrivateTextMessage> sendMedia({
    required String recipientPublicProfileId,
    required String clientOperationId,
    required SocialMediaAsset media,
    String? replyToMessageId,
  }) async {
    sendCalls++;
    operations.add(clientOperationId);
    sentMedia.add(media);
    var result = onSendMedia == null
        ? message(
            'message-$sendCalls',
            body: '',
            type: media.type == SocialMediaAssetType.gif
                ? PrivateMessageType.gif
                : PrivateMessageType.sticker,
            media: media,
            isMine: true,
            createdAt: DateTime.utc(2026, 9, 4, 12, sendCalls),
          )
        : await onSendMedia!(
            recipientPublicProfileId,
            clientOperationId,
            media,
          );
    if (replyToMessageId != null) {
      result = result.copyWith(replyTo: _replyPreview(replyToMessageId));
    }
    result = result.copyWith(clientOperationId: clientOperationId);
    actionMessages[result.id] = result;
    return result;
  }

  @override
  Future<PrivateTextMessage> sendImage({
    required String recipientPublicProfileId,
    required String clientOperationId,
    required String imageUploadId,
    String? replyToMessageId,
  }) async {
    sendCalls++;
    operations.add(clientOperationId);
    sentImageUploads.add(imageUploadId);
    var result = onSendImage == null
        ? message(
            'message-$sendCalls',
            body: '',
            type: PrivateMessageType.image,
            image: PrivateMessageImageAsset(
              uploadId: imageUploadId,
              previewRef: 'https://cdn.example.test/photo.png',
              mediaRef: 'https://cdn.example.test/photo.png',
              width: 1200,
              height: 900,
            ),
            isMine: true,
            createdAt: DateTime.utc(2026, 9, 4, 12, sendCalls),
          )
        : await onSendImage!(
            recipientPublicProfileId,
            clientOperationId,
            imageUploadId,
          );
    if (replyToMessageId != null) {
      result = result.copyWith(replyTo: _replyPreview(replyToMessageId));
    }
    result = result.copyWith(clientOperationId: clientOperationId);
    actionMessages[result.id] = result;
    return result;
  }

  @override
  Future<PrivateTextMessage> sendImages({
    required String recipientPublicProfileId,
    required String clientOperationId,
    required List<String> imageUploadIds,
    String? replyToMessageId,
  }) async {
    sendCalls++;
    operations.add(clientOperationId);
    sentImageUploads.addAll(imageUploadIds);
    if (imageUploadIds.length == 1 && onSendImage != null) {
      var result = await onSendImage!(
        recipientPublicProfileId,
        clientOperationId,
        imageUploadIds.single,
      );
      result = result.copyWith(clientOperationId: clientOperationId);
      actionMessages[result.id] = result;
      return result;
    }
    final assets = [
      for (final uploadId in imageUploadIds)
        PrivateMessageImageAsset(
          uploadId: uploadId,
          previewRef: 'https://cdn.example.test/$uploadId.png',
          mediaRef: 'https://cdn.example.test/$uploadId.png',
          width: 1200,
          height: 900,
        ),
    ];
    final result = message(
      'message-$sendCalls',
      body: '',
      type: PrivateMessageType.image,
      image: assets.first,
      images: assets,
      isMine: true,
      createdAt: DateTime.utc(2026, 9, 4, 12, sendCalls),
    ).copyWith(clientOperationId: clientOperationId);
    actionMessages[result.id] = result;
    return result;
  }

  @override
  Future<PrivateTextMessage> edit({
    required String messageId,
    required String body,
  }) async {
    editCalls++;
    final updated = actionMessages[messageId]!.copyWith(
      body: body,
      editedAt: DateTime.utc(2026, 9, 4, 12, 1),
    );
    actionMessages[messageId] = updated;
    return updated;
  }

  @override
  Future<PrivateTextMessage> react({
    required String messageId,
    String? reaction,
  }) async {
    reactionCalls++;
    final current = actionMessages[messageId]!;
    final updated = current.copyWith(
      reactions: reaction == null
          ? const []
          : [
              PrivateMessageReactionSummary(
                reaction: reaction,
                count: 1,
                reactedByViewer: true,
              ),
            ],
      myReaction: reaction,
      clearMyReaction: reaction == null,
    );
    actionMessages[messageId] = updated;
    return updated;
  }

  @override
  Future<PrivateTextMessage> setPreference({
    required String messageId,
    required String kind,
    required bool enabled,
  }) async {
    preferenceCalls++;
    final current = actionMessages[messageId]!;
    final updated = kind == 'STAR'
        ? current.copyWith(starred: enabled)
        : current.copyWith(pinned: enabled);
    actionMessages[messageId] = updated;
    return updated;
  }

  @override
  Future<PrivateTextMessage> deleteMessage({
    required String messageId,
    required String scope,
  }) async {
    deleteCalls++;
    final original = actionMessages[messageId]!;
    if (scope == 'ME') actionMessages.remove(messageId);
    if (scope == 'EVERYONE') {
      actionMessages[messageId] = actionMessages[messageId]!.copyWith(
        body: '',
        deletedForEveryone: true,
      );
    }
    return scope == 'ME' ? original : actionMessages[messageId]!;
  }

  @override
  Future<PrivateMessageInfo> info(String messageId) async => PrivateMessageInfo(
    sentAt: actionMessages[messageId]!.createdAt,
    deliveredAt: DateTime.utc(2026, 9, 4, 12, 2),
    readAt: DateTime.utc(2026, 9, 4, 12, 3),
  );

  @override
  Future<List<MessagePeer>> forwardTargets() async => forwardTargetItems;

  @override
  Future<PrivateTextMessage> forward({
    required String messageId,
    required String recipientPublicProfileId,
    required String clientOperationId,
  }) async {
    forwardCalls++;
    forwardOperations.add(clientOperationId);
    if (onForward != null) {
      return onForward!(messageId, recipientPublicProfileId, clientOperationId);
    }
    return actionMessages[messageId]!.copyWith(forwarded: true);
  }

  PrivateMessageReplyPreview _replyPreview(String messageId) {
    final source = actionMessages[messageId]!;
    return PrivateMessageReplyPreview(
      id: source.id,
      type: source.type,
      body: source.body,
      isMine: source.isMine,
      unavailable: source.deletedForEveryone,
    );
  }

  @override
  Future<Stream<MessageRealtimeEvent>> events() async => realtime.stream;

  @override
  Future<MessageReadState> markRead({
    required String publicProfileId,
    required String throughMessageId,
  }) async {
    readCalls++;
    if (onRead != null) return onRead!(publicProfileId, throughMessageId);
    unread = 0;
    return MessageReadState(
      conversationId: 'conversation-$publicProfileId',
      unreadCount: 0,
      totalUnreadCount: unread,
    );
  }

  @override
  Future<MessageReadState> markDelivered({
    required String publicProfileId,
    required String throughMessageId,
  }) async {
    deliveryCalls++;
    return onDelivered?.call(publicProfileId, throughMessageId) ??
        MessageReadState(
          conversationId: 'conversation-$publicProfileId',
          unreadCount: unread,
          totalUnreadCount: unread,
        );
  }

  @override
  Future<int> unreadCount() async {
    unreadCalls++;
    return unreadGate?.future ?? unread;
  }
}
