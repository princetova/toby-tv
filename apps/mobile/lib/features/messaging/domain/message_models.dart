import '../../social_media/domain/social_media_asset.dart';

enum PrivateMessageType { text, image, gif, sticker }

enum PrivateMessageDeliveryState { pending, sent, failed }

class PrivateMessageImageAsset {
  const PrivateMessageImageAsset({
    required this.uploadId,
    required this.previewRef,
    required this.mediaRef,
    required this.width,
    required this.height,
    this.altText,
  });

  final String uploadId;
  final String previewRef;
  final String mediaRef;
  final int width;
  final int height;
  final String? altText;

  factory PrivateMessageImageAsset.fromJson(Map<String, dynamic> json) {
    final previewRef = Uri.tryParse(json['previewRef'] as String? ?? '');
    final mediaRef = Uri.tryParse(json['mediaRef'] as String? ?? '');
    final width = json['width'] as int? ?? 0;
    final height = json['height'] as int? ?? 0;
    if (previewRef?.scheme != 'https' ||
        mediaRef?.scheme != 'https' ||
        width < 1 ||
        width > 2048 ||
        height < 1 ||
        height > 2048) {
      throw const FormatException('Invalid private image message.');
    }
    return PrivateMessageImageAsset(
      uploadId: json['uploadId'] as String,
      previewRef: previewRef.toString(),
      mediaRef: mediaRef.toString(),
      width: width,
      height: height,
      altText: json['altText'] as String?,
    );
  }
}

class MessagePeer {
  const MessagePeer({
    required this.publicProfileId,
    required this.displayName,
    this.avatarRef,
    this.available = true,
  });

  final String publicProfileId;
  final String displayName;
  final String? avatarRef;
  final bool available;

  factory MessagePeer.fromJson(Map<String, dynamic> json) => MessagePeer(
    publicProfileId: json['publicProfileId'] as String,
    displayName: json['displayName'] as String,
    avatarRef: json['avatarRef'] as String?,
    available: json['available'] as bool? ?? true,
  );
}

class PrivateTextMessage {
  const PrivateTextMessage({
    required this.id,
    required this.createdAt,
    required this.isMine,
    this.clientOperationId,
    this.type = PrivateMessageType.text,
    this.body = '',
    this.media,
    this.image,
    this.images = const [],
    this.replyTo,
    this.editedAt,
    this.deletedForEveryone = false,
    this.forwarded = false,
    this.reactions = const [],
    this.myReaction,
    this.starred = false,
    this.pinned = false,
    this.deliveryState = PrivateMessageDeliveryState.sent,
  });

  final String id;
  final String? clientOperationId;
  final PrivateMessageType type;
  final String body;
  final SocialMediaAsset? media;
  final PrivateMessageImageAsset? image;
  final List<PrivateMessageImageAsset> images;
  final PrivateMessageReplyPreview? replyTo;
  final DateTime? editedAt;
  final bool deletedForEveryone;
  final bool forwarded;
  final List<PrivateMessageReactionSummary> reactions;
  final String? myReaction;
  final bool starred;
  final bool pinned;
  final PrivateMessageDeliveryState deliveryState;
  final DateTime createdAt;
  final bool isMine;

  factory PrivateTextMessage.fromJson(Map<String, dynamic> json) {
    final type = switch (json['type']) {
      'TEXT' => PrivateMessageType.text,
      'IMAGE' => PrivateMessageType.image,
      'GIF' => PrivateMessageType.gif,
      'STICKER' => PrivateMessageType.sticker,
      _ => throw const FormatException('Unsupported private message type.'),
    };
    final media = json['media'] == null
        ? null
        : SocialMediaAsset.fromJson(json['media'] as Map<String, dynamic>);
    final body = json['body'] as String? ?? '';
    final image = json['image'] == null
        ? null
        : PrivateMessageImageAsset.fromJson(
            json['image'] as Map<String, dynamic>,
          );
    final images = (json['images'] as List? ?? const [])
        .map(
          (value) =>
              PrivateMessageImageAsset.fromJson(value as Map<String, dynamic>),
        )
        .toList(growable: false);
    final deletedForEveryone = json['deletedForEveryone'] as bool? ?? false;
    if (!deletedForEveryone &&
        ((type == PrivateMessageType.text &&
                (body.isEmpty || media != null || image != null)) ||
            (type == PrivateMessageType.image &&
                (body.isNotEmpty ||
                    media != null ||
                    (image == null && images.isEmpty))) ||
            ((type == PrivateMessageType.gif ||
                    type == PrivateMessageType.sticker) &&
                (body.isNotEmpty ||
                    media == null ||
                    image != null ||
                    (type == PrivateMessageType.gif &&
                        media.type != SocialMediaAssetType.gif) ||
                    (type == PrivateMessageType.sticker &&
                        media.type != SocialMediaAssetType.sticker))))) {
      throw const FormatException('Invalid private message content.');
    }
    return PrivateTextMessage(
      id: json['id'] as String,
      clientOperationId: json['clientOperationId'] as String?,
      type: type,
      body: body,
      media: media,
      image: image,
      images: images.isEmpty && image != null ? [image] : images,
      replyTo: json['replyTo'] == null
          ? null
          : PrivateMessageReplyPreview.fromJson(
              json['replyTo'] as Map<String, dynamic>,
            ),
      editedAt: json['editedAt'] == null
          ? null
          : DateTime.parse(json['editedAt'] as String),
      deletedForEveryone: deletedForEveryone,
      forwarded: json['forwarded'] as bool? ?? false,
      reactions: (json['reactions'] as List? ?? const [])
          .map(
            (value) => PrivateMessageReactionSummary.fromJson(
              value as Map<String, dynamic>,
            ),
          )
          .toList(growable: false),
      myReaction: json['myReaction'] as String?,
      starred: json['starred'] as bool? ?? false,
      pinned: json['pinned'] as bool? ?? false,
      createdAt: DateTime.parse(json['createdAt'] as String),
      isMine: json['isMine'] as bool,
    );
  }

