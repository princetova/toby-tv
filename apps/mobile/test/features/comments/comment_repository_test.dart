import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:toby_tv/features/auth/data/auth_api_client.dart';
import 'package:toby_tv/features/auth/data/firebase_auth_gateway.dart';
import 'package:toby_tv/features/comments/data/comment_repository.dart';
import 'package:toby_tv/features/comments/domain/comment_models.dart';
import 'package:toby_tv/features/social_media/domain/social_media_asset.dart';

void main() {
  test('episode comments request the episode endpoint', () async {
    final client = MockClient((request) async {
      expect(request.method, 'GET');
      expect(
        request.url.path,
        '/api/v1/catalogue/episodes/episode-1/comments',
      );
      expect(request.url.queryParameters, {
        'sort': 'NEWEST',
        'limit': '20',
      });
      return http.Response(
        jsonEncode({'items': [], 'totalCount': 0}),
        200,
      );
    });
    final repository = HttpCommentRepository(
      AuthApiClient(
        client: client,
        baseUri: Uri.parse('https://example.test/api/v1/'),
      ),
      _FirebaseFixture(),
    );

    final page = await repository.episodeComments(
      'episode-1',
      sort: CommentSort.newest,
    );

    expect(page.items, isEmpty);
    expect(page.totalCount, 0);
  });

  test(
    'media comment sends identity only and parses canonical server media',
    () async {
      final selected = _gif(
        'gif-1',
        preview: 'https://untrusted.example/preview.gif',
        media: 'https://untrusted.example/full.gif',
      );
      final client = MockClient((request) async {
        expect(request.url.path, '/api/v1/catalogue/movies/movie-1/comments');
        expect(jsonDecode(request.body), {
          'media': {'type': 'GIF', 'provider': 'TENOR', 'mediaId': 'gif-1'},
        });
        expect(request.body, isNot(contains('untrusted.example')));
        return http.Response(jsonEncode(_commentJson()), 201);
      });
      final repository = HttpCommentRepository(
        AuthApiClient(
          client: client,
          baseUri: Uri.parse('https://example.test/api/v1/'),
        ),
        _FirebaseFixture(),
      );

      final result = await repository.create('movie-1', '', media: selected);

      expect(result.media?.previewRef, 'https://approved.example/preview.gif');
      expect(result.media?.mediaRef, 'https://approved.example/full.gif');
    },
  );

  test(
    'text plus sticker sends one media identity and edit can remove it',
    () async {
      var calls = 0;
      final client = MockClient((request) async {
        calls++;
        final body = jsonDecode(request.body);
        if (request.method == 'POST') {
          expect(body, {
            'body': 'Peak',
            'media': {
              'type': 'STICKER',
              'provider': 'TOBY_TV',
              'mediaId': 'sticker-1',
            },
          });
        } else {
          expect(body, {'body': 'Peak', 'removeMedia': true});
        }
        return http.Response(jsonEncode(_commentJson()), 200);
      });
      final repository = HttpCommentRepository(
        AuthApiClient(
          client: client,
          baseUri: Uri.parse('https://example.test/api/v1/'),
        ),
        _FirebaseFixture(),
      );

      await repository.create('movie-1', 'Peak', media: _sticker('sticker-1'));
      await repository.edit('comment-1', 'Peak', removeMedia: true);
      expect(calls, 2);
    },
  );
}

Map<String, dynamic> _commentJson() => {
  'id': 'comment-1',
  'titleId': 'movie-1',
  'parentCommentId': null,
  'body': '',
  'media': {
    'type': 'GIF',
    'source': 'TENOR',
    'mediaId': 'gif-1',
    'previewRef': 'https://approved.example/preview.gif',
    'mediaRef': 'https://approved.example/full.gif',
    'width': 320,
    'height': 180,
  },
  'author': {'displayName': 'Viewer', 'publicProfileId': 'public-1'},
  'createdAt': '2026-09-04T12:00:00.000Z',
  'updatedAt': '2026-09-04T12:00:00.000Z',
  'edited': false,
  'deleted': false,
  'likeCount': 0,
  'replyCount': 0,
  'likedByViewer': false,
  'ownedByViewer': true,
};

SocialMediaAsset _gif(
  String id, {
  required String preview,
  required String media,
}) => SocialMediaAsset(
  type: SocialMediaAssetType.gif,
  source: SocialMediaSource.tenor,
  mediaId: id,
  previewRef: preview,
  mediaRef: media,
  width: 320,
  height: 180,
);

SocialMediaAsset _sticker(String id) => SocialMediaAsset(
  type: SocialMediaAssetType.sticker,
  source: SocialMediaSource.tobyTv,
  mediaId: id,
  previewRef: 'https://untrusted.example/$id.webp',
  mediaRef: 'https://untrusted.example/$id.webp',
  width: 512,
  height: 512,
);

class _FirebaseFixture implements FirebaseAuthGateway {
  @override
  Future<String> getIdToken({bool forceRefresh = false}) async => 'test-token';

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
