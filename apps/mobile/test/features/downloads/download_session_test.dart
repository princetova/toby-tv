import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:toby_tv/features/auth/data/auth_api_client.dart';
import 'package:toby_tv/features/auth/data/firebase_auth_gateway.dart';
import 'package:toby_tv/features/downloads/application/download_session_controller.dart';
import 'package:toby_tv/features/downloads/data/download_session_repository.dart';
import 'package:toby_tv/features/downloads/domain/download_diagnostics.dart';
import 'package:toby_tv/features/downloads/domain/download_session.dart';

const titleId = '10000000-0000-4000-8000-000000000001';
const episodeId = '10000000-0000-4000-8000-000000000002';
final futureExpiry = DateTime.utc(2099);

void main() {
  test('download quality values serialize exactly', () {
    expect(DownloadQuality.values.map((value) => value.apiValue), [
      'DATA_SAVER',
      '480P',
      '720P',
    ]);
    expect(DownloadQuality.values.map((value) => value.label), [
      'Data Saver',
      '480p',
      '720p',
    ]);
  });

  test(
    'repository posts title and quality with current Firebase auth',
    () async {
      final firebase = _FakeFirebaseGateway();
      final client = MockClient((request) async {
        expect(request.method, 'POST');
        expect(request.url.path, '/api/v1/downloads/sessions');
        expect(request.headers['authorization'], 'Bearer firebase-id-token');
        expect(jsonDecode(request.body), {
          'titleId': titleId,
          'quality': '720P',
        });
        return http.Response(
          jsonEncode({
            'status': 'PREPARING',
            'quality': '720P',
            'message': 'Your offline copy is being prepared.',
            'retryAfterSeconds': 5,
          }),
          200,
        );
      });
      final repository = HttpDownloadSessionRepository(
        AuthApiClient(
          client: client,
          baseUri: Uri.parse('https://example.test/api/v1/'),
        ),
        firebase,
      );

      final result = await repository.create(
        titleId: titleId,
        quality: DownloadQuality.p720,
      );

      expect(firebase.forceRefreshValues, [false]);
      expect(result.status, DownloadSessionStatus.preparing);
      expect(result.retryAfterSeconds, 5);
    },
  );

  test(
    'repository posts an episode target without a parent title id',
    () async {
      final repository = HttpDownloadSessionRepository(
        AuthApiClient(
          client: MockClient((request) async {
            expect(jsonDecode(request.body), {
              'episodeId': episodeId,
              'quality': '480P',
            });
            return _preparingResponse(DownloadQuality.p480);
          }),
          baseUri: Uri.parse('https://example.test/api/v1/'),
        ),
        _FakeFirebaseGateway(),
      );

      await expectLater(
        repository.create(episodeId: episodeId, quality: DownloadQuality.p480),
        completion(isA<DownloadSession>()),
      );
    },
  );

  test('one download API 401 force-refreshes and retries once', () async {
    final firebase = _FakeFirebaseGateway(
      tokenForCurrentRequest: 'cached-token',
      tokenForForcedRefresh: 'fresh-token',
    );
    var requests = 0;
    final repository = HttpDownloadSessionRepository(
      AuthApiClient(
        client: MockClient((request) async {
          requests++;
          if (requests == 1) {
            expect(request.headers['authorization'], 'Bearer cached-token');
            return _sessionErrorResponse(401);
          }
          expect(request.headers['authorization'], 'Bearer fresh-token');
          return _preparingResponse(DownloadQuality.p720);
        }),
        baseUri: Uri.parse('https://example.test/api/v1/'),
      ),
      firebase,
    );

    final session = await repository.create(
      titleId: titleId,
      quality: DownloadQuality.p720,
    );

    expect(session.status, DownloadSessionStatus.preparing);
    expect(requests, 2);
    expect(firebase.forceRefreshValues, [false, true]);
  });

  test('a second download API 401 surfaces without looping', () async {
    final firebase = _FakeFirebaseGateway();
    var requests = 0;
    final repository = HttpDownloadSessionRepository(
      AuthApiClient(
        client: MockClient((_) async {
          requests++;
          return _sessionErrorResponse(401);
        }),
        baseUri: Uri.parse('https://example.test/api/v1/'),
      ),
      firebase,
    );

    await expectLater(
      repository.create(titleId: titleId, quality: DownloadQuality.p720),
      throwsA(
        isA<DownloadDiagnosticException>().having(
          (error) => error.code,
          'code',
          DownloadFailureCode.sessionUnauthorized,
        ),
      ),
    );

    expect(requests, 2);
    expect(firebase.forceRefreshValues, [false, true]);
  });

  test('PREPARING polls use current Firebase tokens until READY', () async {
    final firebase = _FakeFirebaseGateway();
    var requests = 0;
    final repository = HttpDownloadSessionRepository(
      AuthApiClient(
        client: MockClient((_) async {
          requests++;
          if (requests < 3) return _preparingResponse(DownloadQuality.p720);
          return http.Response(
            jsonEncode({
              'status': 'READY',
              'quality': '720P',
              'message': 'Ready',
              'downloadUrl':
                  'https://stream.mux.com/protected/720p.mp4?token=temporary',
              'expiresAt': futureExpiry.toIso8601String(),
            }),
            200,
          );
        }),
        baseUri: Uri.parse('https://example.test/api/v1/'),
      ),
      firebase,
    );
    final controller = DownloadSessionController(
      repository: repository,
      delay: (_) async {},
    );
    addTearDown(controller.dispose);

    await controller.prepare(titleId: titleId, quality: DownloadQuality.p720);

    expect(requests, 3);
    expect(firebase.forceRefreshValues, [false, false, false]);
    expect(controller.state.phase, DownloadPreparationPhase.ready);
  });

  test('repository rejects a response for a different quality', () async {
    final repository = HttpDownloadSessionRepository(
      AuthApiClient(
        client: MockClient(
          (_) async => http.Response(
            jsonEncode({
              'status': 'READY',
              'quality': '480P',
              'message': 'Ready',
              'downloadUrl':
                  'https://stream.mux.com/protected/480p.mp4?token=temporary',
              'expiresAt': futureExpiry.toIso8601String(),
            }),
            200,
          ),
        ),
        baseUri: Uri.parse('https://example.test/api/v1/'),
      ),
      _FakeFirebaseGateway(),
    );

    await expectLater(
      repository.create(titleId: titleId, quality: DownloadQuality.p720),
      throwsA(
        isA<DownloadDiagnosticException>().having(
          (error) => error.code,
          'code',
          DownloadFailureCode.sessionResponseInvalid,
        ),
      ),
    );
  });

  for (final entry in const {
    400: DownloadFailureCode.sessionRequestFailed,
    403: DownloadFailureCode.sessionForbidden,
    404: DownloadFailureCode.sessionNotFound,
    409: DownloadFailureCode.sessionRequestFailed,
    422: DownloadFailureCode.sessionRequestFailed,
    429: DownloadFailureCode.sessionRequestFailed,
    503: DownloadFailureCode.sessionServerError,
  }.entries) {
    test('repository safely classifies session HTTP ${entry.key}', () async {
      final firebase = _FakeFirebaseGateway();
      final repository = HttpDownloadSessionRepository(
        AuthApiClient(
          client: MockClient(
            (_) async => http.Response(
              jsonEncode({
                'error': {
                  'code': 'SAFE_TEST_ERROR',
                  'message': 'Request failed.',
                  'details': <dynamic>[],
                },
              }),
              entry.key,
              headers: {'content-type': 'application/json'},
            ),
          ),
          baseUri: Uri.parse('https://example.test/api/v1/'),
        ),
        firebase,
      );

      await expectLater(
        repository.create(titleId: titleId, quality: DownloadQuality.p720),
        throwsA(
          isA<DownloadDiagnosticException>().having(
            (error) => error.code,
            'code',
            entry.value,
          ),
        ),
      );
      expect(firebase.forceRefreshValues, [false]);
    });
  }

  test(
    'safe validation failures retain the API reason for diagnostics',
    () async {
      final repository = HttpDownloadSessionRepository(
        AuthApiClient(
          client: MockClient(
            (_) async => http.Response(
              '{"error":{"code":"DOWNLOAD_QUALITY_UNAVAILABLE","message":"This quality is not available for offline viewing."}}',
              422,
            ),
          ),
          baseUri: Uri.parse('https://example.test/api/v1/'),
        ),
        _FakeFirebaseGateway(),
      );

      await expectLater(
        repository.create(titleId: titleId, quality: DownloadQuality.p720),
        throwsA(
          isA<DownloadDiagnosticException>()
              .having(
                (error) => error.message,
                'message',
                'This quality is not available for offline viewing.',
              )
              .having(
                (error) => error.detail,
                'detail',
                contains('DOWNLOAD_QUALITY_UNAVAILABLE'),
              ),
        ),
      );
    },
  );

  for (final status in const ['UNAVAILABLE', 'FAILED']) {
    test('$status download state does not force-refresh Firebase', () async {
      final firebase = _FakeFirebaseGateway();
      final repository = HttpDownloadSessionRepository(
        AuthApiClient(
          client: MockClient(
            (_) async => http.Response(
              jsonEncode({
                'status': status,
                'quality': '720P',
                'message': 'Not ready',
              }),
              200,
            ),
          ),
          baseUri: Uri.parse('https://example.test/api/v1/'),
        ),
        firebase,
      );

      final session = await repository.create(
        titleId: titleId,
        quality: DownloadQuality.p720,
      );

      expect(
        session.status,
        status == 'FAILED'
            ? DownloadSessionStatus.failed
            : DownloadSessionStatus.unavailable,
      );
      expect(firebase.forceRefreshValues, [false]);
    });
  }

  test(
    'invalid READY response is classified without retaining its URL',
    () async {
      final repository = HttpDownloadSessionRepository(
        AuthApiClient(
          client: MockClient(
            (_) async => http.Response(
              jsonEncode({
                'status': 'READY',
                'quality': '720P',
                'message': 'Ready',
                'downloadUrl': 'https://example.test/video.mp4?private=value',
                'expiresAt': futureExpiry.toIso8601String(),
              }),
              200,
            ),
          ),
          baseUri: Uri.parse('https://example.test/api/v1/'),
        ),
        _FakeFirebaseGateway(),
      );

      await expectLater(
        repository.create(titleId: titleId, quality: DownloadQuality.p720),
        throwsA(
          isA<DownloadDiagnosticException>()
              .having(
                (error) => error.code,
                'code',
                DownloadFailureCode.signedUrlInvalid,
              )
              .having(
                (error) => error.message,
                'message',
                isNot(contains('private=value')),
              ),
        ),
      );
    },
  );

  test('diagnostic URL redaction strips query and fragment', () {
    final redacted = redactDownloadUri(
      Uri.parse(
        'https://stream.mux.com/protected/video.mp4?token=temporary#fragment',
      ),
    );

    expect(redacted, 'https://stream.mux.com/protected/video.mp4');
    expect(redacted, isNot(contains('temporary')));
  });

  for (final value in [
    'http://stream.mux.com/protected/720p.mp4?token=temporary',
    'https://example.test/protected/720p.mp4?token=temporary',
    'https://stream.mux.com/protected/720p.mp4',
  ]) {
    test('READY rejects an unsafe download URL: $value', () {
      expect(
        () => DownloadSession.fromJson({
          'status': 'READY',
          'quality': '720P',
          'message': 'Ready',
          'downloadUrl': value,
          'expiresAt': futureExpiry.toIso8601String(),
        }, now: DateTime.utc(2026)),
        throwsFormatException,
      );
    });
  }

  test('READY rejects an expired URL', () {
    expect(
      () => DownloadSession.fromJson({
        'status': 'READY',
        'quality': '720P',
        'message': 'Ready',
        'downloadUrl':
            'https://stream.mux.com/protected/720p.mp4?token=temporary',
        'expiresAt': '2025-01-01T00:00:00.000Z',
      }, now: DateTime.utc(2026)),
      throwsFormatException,
    );
  });

  test('PREPARING preserves retryAfterSeconds', () {
    final session = DownloadSession.fromJson({
      'status': 'PREPARING',
      'quality': 'DATA_SAVER',
      'message': 'Preparing',
      'retryAfterSeconds': 7,
    });

    expect(session.status, DownloadSessionStatus.preparing);
    expect(session.quality, DownloadQuality.dataSaver);
    expect(session.retryAfterSeconds, 7);
    expect(session.downloadUri, isNull);
  });

  test('PREPARING polls at the server delay and READY stops polling', () async {
    final repository = _QueueRepository([
      session(DownloadSessionStatus.preparing, retryAfterSeconds: 7),
      session(DownloadSessionStatus.ready),
    ]);
    final delays = <Duration>[];
    final controller = DownloadSessionController(
      repository: repository,
      delay: (duration) async => delays.add(duration),
    );
    addTearDown(controller.dispose);

    await controller.prepare(titleId: titleId, quality: DownloadQuality.p720);

    expect(repository.calls, 2);
    expect(delays, [const Duration(seconds: 7)]);
    expect(controller.state.phase, DownloadPreparationPhase.ready);
    expect(controller.state.session?.downloadUri, isNotNull);
  });

  test('READY immediately stops without scheduling a poll', () async {
    final repository = _QueueRepository([session(DownloadSessionStatus.ready)]);
    var delayCalls = 0;
    final controller = DownloadSessionController(
      repository: repository,
      delay: (_) async => delayCalls += 1,
    );
    addTearDown(controller.dispose);

    await controller.prepare(titleId: titleId, quality: DownloadQuality.p480);

    expect(repository.calls, 1);
    expect(delayCalls, 0);
    expect(controller.state.phase, DownloadPreparationPhase.ready);
  });

  test(
    'PREPARING budget expiry stops without failure and retry checks again',
    () async {
      final repository = _QueueRepository([
        session(DownloadSessionStatus.preparing, retryAfterSeconds: 7),
        session(DownloadSessionStatus.preparing, retryAfterSeconds: 7),
        session(DownloadSessionStatus.ready),
      ]);
      var elapsed = Duration.zero;
      final delays = <Duration>[];
      final controller = DownloadSessionController(
        repository: repository,
        preparationBudget: const Duration(seconds: 10),
        elapsed: () => elapsed,
        delay: (duration) async {
          delays.add(duration);
          elapsed += duration;
        },
      );
      addTearDown(controller.dispose);

      await controller.prepare(titleId: titleId, quality: DownloadQuality.p720);

      expect(repository.calls, 2);
      expect(delays, const [Duration(seconds: 7), Duration(seconds: 7)]);
      expect(controller.state.phase, DownloadPreparationPhase.checkAgain);
      expect(
        controller.state.failureCode,
        DownloadFailureCode.renditionPreparingTimeout,
      );
      expect(controller.state.phase, isNot(DownloadPreparationPhase.failed));
      expect(controller.state.canRetry, isTrue);
      expect(
        controller.state.message,
        'Your download is still being prepared. Check again.',
      );

      await controller.retry();

      expect(repository.calls, 3);
      expect(controller.state.phase, DownloadPreparationPhase.ready);
    },
  );

  test('FAILED stops and exposes one explicit retry path', () async {
    final repository = _QueueRepository([
      session(DownloadSessionStatus.failed),
      session(DownloadSessionStatus.ready),
    ]);
    final controller = DownloadSessionController(repository: repository);
    addTearDown(controller.dispose);

    await controller.prepare(
      titleId: titleId,
      quality: DownloadQuality.dataSaver,
    );
    expect(repository.calls, 1);
    expect(controller.state.phase, DownloadPreparationPhase.failed);
    expect(
      controller.state.failureCode,
      DownloadFailureCode.renditionPreparationFailed,
    );
    expect(controller.state.canRetry, isTrue);

    await controller.retry();
    expect(repository.calls, 2);
    expect(controller.state.phase, DownloadPreparationPhase.ready);
  });

  test('UNAVAILABLE stops without scheduling another request', () async {
    final repository = _QueueRepository([
      session(DownloadSessionStatus.unavailable),
    ]);
    var delayCalls = 0;
    final controller = DownloadSessionController(
      repository: repository,
      delay: (_) async => delayCalls += 1,
    );
    addTearDown(controller.dispose);

    await controller.prepare(titleId: titleId, quality: DownloadQuality.p720);

    expect(repository.calls, 1);
    expect(delayCalls, 0);
    expect(controller.state.phase, DownloadPreparationPhase.unavailable);
    expect(
      controller.state.failureCode,
      DownloadFailureCode.renditionUnavailable,
    );
    expect(controller.state.canRetry, isFalse);
  });

  test('disposing during PREPARING prevents future polling', () async {
    final repository = _QueueRepository([
      session(DownloadSessionStatus.preparing),
      session(DownloadSessionStatus.ready),
    ]);
    final delayStarted = Completer<void>();
    final releaseDelay = Completer<void>();
    final controller = DownloadSessionController(
      repository: repository,
      delay: (_) {
        delayStarted.complete();
        return releaseDelay.future;
      },
    );

    final work = controller.prepare(
      titleId: titleId,
      quality: DownloadQuality.p720,
    );
    await delayStarted.future;
    final stateBeforeDispose = controller.state;
    controller.dispose();
    releaseDelay.complete();
    await work;

    expect(repository.calls, 1);
    expect(controller.state, same(stateBeforeDispose));
  });
}

