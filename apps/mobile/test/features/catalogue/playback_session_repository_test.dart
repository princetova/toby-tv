import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:toby_tv/features/auth/data/auth_api_client.dart';
import 'package:toby_tv/features/auth/data/firebase_auth_gateway.dart';
import 'package:toby_tv/features/auth/domain/auth_models.dart';
import 'package:toby_tv/features/playback/data/playback_session_repository.dart';
import 'package:toby_tv/features/playback/domain/playback_diagnostics.dart';

void main() {
  test('fetches a temporary session with Firebase authentication', () async {
    final firebase = _FakeFirebaseGateway();
    final client = MockClient((request) async {
      expect(request.method, 'POST');
      expect(request.url.path, '/api/v1/playback/sessions');
      expect(request.headers['authorization'], 'Bearer firebase-id-token');
      expect(jsonDecode(request.body), {
        'titleId': '10000000-0000-4000-8000-000000000001',
        'quality': 'AUTO',
      });
      return http.Response(
        jsonEncode({
          'playbackUrl':
              'https://stream.mux.com/signed-id.m3u8?token=temporary',
          'expiresAt': '2099-01-01T00:05:00.000Z',
        }),
        200,
        headers: {'content-type': 'application/json'},
      );
    });
    final repository = HttpPlaybackSessionRepository(
      AuthApiClient(
        client: client,
        baseUri: Uri.parse('https://example.test/api/v1/'),
      ),
      firebase,
    );

    final session = await repository.create(
      titleId: '10000000-0000-4000-8000-000000000001',
    );

    expect(firebase.forceRefreshValues, [false]);
    expect(session.playbackUri.queryParameters['token'], 'temporary');
    expect(session.expiresAt, DateTime.parse('2099-01-01T00:05:00.000Z'));
  });

  test(
    'maps only canonical subtitle tracks owned by the returned media asset',
    () async {
      final repository = HttpPlaybackSessionRepository(
        AuthApiClient(
          client: MockClient(
            (_) async => http.Response(
              jsonEncode({
                'playbackUrl':
                    'https://stream.mux.com/signed-id.m3u8?token=temporary',
                'expiresAt': '2099-01-01T00:05:00.000Z',
                'mediaAssetId': 'asset-a',
                'subtitleTracks': [
                  {
                    'id': 'caption-en',
                    'mediaAssetId': 'asset-a',
                    'languageCode': 'en',
                    'displayLabel': 'English',
                  },
                  {
                    'id': 'caption-ar',
                    'mediaAssetId': 'asset-a',
                    'languageCode': 'ar',
                    'displayLabel': 'Arabic',
                  },
                  {
                    'id': 'caption-leak',
                    'mediaAssetId': 'asset-b',
                    'languageCode': 'fr',
                    'displayLabel': 'French',
                  },
                  {
                    'id': 'caption-unknown',
                    'mediaAssetId': 'asset-a',
                    'languageCode': 'xx',
                    'displayLabel': 'Unknown',
                  },
                ],
              }),
              200,
            ),
          ),
          baseUri: Uri.parse('https://example.test/api/v1/'),
        ),
        _FakeFirebaseGateway(),
      );

      final session = await repository.create(titleId: 'movie-a');

      expect(session.mediaAssetId, 'asset-a');
      expect(session.subtitleTracks.map((track) => track.languageCode), [
        'en',
        'ar',
      ]);
    },
  );

  test('sends only the selected internal caption track ID', () async {
    final client = MockClient((request) async {
      expect(jsonDecode(request.body), {
        'titleId': 'movie-a',
        'quality': 'AUTO',
        'subtitleTrackId': '50000000-0000-4000-8000-000000000001',
      });
      expect(request.body, isNot(contains('languageCode')));
      expect(request.body, isNot(contains('muxAssetId')));
      return _sessionResponse();
    });
    final repository = HttpPlaybackSessionRepository(
      AuthApiClient(
        client: client,
        baseUri: Uri.parse('https://example.test/api/v1/'),
      ),
      _FakeFirebaseGateway(),
    );
    await repository.create(
      titleId: 'movie-a',
      subtitleTrackId: '50000000-0000-4000-8000-000000000001',
    );
  });

  test(
    'forwards an episode selector without exposing a public fallback',
    () async {
      final client = MockClient((request) async {
        expect(jsonDecode(request.body), {
          'titleId': '10000000-0000-4000-8000-000000000001',
          'episodeId': '20000000-0000-4000-8000-000000000001',
          'quality': 'AUTO',
        });
        expect(request.body, isNot(contains('playbackId')));
        expect(request.body, isNot(contains('streamUrl')));
        return http.Response(
          '{"playbackUrl":"https://stream.mux.com/signed.m3u8?token=one-use","expiresAt":"2099-01-01T00:05:00.000Z"}',
          200,
        );
      });
      final repository = HttpPlaybackSessionRepository(
        AuthApiClient(
          client: client,
          baseUri: Uri.parse('https://example.test/api/v1/'),
        ),
        _FakeFirebaseGateway(),
      );

      await repository.create(
        titleId: '10000000-0000-4000-8000-000000000001',
        episodeId: '20000000-0000-4000-8000-000000000001',
      );
    },
  );

  test('one playback API 401 force-refreshes and retries once', () async {
    final firebase = _FakeFirebaseGateway(
      tokenForCurrentRequest: 'cached-token',
      tokenForForcedRefresh: 'fresh-token',
    );
    var requests = 0;
    final repository = HttpPlaybackSessionRepository(
      AuthApiClient(
        client: MockClient((request) async {
          requests++;
          if (requests == 1) {
            expect(request.headers['authorization'], 'Bearer cached-token');
            return _errorResponse(401);
          }
          expect(request.headers['authorization'], 'Bearer fresh-token');
          return _sessionResponse();
        }),
        baseUri: Uri.parse('https://example.test/api/v1/'),
      ),
      firebase,
    );

    final session = await repository.create(titleId: 'movie-1');

    expect(session.playbackUri.host, 'stream.mux.com');
    expect(requests, 2);
    expect(firebase.forceRefreshValues, [false, true]);
  });

  test('classifies a rejected session without exposing the response', () async {
    final firebase = _FakeFirebaseGateway();
    var requests = 0;
    final client = MockClient((_) async {
      requests++;
      return http.Response(
        '{"error":{"code":"UNAUTHORIZED","message":"private-token-value"}}',
        401,
      );
    });
    final repository = HttpPlaybackSessionRepository(
      AuthApiClient(
        client: client,
        baseUri: Uri.parse('https://example.test/api/v1/'),
      ),
      firebase,
    );

    await expectLater(
      repository.create(titleId: 'movie-1'),
      throwsA(
        isA<PlaybackDiagnosticException>()
            .having(
              (failure) => failure.stage,
              'stage',
              PlaybackDiagnosticStage.sessionHttpResponse,
            )
            .having(
              (failure) => failure.safeCode,
              'safe code',
              'SESSION_HTTP_RESPONSE (401)',
            )
            .having(
              (failure) => failure.toString(),
              'sanitized output',
              isNot(contains('private-token-value')),
            ),
      ),
    );
    expect(requests, 2);
    expect(firebase.forceRefreshValues, [false, true]);
  });

  test('playback 403 does not force-refresh Firebase', () async {
    final firebase = _FakeFirebaseGateway();
    final repository = HttpPlaybackSessionRepository(
      AuthApiClient(
        client: MockClient((_) async => _errorResponse(403)),
        baseUri: Uri.parse('https://example.test/api/v1/'),
      ),
      firebase,
    );

    await expectLater(
      repository.create(titleId: 'movie-1'),
      throwsA(
        isA<PlaybackDiagnosticException>().having(
          (failure) => failure.safeCode,
          'safe code',
          'SESSION_HTTP_RESPONSE (403)',
        ),
      ),
    );

    expect(firebase.forceRefreshValues, [false]);
  });

  test('playback network failure does not force-refresh Firebase', () async {
    final firebase = _FakeFirebaseGateway();
    final repository = HttpPlaybackSessionRepository(
      AuthApiClient(
        client: MockClient(
          (_) async => throw http.ClientException('network unavailable'),
        ),
        baseUri: Uri.parse('https://example.test/api/v1/'),
      ),
      firebase,
    );

    await expectLater(
      repository.create(titleId: 'movie-1'),
      throwsA(
        isA<PlaybackDiagnosticException>().having(
          (failure) => failure.safeCode,
          'safe code',
          'SESSION_HTTP_REQUEST (NETWORK)',
        ),
      ),
    );

    expect(firebase.forceRefreshValues, [false]);
  });

  test('classifies malformed successful JSON separately', () async {
    final repository = HttpPlaybackSessionRepository(
      AuthApiClient(
        client: MockClient((_) async => http.Response('not-json', 200)),
        baseUri: Uri.parse('https://example.test/api/v1/'),
      ),
      _FakeFirebaseGateway(),
    );

    await expectLater(
      repository.create(titleId: 'movie-1'),
      throwsA(
        isA<PlaybackDiagnosticException>()
            .having(
              (failure) => failure.stage,
              'stage',
              PlaybackDiagnosticStage.sessionJsonParse,
            )
            .having(
              (failure) => failure.safeCode,
              'safe code',
              'SESSION_JSON_PARSE (200)',
            ),
      ),
    );
  });

  test('diagnostics never retain an arbitrary authentication error', () {
    const failure = AuthApiException(
      code: 'secret-token-value',
      message: 'signed-url-must-not-appear',
    );
    final diagnostic = PlaybackDiagnosticException.fromApiFailure(
      PlaybackDiagnosticStage.firebaseTokenRefresh,
      failure,
    );

    expect(diagnostic.safeCode, 'FIREBASE_TOKEN_REFRESH (UNKNOWN)');
    expect(diagnostic.toString(), isNot(contains('secret-token-value')));
    expect(diagnostic.toString(), isNot(contains('signed-url')));
  });
}

http.Response _sessionResponse() => http.Response(
  '{"playbackUrl":"https://stream.mux.com/signed.m3u8?token=temporary","expiresAt":"2099-01-01T00:05:00.000Z"}',
  200,
);

http.Response _errorResponse(int statusCode) => http.Response(
  '{"error":{"code":"REQUEST_REJECTED","message":"Request failed."}}',
  statusCode,
);

class _FakeFirebaseGateway implements FirebaseAuthGateway {
  _FakeFirebaseGateway({
    this.tokenForCurrentRequest = 'firebase-id-token',
    this.tokenForForcedRefresh = 'firebase-id-token',
  });

  final String tokenForCurrentRequest;
  final String tokenForForcedRefresh;
  final List<bool> forceRefreshValues = [];

  @override
  Future<String> getIdToken({bool forceRefresh = false}) async {
    forceRefreshValues.add(forceRefresh);
    return forceRefresh ? tokenForForcedRefresh : tokenForCurrentRequest;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
