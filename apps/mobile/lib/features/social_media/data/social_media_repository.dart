import '../../auth/data/auth_api_client.dart';
import '../../auth/data/firebase_auth_gateway.dart';
import '../../auth/domain/auth_models.dart';
import '../domain/social_media_asset.dart';

abstract interface class SocialMediaRepository {
  Future<SocialMediaPage<SocialMediaAsset>> trendingGifs({String? cursor});
  Future<SocialMediaPage<SocialMediaAsset>> searchGifs(
    String query, {
    String? cursor,
  });
  Future<SocialMediaPage<StickerPack>> stickerPacks({String? cursor});
  Future<SocialMediaPage<SocialMediaAsset>> stickers(
    String packId, {
    String? cursor,
  });
}

class HttpSocialMediaRepository implements SocialMediaRepository {
  const HttpSocialMediaRepository(this._api, this._firebase);

  final AuthApiClient _api;
  final FirebaseAuthGateway _firebase;

  @override
  Future<SocialMediaPage<SocialMediaAsset>> trendingGifs({String? cursor}) =>
      _authorized(
        (token) => _mediaPage(
          Uri(
            path: 'social/gifs/trending',
            queryParameters: {'limit': '20', 'cursor': ?cursor},
          ).toString(),
          token,
        ),
      );

  @override
  Future<SocialMediaPage<SocialMediaAsset>> searchGifs(
    String query, {
    String? cursor,
  }) => _authorized(
    (token) => _mediaPage(
      Uri(
        path: 'social/gifs/search',
        queryParameters: {'query': query, 'limit': '20', 'cursor': ?cursor},
      ).toString(),
      token,
    ),
  );

  @override
  Future<SocialMediaPage<StickerPack>> stickerPacks({String? cursor}) =>
      _authorized((token) async {
        final response = await _api.get(
          Uri(
            path: 'social/sticker-packs',
            queryParameters: {'limit': '20', 'cursor': ?cursor},
          ).toString(),
          bearerToken: token,
        );
        return SocialMediaPage(
          items: (response['items'] as List<dynamic>? ?? const [])
              .map(
                (value) => StickerPack.fromJson(value as Map<String, dynamic>),
              )
              .toList(growable: false),
          nextCursor: response['nextCursor'] as String?,
        );
      });

  @override
  Future<SocialMediaPage<SocialMediaAsset>> stickers(
    String packId, {
    String? cursor,
  }) => _authorized(
    (token) => _mediaPage(
      Uri(
        path: 'social/sticker-packs/${Uri.encodeComponent(packId)}/stickers',
        queryParameters: {'limit': '20', 'cursor': ?cursor},
      ).toString(),
      token,
    ),
  );

  Future<SocialMediaPage<SocialMediaAsset>> _mediaPage(
    String path,
    String token,
  ) async {
    final response = await _api.get(path, bearerToken: token);
    return SocialMediaPage(
      items: (response['items'] as List<dynamic>? ?? const [])
          .map(
            (value) => SocialMediaAsset.fromJson(value as Map<String, dynamic>),
          )
          .toList(growable: false),
      nextCursor: response['nextCursor'] as String?,
    );
  }

  Future<T> _authorized<T>(Future<T> Function(String token) request) async {
    try {
      return await request(await _firebase.getIdToken());
    } on AuthApiException catch (error) {
      if (error.statusCode != 401) rethrow;
      return request(await _firebase.getIdToken(forceRefresh: true));
    }
  }
}
