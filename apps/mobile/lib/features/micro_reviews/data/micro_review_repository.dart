import '../../auth/data/auth_api_client.dart';
import '../../auth/data/firebase_auth_gateway.dart';
import '../../auth/domain/auth_models.dart';
import '../domain/micro_review_models.dart';

abstract interface class MicroReviewRepository {
  Future<MovieMicroReviewSummary> summary(String titleId);
  Future<MovieMicroReviewSummary> replace(String titleId, Set<String> tagIds);
  Future<MovieMicroReviewSummary> episodeSummary(String episodeId);
  Future<MovieMicroReviewSummary> replaceEpisode(
    String episodeId,
    Set<String> tagIds,
  );
  Future<List<MicroReviewTag>> adminTags();
  Future<MicroReviewTag> createTag({
    required String emoji,
    required String label,
    required int displayOrder,
  });
  Future<MicroReviewTag> updateTag(
    String tagId, {
    required String emoji,
    required String label,
    required int displayOrder,
    required bool enabled,
  });
}

class HttpMicroReviewRepository implements MicroReviewRepository {
  const HttpMicroReviewRepository(this._client, this._firebase);

  final AuthApiClient _client;
  final FirebaseAuthGateway _firebase;

  @override
  Future<MovieMicroReviewSummary> summary(String titleId) => _authorized(
    (token) async => MovieMicroReviewSummary.fromJson(
      await _client.get(
        'catalogue/movies/$titleId/micro-reviews',
        bearerToken: token,
      ),
    ),
  );

  @override
  Future<MovieMicroReviewSummary> replace(String titleId, Set<String> tagIds) =>
      _authorized(
        (token) async => MovieMicroReviewSummary.fromJson(
          await _client.patch('catalogue/movies/$titleId/micro-reviews/me', {
            'tagIds': tagIds.toList(growable: false),
          }, bearerToken: token),
        ),
      );

  @override
  Future<MovieMicroReviewSummary> episodeSummary(String episodeId) => _authorized(
    (token) async => MovieMicroReviewSummary.fromJson(
      await _client.get(
        'catalogue/episodes/$episodeId/micro-reviews',
        bearerToken: token,
      ),
    ),
  );

  @override
  Future<MovieMicroReviewSummary> replaceEpisode(
    String episodeId,
    Set<String> tagIds,
  ) => _authorized(
    (token) async => MovieMicroReviewSummary.fromJson(
      await _client.patch('catalogue/episodes/$episodeId/micro-reviews/me', {
        'tagIds': tagIds.toList(growable: false),
      }, bearerToken: token),
    ),
  );

  @override
  Future<List<MicroReviewTag>> adminTags() => _authorized(
    (token) async =>
        (await _client.getList(
              'admin/community/micro-review-tags',
              bearerToken: token,
            ))
            .map(
              (item) => MicroReviewTag.fromJson(item as Map<String, dynamic>),
            )
            .toList(growable: false),
  );

  @override
  Future<MicroReviewTag> createTag({
    required String emoji,
    required String label,
    required int displayOrder,
  }) => _authorized(
    (token) async => MicroReviewTag.fromJson(
      await _client.post(
        'admin/community/micro-review-tags',
        {'emoji': emoji, 'label': label, 'displayOrder': displayOrder},
        bearerToken: token,
        acceptedStatuses: const {200, 201},
      ),
    ),
  );

  @override
  Future<MicroReviewTag> updateTag(
    String tagId, {
    required String emoji,
    required String label,
    required int displayOrder,
    required bool enabled,
  }) => _authorized(
    (token) async => MicroReviewTag.fromJson(
      await _client.patch('admin/community/micro-review-tags/$tagId', {
        'emoji': emoji,
        'label': label,
        'displayOrder': displayOrder,
        'enabled': enabled,
      }, bearerToken: token),
    ),
  );

  Future<T> _authorized<T>(Future<T> Function(String token) request) async {
    try {
      return await request(await _firebase.getIdToken());
    } on AuthApiException catch (error) {
      if (error.statusCode != 401) rethrow;
      return request(await _firebase.getIdToken(forceRefresh: true));
    }
  }
}