  String get previewLabel => switch (type) {
    PrivateMessageType.text =>
      deletedForEveryone ? 'This message was deleted' : body,
    PrivateMessageType.image => 'Photo',
    PrivateMessageType.gif => 'GIF',
    PrivateMessageType.sticker => 'Sticker',
  };

  PrivateTextMessage copyWith({
    String? clientOperationId,
    String? body,
    PrivateMessageReplyPreview? replyTo,
    bool clearReply = false,
    DateTime? editedAt,
    bool? deletedForEveryone,
    bool? forwarded,
    List<PrivateMessageReactionSummary>? reactions,
    String? myReaction,
    bool clearMyReaction = false,
    bool? starred,
    bool? pinned,
    PrivateMessageDeliveryState? deliveryState,
  }) => PrivateTextMessage(
    id: id,
    clientOperationId: clientOperationId ?? this.clientOperationId,
    type: type,
    body: body ?? this.body,
    media: deletedForEveryone == true ? null : media,
    image: deletedForEveryone == true ? null : image,
    images: deletedForEveryone == true ? const [] : images,
    replyTo: clearReply ? null : replyTo ?? this.replyTo,
    editedAt: editedAt ?? this.editedAt,
    deletedForEveryone: deletedForEveryone ?? this.deletedForEveryone,
    forwarded: forwarded ?? this.forwarded,
    reactions: reactions ?? this.reactions,
    myReaction: clearMyReaction ? null : myReaction ?? this.myReaction,
    starred: starred ?? this.starred,
    pinned: pinned ?? this.pinned,
    deliveryState: deliveryState ?? this.deliveryState,
    createdAt: createdAt,
    isMine: isMine,
  );
}

class PrivateMessageReplyPreview {
  const PrivateMessageReplyPreview({
    required this.id,
    required this.type,
    required this.body,
    required this.isMine,
    required this.unavailable,
  });

  final String id;
  final PrivateMessageType type;
  final String body;
  final bool isMine;
  final bool unavailable;

  factory PrivateMessageReplyPreview.fromJson(Map<String, dynamic> json) =>
      PrivateMessageReplyPreview(
        id: json['id'] as String,
        type: switch (json['type']) {
          'TEXT' => PrivateMessageType.text,
          'IMAGE' => PrivateMessageType.image,
          'GIF' => PrivateMessageType.gif,
          'STICKER' => PrivateMessageType.sticker,
          _ => throw const FormatException('Unsupported reply type.'),
        },
        body: json['body'] as String? ?? '',
        isMine: json['isMine'] as bool? ?? false,
        unavailable: json['unavailable'] as bool? ?? false,
      );

  String get label {
    if (unavailable) return 'Original message unavailable';
    return switch (type) {
      PrivateMessageType.text => body,
      PrivateMessageType.image => 'Photo',
      PrivateMessageType.gif => 'GIF',
      PrivateMessageType.sticker => 'Sticker',
    };
  }
}

class PrivateMessageReactionSummary {
  const PrivateMessageReactionSummary({
    required this.reaction,
    required this.count,
    required this.reactedByViewer,
  });

  final String reaction;
  final int count;
  final bool reactedByViewer;

  factory PrivateMessageReactionSummary.fromJson(Map<String, dynamic> json) =>
      PrivateMessageReactionSummary(
        reaction: json['reaction'] as String,
        count: json['count'] as int,
        reactedByViewer: json['reactedByViewer'] as bool? ?? false,
      );
}

