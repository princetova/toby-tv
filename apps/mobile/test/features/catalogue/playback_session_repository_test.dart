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

    expect(firebase.forceRefreshValues, [true]);
    expect(session.playbackUri.queryParameters['token'], 'temporary');
    expect(session.expiresAt, DateTime.parse('2099-01-01T00:05:00.000Z'));
  });

  test(
    'forwards an episode selector without exposing a public fallback',
    () async {
      final client = MockClient((request) async {
        expect(jsonDecode(request.body), {
          'titleId': '10000000-0000-4000-8000-000000000001',
          'episodeId': '20000000-0000-4000-8000-000000000001',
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

  test('classifies a rejected session without exposing the response', () async {
    final client = MockClient(
      (_) async => http.Response(
        '{"error":{"code":"UNAUTHORIZED","message":"private-token-value"}}',
        401,
      ),
    );
    final repository = HttpPlaybackSessionRepository(
      AuthApiClient(
        client: client,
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

class _FakeFirebaseGateway implements FirebaseAuthGateway {
  final List<bool> forceRefreshValues = [];

  @override
  Future<String> getIdToken({bool forceRefresh = false}) async {
    forceRefreshValues.add(forceRefresh);
    return 'firebase-id-token';
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
