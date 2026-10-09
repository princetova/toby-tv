import '../../auth/data/auth_api_client.dart';
import '../../auth/data/firebase_auth_gateway.dart';
import '../../auth/domain/auth_models.dart';
import '../domain/comment_models.dart';
import '../../social_media/domain/social_media_asset.dart';

abstract interface class CommentRepository {
  Future<CommentPage> comments(
    String titleId, {
    required CommentSort sort,
    String? cursor,
    int limit = 20,
  });
  Future<CommentPage> episodeComments(
    String episodeId, {
    required CommentSort sort,
    String? cursor,
    int limit = 20,
  });
  Future<CommentPage> replies(
    String commentId, {
    String? cursor,
    int limit = 10,
  });
  Future<MovieComment> create(
    String titleId,
    String body, {
    SocialMediaAsset? media,
  });
  Future<MovieComment> createEpisode(
    String episodeId,
    String body, {
    SocialMediaAsset? media,
  });
  Future<MovieComment> reply(
    String commentId,
    String body, {
    SocialMediaAsset? media,
  });
  Future<MovieComment> edit(
    String commentId,
    String body, {
    bool removeMedia = false,
  });
  Future<MovieComment> delete(String commentId);
  Future<MovieComment> setLiked(String commentId, {required bool liked});
  Future<void> report(String commentId, CommentReportReason reason);
}

class HttpCommentRepository implements CommentRepository {
  const HttpCommentRepository(this._client, this._firebase);

  final AuthApiClient _client;
  final FirebaseAuthGateway _firebase;

  @override
  Future<CommentPage> comments(
    String titleId, {
    required CommentSort sort,
    String? cursor,
    int limit = 20,
  }) => _authorized(
    (token) async => _page(
      await _client.get(
        Uri(
          path: 'catalogue/movies/$titleId/comments',
          queryParameters: {
            'sort': sort.apiValue,
            'limit': '$limit',
            'cursor': ?cursor,
          },
        ).toString(),
        bearerToken: token,
      ),
      includeTotal: true,
    ),
  );

  @override
  Future<CommentPage> episodeComments(
    String episodeId, {
    required CommentSort sort,
    String? cursor,
    int limit = 20,
  }) => _authorized(
    (token) async => _page(
      await _client.get(
        Uri(
          path: 'catalogue/episodes/$episodeId/comments',
          queryParameters: {
            'sort': sort.apiValue,
            'limit': '$limit',
            'cursor': ?cursor,
          },
        ).toString(),
        bearerToken: token,
      ),
      includeTotal: true,
    ),
  );

  @override
  Future<CommentPage> replies(
    String commentId, {
    String? cursor,
    int limit = 10,
  }) => _authorized(
    (token) async => _page(
      await _client.get(
        Uri(
          path: 'comments/$commentId/replies',
          queryParameters: {'limit': '$limit', 'cursor': ?cursor},
        ).toString(),
        bearerToken: token,
      ),
    ),
  );

  @override
  Future<MovieComment> create(
    String titleId,
    String body, {
    SocialMediaAsset? media,
  }) => _authorized(
    (token) async => MovieComment.fromJson(
      await _client.post(
        'catalogue/movies/$titleId/comments',
        _content(body, media),
        bearerToken: token,
        acceptedStatuses: const {200, 201},
      ),
    ),
  );

  @override
  Future<MovieComment> createEpisode(
    String episodeId,
    String body, {
    SocialMediaAsset? media,
  }) => _authorized(
    (token) async => MovieComment.fromJson(
      await _client.post(
        'catalogue/episodes/$episodeId/comments',
        _content(body, media),
        bearerToken: token,
        acceptedStatuses: const {200, 201},
      ),
    ),
  );

  @override
  Future<MovieComment> reply(
    String commentId,
    String body, {
    SocialMediaAsset? media,
  }) => _authorized(
    (token) async => MovieComment.fromJson(
      await _client.post(
        'comments/$commentId/replies',
        _content(body, media),
        bearerToken: token,
        acceptedStatuses: const {200, 201},
      ),
    ),
  );

