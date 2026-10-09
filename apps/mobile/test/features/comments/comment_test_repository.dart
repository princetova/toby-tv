import 'package:toby_tv/features/comments/data/comment_repository.dart';
import 'package:toby_tv/features/comments/domain/comment_models.dart';
import 'package:toby_tv/features/social_media/domain/social_media_asset.dart';

typedef CommentsHandler =
    Future<CommentPage> Function(CommentSort sort, String? cursor);
typedef RepliesHandler =
    Future<CommentPage> Function(String commentId, String? cursor);

class FakeCommentRepository implements CommentRepository {
  FakeCommentRepository({
    CommentsHandler? onComments,
    RepliesHandler? onReplies,
  }) : onComments =
           onComments ??
           ((_, _) async => const CommentPage(items: [], totalCount: 0)),
       onReplies = onReplies ?? ((_, _) async => const CommentPage(items: []));

  CommentsHandler onComments;
  RepliesHandler onReplies;
  Future<MovieComment> Function(String titleId, String body)? onCreate;
  Future<MovieComment> Function(
    String titleId,
    String body,
    SocialMediaAsset? media,
  )?
  onCreateMedia;
  Future<MovieComment> Function(String commentId, String body)? onReply;
  Future<MovieComment> Function(
    String commentId,
    String body,
    SocialMediaAsset? media,
  )?
  onReplyMedia;
  Future<MovieComment> Function(String commentId, String body)? onEdit;
  Future<MovieComment> Function(String commentId)? onDelete;
  Future<MovieComment> Function(String commentId, bool liked)? onSetLiked;
  Future<void> Function(String commentId, CommentReportReason reason)? onReport;

  final List<(CommentSort, String?)> commentCalls = [];
  final List<(String, CommentSort, String?)> episodeCommentCalls = [];
  final List<(String, String?)> replyCalls = [];
  final List<(String, String)> createCalls = [];
  final List<SocialMediaAsset?> createMediaCalls = [];
  final List<(String, String)> replyMutationCalls = [];
  final List<SocialMediaAsset?> replyMediaCalls = [];
  final List<(String, String)> editCalls = [];
  final List<String> deleteCalls = [];
  final List<(String, bool)> likeCalls = [];
  final List<(String, CommentReportReason)> reportCalls = [];

  @override
  Future<CommentPage> comments(
    String titleId, {
    required CommentSort sort,
    String? cursor,
    int limit = 20,
  }) {
    commentCalls.add((sort, cursor));
    return onComments(sort, cursor);
  }

  @override
  Future<CommentPage> episodeComments(
    String episodeId, {
    required CommentSort sort,
    String? cursor,
    int limit = 20,
  }) {
    episodeCommentCalls.add((episodeId, sort, cursor));
    return onComments(sort, cursor);
  }

  @override
  Future<CommentPage> replies(
    String commentId, {
    String? cursor,
    int limit = 10,
  }) {
    replyCalls.add((commentId, cursor));
    return onReplies(commentId, cursor);
  }

  @override
  Future<MovieComment> create(
    String titleId,
    String body, {
    SocialMediaAsset? media,
  }) {
    createCalls.add((titleId, body));
    createMediaCalls.add(media);
    final mediaHandler = onCreateMedia;
    if (mediaHandler != null) return mediaHandler(titleId, body, media);
    final handler = onCreate;
    if (handler == null) throw StateError('create not configured');
    return handler(titleId, body);
  }

  @override
  Future<MovieComment> createEpisode(
    String episodeId,
    String body, {
    SocialMediaAsset? media,
  }) => create(episodeId, body, media: media);

  @override
  Future<MovieComment> reply(
    String commentId,
    String body, {
    SocialMediaAsset? media,
  }) {
    replyMutationCalls.add((commentId, body));
    replyMediaCalls.add(media);
    final mediaHandler = onReplyMedia;
    if (mediaHandler != null) return mediaHandler(commentId, body, media);
    final handler = onReply;
    if (handler == null) throw StateError('reply not configured');
    return handler(commentId, body);
  }

  @override
  Future<MovieComment> edit(
    String commentId,
    String body, {
    bool removeMedia = false,
  }) {
    editCalls.add((commentId, body));
    final handler = onEdit;
    if (handler == null) throw StateError('edit not configured');
    return handler(commentId, body);
  }

  @override
  Future<MovieComment> delete(String commentId) {
    deleteCalls.add(commentId);
    final handler = onDelete;
    if (handler == null) throw StateError('delete not configured');
    return handler(commentId);
  }

  @override
  Future<MovieComment> setLiked(String commentId, {required bool liked}) {
    likeCalls.add((commentId, liked));
    final handler = onSetLiked;
    if (handler == null) throw StateError('like not configured');
    return handler(commentId, liked);
  }

  @override
  Future<void> report(String commentId, CommentReportReason reason) {
    reportCalls.add((commentId, reason));
    final handler = onReport;
    if (handler == null) throw StateError('report not configured');
    return handler(commentId, reason);
  }
}

MovieComment comment(
  String id, {
  String titleId = 'movie-1',
  String? parentCommentId,
  String? body,
  int likeCount = 0,
  int replyCount = 0,
  bool likedByViewer = false,
  bool ownedByViewer = false,
  bool edited = false,
  bool deleted = false,
  DateTime? createdAt,
  String? publicProfileId,
  String authorName = 'Toby Viewer',
  SocialMediaAsset? media,
}) {
  final timestamp = createdAt ?? DateTime.utc(2026, 9, 1, 12);
  return MovieComment(
    id: id,
    titleId: titleId,
    parentCommentId: parentCommentId,
    body: body ?? 'Comment $id',
    media: media,
    author: CommentAuthor(
      publicProfileId: publicProfileId ?? 'public-$id',
      displayName: authorName,
    ),
    createdAt: timestamp,
    updatedAt: timestamp,
    edited: edited,
    deleted: deleted,
    likeCount: likeCount,
    replyCount: replyCount,
    likedByViewer: likedByViewer,
    ownedByViewer: ownedByViewer,
  );
}