DownloadSession session(
  DownloadSessionStatus status, {
  int? retryAfterSeconds,
}) => DownloadSession(
  status: status,
  quality: DownloadQuality.p720,
  message: switch (status) {
    DownloadSessionStatus.preparing => 'Preparing',
    DownloadSessionStatus.ready => 'Ready',
    DownloadSessionStatus.failed => 'Failed',
    DownloadSessionStatus.unavailable => 'Unavailable',
  },
  retryAfterSeconds: retryAfterSeconds,
  downloadUri: status == DownloadSessionStatus.ready
      ? Uri.parse('https://stream.mux.com/protected/720p.mp4?token=temporary')
      : null,
  expiresAt: status == DownloadSessionStatus.ready ? futureExpiry : null,
);

class _QueueRepository implements DownloadSessionRepository {
  _QueueRepository(this.responses);

  final List<DownloadSession> responses;
  int calls = 0;

  @override
  Future<DownloadSession> create({
    String? titleId,
    String? episodeId,
    required DownloadQuality quality,
  }) async {
    calls += 1;
    return responses.removeAt(0);
  }
}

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

http.Response _sessionErrorResponse(int statusCode) => http.Response(
  '{"error":{"code":"REQUEST_REJECTED","message":"Request failed."}}',
  statusCode,
);

http.Response _preparingResponse(DownloadQuality quality) => http.Response(
  jsonEncode({
    'status': 'PREPARING',
    'quality': quality.apiValue,
    'message': 'Your offline copy is being prepared.',
    'retryAfterSeconds': 5,
  }),
  200,
);