  @override
  Future<MovieComment> edit(
    String commentId,
    String body, {
    bool removeMedia = false,
  }) => _authorized(
    (token) async => MovieComment.fromJson(
      await _client.patch('comments/$commentId', {
        'body': body,
        if (removeMedia) 'removeMedia': true,
      }, bearerToken: token),
    ),
  );

  @override
  Future<MovieComment> delete(String commentId) => _authorized(
    (token) async => MovieComment.fromJson(
      await _client.delete('comments/$commentId', bearerToken: token),
    ),
  );

  @override
  Future<MovieComment> setLiked(String commentId, {required bool liked}) =>
      _authorized(
        (token) async => MovieComment.fromJson(
          liked
              ? await _client.post(
                  'comments/$commentId/likes',
                  const {},
                  bearerToken: token,
                  acceptedStatuses: const {200, 201},
                )
              : await _client.delete(
                  'comments/$commentId/likes',
                  bearerToken: token,
                ),
        ),
      );

  @override
  Future<void> report(String commentId, CommentReportReason reason) =>
      _authorized((token) async {
        await _client.post(
          'comments/$commentId/reports',
          {'reason': reason.apiValue},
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

  CommentPage _page(
    Map<String, dynamic> response, {
    bool includeTotal = false,
  }) => CommentPage(
    items: (response['items'] as List<dynamic>? ?? const [])
        .map((item) => MovieComment.fromJson(item as Map<String, dynamic>))
        .toList(growable: false),
    nextCursor: response['nextCursor'] as String?,
    totalCount: includeTotal ? response['totalCount'] as int? ?? 0 : null,
  );

  Map<String, dynamic> _content(String body, SocialMediaAsset? media) => {
    if (body.trim().isNotEmpty) 'body': body,
    if (media != null)
      'media': {
        'type': media.type == SocialMediaAssetType.gif ? 'GIF' : 'STICKER',
        'provider': media.source == SocialMediaSource.tenor
            ? 'TENOR'
            : 'TOBY_TV',
        'mediaId': media.mediaId,
      },
  };
}

/// Adapts the established comments controller/widget contract to episode
/// endpoints. Replies, reactions, edits, deletion and reporting stay global
/// comment operations, exactly as they do for movies.
class EpisodeCommentRepository implements CommentRepository {
  const EpisodeCommentRepository(this._delegate);

  final CommentRepository _delegate;

  @override
  Future<CommentPage> comments(
    String episodeId, {
    required CommentSort sort,
    String? cursor,
    int limit = 20,
  }) => _delegate.episodeComments(
    episodeId,
    sort: sort,
    cursor: cursor,
    limit: limit,
  );

  @override
  Future<CommentPage> episodeComments(
    String episodeId, {
    required CommentSort sort,
    String? cursor,
    int limit = 20,
  }) => _delegate.episodeComments(
    episodeId,
    sort: sort,
    cursor: cursor,
    limit: limit,
  );

  @override
  Future<MovieComment> create(
    String episodeId,
    String body, {
    SocialMediaAsset? media,
  }) => _delegate.createEpisode(episodeId, body, media: media);

  @override
  Future<MovieComment> createEpisode(
    String episodeId,
    String body, {
    SocialMediaAsset? media,
  }) => _delegate.createEpisode(episodeId, body, media: media);

  @override
  Future<MovieComment> reply(
    String commentId,
    String body, {
    SocialMediaAsset? media,
  }) => _delegate.reply(commentId, body, media: media);

  @override
  Future<MovieComment> edit(
    String commentId,
    String body, {
    bool removeMedia = false,
  }) => _delegate.edit(commentId, body, removeMedia: removeMedia);

  @override
  Future<MovieComment> delete(String commentId) => _delegate.delete(commentId);

  @override
  Future<MovieComment> setLiked(String commentId, {required bool liked}) =>
      _delegate.setLiked(commentId, liked: liked);

  @override
  Future<void> report(String commentId, CommentReportReason reason) =>
      _delegate.report(commentId, reason);

  @override
  Future<CommentPage> replies(
    String commentId, {
    String? cursor,
    int limit = 10,
  }) => _delegate.replies(commentId, cursor: cursor, limit: limit);
}
