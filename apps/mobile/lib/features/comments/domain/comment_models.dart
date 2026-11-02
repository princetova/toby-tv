import '../../social_media/domain/social_media_asset.dart';

enum CommentSort {
  newest('Newest', 'NEWEST'),
  top('Top', 'TOP');

  const CommentSort(this.label, this.apiValue);
  final String label;
  final String apiValue;
}

enum CommentReportReason {
  spam('Spam', 'SPAM'),
  harassment('Harassment', 'HARASSMENT'),
  hateAbuse('Hate/abuse', 'HATE_ABUSE'),
  sexualInappropriate('Sexual/inappropriate content', 'SEXUAL_INAPPROPRIATE'),
  other('Other', 'OTHER');

  const CommentReportReason(this.label, this.apiValue);
  final String label;
  final String apiValue;
}

class CommentAuthor {
  const CommentAuthor({
    required this.displayName,
    this.publicProfileId,
    this.avatarRef,
  });

  factory CommentAuthor.fromJson(Map<String, dynamic> json) => CommentAuthor(
    publicProfileId: json['publicProfileId'] as String?,
    displayName: json['displayName'] as String,
    avatarRef: json['avatarRef'] as String?,
  );

  final String? publicProfileId;
  final String displayName;
  final String? avatarRef;
}

class MovieComment {
  const MovieComment({
    required this.id,
    required this.titleId,
    required this.body,
    required this.author,
    required this.createdAt,
    required this.updatedAt,
    required this.edited,
    required this.deleted,
    required this.likeCount,
    required this.replyCount,
    required this.likedByViewer,
    required this.ownedByViewer,
    this.parentCommentId,
    this.media,
  });

  factory MovieComment.fromJson(Map<String, dynamic> json) => MovieComment(
    id: json['id'] as String,
    // Existing comments use titleId. Episode comments carry episodeId instead;
    // the shared controller only needs a stable target identifier.
    titleId: (json['titleId'] ?? json['episodeId']) as String,
    parentCommentId: json['parentCommentId'] as String?,
    body: json['body'] as String,
    media: json['media'] == null
        ? null
        : SocialMediaAsset.fromJson(json['media'] as Map<String, dynamic>),
    author: CommentAuthor.fromJson(json['author'] as Map<String, dynamic>),
    createdAt: DateTime.parse(json['createdAt'] as String),
    updatedAt: DateTime.parse(json['updatedAt'] as String),
    edited: json['edited'] as bool? ?? false,
    deleted: json['deleted'] as bool? ?? false,
    likeCount: json['likeCount'] as int? ?? 0,
    replyCount: json['replyCount'] as int? ?? 0,
    likedByViewer: json['likedByViewer'] as bool? ?? false,
    ownedByViewer: json['ownedByViewer'] as bool? ?? false,
  );

  final String id;
  final String titleId;
  final String? parentCommentId;
  final String body;
  final SocialMediaAsset? media;
  final CommentAuthor author;
  final DateTime createdAt;
  final DateTime updatedAt;
  final bool edited;
  final bool deleted;
  final int likeCount;
  final int replyCount;
  final bool likedByViewer;
  final bool ownedByViewer;

  MovieComment copyWith({
    String? body,
    DateTime? updatedAt,
    bool? edited,
    bool? deleted,
    int? likeCount,
    int? replyCount,
    bool? likedByViewer,
    bool? ownedByViewer,
    SocialMediaAsset? media,
    bool clearMedia = false,
  }) => MovieComment(
    id: id,
    titleId: titleId,
    parentCommentId: parentCommentId,
    body: body ?? this.body,
    media: clearMedia ? null : media ?? this.media,
    author: author,
    createdAt: createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    edited: edited ?? this.edited,
    deleted: deleted ?? this.deleted,
    likeCount: likeCount ?? this.likeCount,
    replyCount: replyCount ?? this.replyCount,
    likedByViewer: likedByViewer ?? this.likedByViewer,
    ownedByViewer: ownedByViewer ?? this.ownedByViewer,
  );
}

class CommentPage {
  const CommentPage({required this.items, this.nextCursor, this.totalCount});

  final List<MovieComment> items;
  final String? nextCursor;
  final int? totalCount;
}