class PrivateMessageInfo {
  const PrivateMessageInfo({
    required this.sentAt,
    this.deliveredAt,
    this.readAt,
  });

  final DateTime sentAt;
  final DateTime? deliveredAt;
  final DateTime? readAt;

  factory PrivateMessageInfo.fromJson(Map<String, dynamic> json) =>
      PrivateMessageInfo(
        sentAt: DateTime.parse(json['sentAt'] as String),
        deliveredAt: json['deliveredAt'] == null
            ? null
            : DateTime.parse(json['deliveredAt'] as String),
        readAt: json['readAt'] == null
            ? null
            : DateTime.parse(json['readAt'] as String),
      );
}

class ConversationSummary {
  const ConversationSummary({
    required this.id,
    required this.peer,
    required this.latestMessage,
    required this.updatedAt,
    this.unreadCount = 0,
    this.deliveryCandidateMessageId,
  });

  final String id;
  final MessagePeer peer;
  final PrivateTextMessage latestMessage;
  final DateTime updatedAt;
  final int unreadCount;
  final String? deliveryCandidateMessageId;

  factory ConversationSummary.fromJson(Map<String, dynamic> json) =>
      ConversationSummary(
        id: json['conversationId'] as String,
        peer: MessagePeer.fromJson(json['peer'] as Map<String, dynamic>),
        latestMessage: PrivateTextMessage.fromJson(
          json['latestMessage'] as Map<String, dynamic>,
        ),
        updatedAt: DateTime.parse(json['updatedAt'] as String),
        unreadCount: json['unreadCount'] as int? ?? 0,
        deliveryCandidateMessageId:
            json['deliveryCandidateMessageId'] as String?,
      );

  ConversationSummary copyWith({
    PrivateTextMessage? latestMessage,
    DateTime? updatedAt,
    int? unreadCount,
    String? deliveryCandidateMessageId,
    bool clearDeliveryCandidate = false,
  }) => ConversationSummary(
    id: id,
    peer: peer,
    latestMessage: latestMessage ?? this.latestMessage,
    updatedAt: updatedAt ?? this.updatedAt,
    unreadCount: unreadCount ?? this.unreadCount,
    deliveryCandidateMessageId: clearDeliveryCandidate
        ? null
        : deliveryCandidateMessageId ?? this.deliveryCandidateMessageId,
  );
}

enum PrivateMessageReceiptStatus { sent, delivered, read }

class MessageReceiptCursor {
  const MessageReceiptCursor({
    required this.messageId,
    required this.messageCreatedAt,
    required this.acknowledgedAt,
  });

  final String messageId;
  final DateTime messageCreatedAt;
  final DateTime acknowledgedAt;

  factory MessageReceiptCursor.fromJson(Map<String, dynamic> json) =>
      MessageReceiptCursor(
        messageId: json['messageId'] as String,
        messageCreatedAt: DateTime.parse(json['messageCreatedAt'] as String),
        acknowledgedAt: DateTime.parse(json['acknowledgedAt'] as String),
      );

  bool covers(PrivateTextMessage message) =>
      message.createdAt.isBefore(messageCreatedAt) ||
      (message.createdAt == messageCreatedAt &&
          message.id.compareTo(messageId) <= 0);

  bool isAfter(MessageReceiptCursor? other) =>
      other == null ||
      messageCreatedAt.isAfter(other.messageCreatedAt) ||
      (messageCreatedAt == other.messageCreatedAt &&
          messageId.compareTo(other.messageId) > 0);
}

class ConversationReceiptState {
  const ConversationReceiptState({this.deliveredThrough, this.readThrough});

  final MessageReceiptCursor? deliveredThrough;
  final MessageReceiptCursor? readThrough;

  factory ConversationReceiptState.fromJson(Map<String, dynamic>? json) =>
      ConversationReceiptState(
        deliveredThrough: json?['deliveredThrough'] == null
            ? null
            : MessageReceiptCursor.fromJson(
                json!['deliveredThrough'] as Map<String, dynamic>,
              ),
        readThrough: json?['readThrough'] == null
            ? null
            : MessageReceiptCursor.fromJson(
                json!['readThrough'] as Map<String, dynamic>,
              ),
      );

  ConversationReceiptState merge(ConversationReceiptState other) =>
      ConversationReceiptState(
        deliveredThrough:
            other.deliveredThrough?.isAfter(deliveredThrough) == true
            ? other.deliveredThrough
            : deliveredThrough,
        readThrough: other.readThrough?.isAfter(readThrough) == true
            ? other.readThrough
            : readThrough,
      );

  PrivateMessageReceiptStatus statusFor(PrivateTextMessage message) {
    if (readThrough?.covers(message) == true) {
      return PrivateMessageReceiptStatus.read;
    }
    if (deliveredThrough?.covers(message) == true) {
      return PrivateMessageReceiptStatus.delivered;
    }
    return PrivateMessageReceiptStatus.sent;
  }
}

