enum TobyNotificationType {
  chatRequestReceived,
  chatRequestAccepted,
  commentReply,
  commentLike,
  systemAnnouncement,
  messageReceived,
  titleReleased,
}

enum NotificationActionKind {
  chatRequests,
  publicProfile,
  movieComments,
  episodeComments,
  privateConversation,
  movieDetails,
  seriesDetails,
}

class NotificationActor {
  const NotificationActor({
    required this.publicProfileId,
    required this.displayName,
    this.avatarRef,
  });
  final String publicProfileId;
  final String displayName;
  final String? avatarRef;
}

class NotificationAction {
  const NotificationAction({
    required this.kind,
    this.publicProfileId,
    this.titleId,
    this.titleSlug,
    this.episodeId,
    this.seriesId,
    this.seriesSlug,
    this.seasonNumber,
    this.episodeNumber,
    this.commentId,
  });
  final NotificationActionKind kind;
  final String? publicProfileId;
  final String? titleId;
  final String? titleSlug;
  final String? episodeId;
  final String? seriesId;
  final String? seriesSlug;
  final int? seasonNumber;
  final int? episodeNumber;
  final String? commentId;
}

class TobyNotification {
  const TobyNotification({
    required this.id,
    required this.type,
    required this.title,
    required this.body,
    required this.read,
    required this.createdAt,
    this.actor,
    this.action,
  });

  factory TobyNotification.fromJson(Map<String, dynamic> json) {
    final actor = json['actor'] as Map<String, dynamic>?;
    final action = json['action'] as Map<String, dynamic>?;
    return TobyNotification(
      id: json['id'] as String,
      type: switch (json['type']) {
        'CHAT_REQUEST_RECEIVED' => TobyNotificationType.chatRequestReceived,
        'CHAT_REQUEST_ACCEPTED' => TobyNotificationType.chatRequestAccepted,
        'COMMENT_REPLY' => TobyNotificationType.commentReply,
        'COMMENT_LIKE' => TobyNotificationType.commentLike,
        'SYSTEM_ANNOUNCEMENT' => TobyNotificationType.systemAnnouncement,
        'MESSAGE_RECEIVED' => TobyNotificationType.messageReceived,
        'TITLE_RELEASED' => TobyNotificationType.titleReleased,
        _ => throw const FormatException('Unknown notification type.'),
      },
      title: json['title'] as String,
      body: json['body'] as String,
      read: json['read'] as bool,
      createdAt: DateTime.parse(json['createdAt'] as String),
      actor: actor == null
          ? null
          : NotificationActor(
              publicProfileId: actor['publicProfileId'] as String,
              displayName: actor['displayName'] as String,
              avatarRef: actor['avatarRef'] as String?,
            ),
      action: action == null
          ? null
          : NotificationAction(
              kind: switch (action['kind']) {
                'CHAT_REQUESTS' => NotificationActionKind.chatRequests,
                'PUBLIC_PROFILE' => NotificationActionKind.publicProfile,
                'MOVIE_COMMENTS' => NotificationActionKind.movieComments,
                'EPISODE_COMMENTS' => NotificationActionKind.episodeComments,
                'PRIVATE_CONVERSATION' =>
                  NotificationActionKind.privateConversation,
                'MOVIE_DETAILS' => NotificationActionKind.movieDetails,
                'SERIES_DETAILS' => NotificationActionKind.seriesDetails,
                _ => throw const FormatException(
                  'Unknown notification action.',
                ),
              },
              publicProfileId: action['publicProfileId'] as String?,
              titleId: action['titleId'] as String?,
              titleSlug: action['titleSlug'] as String?,
              episodeId: action['episodeId'] as String?,
              seriesId: action['seriesId'] as String?,
              seriesSlug: action['seriesSlug'] as String?,
              seasonNumber: action['seasonNumber'] as int?,
              episodeNumber: action['episodeNumber'] as int?,
              commentId: action['commentId'] as String?,
            ),
    );
  }

  final String id;
  final TobyNotificationType type;
  final String title;
  final String body;
  final bool read;
  final DateTime createdAt;
  final NotificationActor? actor;
  final NotificationAction? action;

  TobyNotification copyWith({bool? read, bool clearAction = false}) =>
      TobyNotification(
        id: id,
        type: type,
        title: title,
        body: body,
        read: read ?? this.read,
        createdAt: createdAt,
        actor: actor,
        action: clearAction ? null : action,
      );
}

class NotificationPage {
  const NotificationPage({required this.items, this.nextCursor});
  final List<TobyNotification> items;
  final String? nextCursor;
}