class ConversationPage {
  const ConversationPage({required this.items, this.nextCursor});

  final List<ConversationSummary> items;
  final String? nextCursor;

  factory ConversationPage.fromJson(Map<String, dynamic> json) =>
      ConversationPage(
        items: (json['items'] as List)
            .map(
              (item) =>
                  ConversationSummary.fromJson(item as Map<String, dynamic>),
            )
            .toList(growable: false),
        nextCursor: json['nextCursor'] as String?,
      );
}

class MessageHistoryPage {
  const MessageHistoryPage({
    required this.peer,
    required this.canSend,
    required this.items,
    this.receipt = const ConversationReceiptState(),
    this.nextCursor,
  });

  final MessagePeer peer;
  final bool canSend;
  final List<PrivateTextMessage> items;
  final ConversationReceiptState receipt;
  final String? nextCursor;

  factory MessageHistoryPage.fromJson(Map<String, dynamic> json) =>
      MessageHistoryPage(
        peer: MessagePeer.fromJson(json['peer'] as Map<String, dynamic>),
        canSend: json['canSend'] as bool,
        items: (json['items'] as List)
            .map(
              (item) =>
                  PrivateTextMessage.fromJson(item as Map<String, dynamic>),
            )
            .toList(growable: false),
        receipt: ConversationReceiptState.fromJson(
          json['receipt'] as Map<String, dynamic>?,
        ),
        nextCursor: json['nextCursor'] as String?,
      );
}

class MessageReadState {
  const MessageReadState({
    required this.conversationId,
    required this.unreadCount,
    required this.totalUnreadCount,
    this.receipt = const ConversationReceiptState(),
  });

  final String conversationId;
  final int unreadCount;
  final int totalUnreadCount;
  final ConversationReceiptState receipt;

  factory MessageReadState.fromJson(Map<String, dynamic> json) =>
      MessageReadState(
        conversationId: json['conversationId'] as String,
        unreadCount: json['unreadCount'] as int,
        totalUnreadCount: json['totalUnreadCount'] as int,
        receipt: ConversationReceiptState.fromJson(
          json['receipt'] as Map<String, dynamic>?,
        ),
      );
}

enum MessageRealtimeEventType {
  messageCreated,
  receiptUpdated,
  messageUpdated,
  messageDeleted,
  reactionUpdated,
}

class MessageRealtimeEvent {
  const MessageRealtimeEvent({
    this.type = MessageRealtimeEventType.messageCreated,
    required this.conversationId,
    required this.peer,
    this.message,
    this.conversationUnreadCount = 0,
    this.totalUnreadCount = 0,
    this.notification = const {},
    this.receipt = const ConversationReceiptState(),
    this.messageId,
    this.reactions = const [],
  });

  final MessageRealtimeEventType type;
  final String conversationId;
  final MessagePeer peer;
  final PrivateTextMessage? message;
  final int conversationUnreadCount;
  final int totalUnreadCount;
  final Map<String, dynamic> notification;
  final ConversationReceiptState receipt;
  final String? messageId;
  final List<PrivateMessageReactionSummary> reactions;

  factory MessageRealtimeEvent.fromJson(
    Map<String, dynamic> json,
  ) => MessageRealtimeEvent(
    type: switch (json['type']) {
      'CONVERSATION_RECEIPT_UPDATED' => MessageRealtimeEventType.receiptUpdated,
      'MESSAGE_UPDATED' => MessageRealtimeEventType.messageUpdated,
      'MESSAGE_DELETED' => MessageRealtimeEventType.messageDeleted,
      'MESSAGE_REACTION_UPDATED' => MessageRealtimeEventType.reactionUpdated,
      _ => MessageRealtimeEventType.messageCreated,
    },
    conversationId: json['conversationId'] as String,
    peer: MessagePeer.fromJson(json['peer'] as Map<String, dynamic>),
    message: json['message'] == null
        ? null
        : PrivateTextMessage.fromJson(json['message'] as Map<String, dynamic>),
    conversationUnreadCount: json['conversationUnreadCount'] as int? ?? 0,
    totalUnreadCount: json['totalUnreadCount'] as int? ?? 0,
    notification: json['notification'] as Map<String, dynamic>? ?? const {},
    receipt: ConversationReceiptState.fromJson(
      json['receipt'] as Map<String, dynamic>?,
    ),
    messageId: json['messageId'] as String?,
    reactions: (json['reactions'] as List? ?? const [])
        .map(
          (value) => PrivateMessageReactionSummary.fromJson(
            value as Map<String, dynamic>,
          ),
        )
        .toList(growable: false),
  );
}
