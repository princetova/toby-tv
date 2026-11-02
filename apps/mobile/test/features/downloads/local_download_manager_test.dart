import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:toby_tv/features/auth/application/auth_controller.dart';
import 'package:toby_tv/features/auth/domain/auth_models.dart';
import 'package:toby_tv/features/downloads/application/download_session_controller.dart';
import 'package:toby_tv/features/downloads/application/local_download_manager.dart';
import 'package:toby_tv/features/downloads/data/download_session_repository.dart';
import 'package:toby_tv/features/downloads/data/download_transport.dart';
import 'package:toby_tv/features/downloads/data/download_transport_failure.dart';
import 'package:toby_tv/features/downloads/data/download_transport_failure_classifier.dart';
import 'package:toby_tv/features/downloads/data/local_download_store.dart';
import 'package:toby_tv/features/downloads/data/local_download_store_io.dart';
import 'package:toby_tv/features/downloads/data/local_download_store_stub.dart';
import 'package:toby_tv/features/downloads/domain/download_diagnostics.dart';
import 'package:toby_tv/features/downloads/domain/download_session.dart';
import 'package:toby_tv/features/downloads/domain/local_download.dart';

const titleId = '10000000-0000-4000-8000-000000000001';
const title = 'Offline Test Movie';
const downloadOwner = LocalDownloadOwnerScope(accountId: 'account-a');
const otherDownloadOwner = LocalDownloadOwnerScope(accountId: 'account-b');

final _testDownloadOwnerProvider =
    NotifierProvider<_TestDownloadOwner, LocalDownloadOwnerScope?>(
      _TestDownloadOwner.new,
    );

String downloadId(DownloadQuality quality) =>
    LocalDownloadRecord.ownedId(downloadOwner, titleId, quality);

void main() {
  test(
    'download owner scope follows the authenticated TOBY TV account online and offline',
    () async {
      final auth = _OwnerAuthController(
        const AuthState.authenticated(
          AuthUser(
            id: 'account-a',
            displayName: 'Account A',
            email: 'account-a@example.invalid',
          ),
        ),
      );
      final container = ProviderContainer(
        overrides: [authControllerProvider.overrideWith(() => auth)],
      );
      addTearDown(container.dispose);
      await container.read(authControllerProvider.future);

      expect(container.read(localDownloadOwnerScopeProvider), downloadOwner);
      auth.setAuthState(
        const AuthState.authenticated(
          AuthUser(
            id: 'account-a',
            displayName: 'Account A',
            email: 'account-a@example.invalid',
          ),
          isOffline: true,
        ),
      );
      expect(container.read(localDownloadOwnerScopeProvider), downloadOwner);
      auth.setAuthState(const AuthState.unauthenticated());
      expect(container.read(localDownloadOwnerScopeProvider), isNull);
    },
  );

  test(
    'stream transport writes chunks without buffering or Firebase headers',
    () async {
      final sink = _MemorySink();
      late http.BaseRequest captured;
      final transport = HttpDownloadTransport(
        clientFactory: () => _StreamingClient((request) {
          captured = request;
          return http.StreamedResponse(
            Stream.fromIterable(const [
              [1, 2],
              [3, 4, 5],
              [6],
            ]),
            200,
            contentLength: 6,
          );
        }),
      );

      final result = await transport.transfer(
        uri: readySession().downloadUri!,
        sink: sink,
        cancellation: DownloadCancellation(),
        onProgress: (_, _) {},
      );

      expect(sink.writes.map((bytes) => bytes.length), [2, 3, 1]);
      expect(result.bytesReceived, 6);
      expect(captured.headers.containsKey('authorization'), isFalse);
      expect(captured.followRedirects, isTrue);
      expect(captured.maxRedirects, 8);
    },
  );

  for (final entry in const {
    401: DownloadFailureCode.transferHttp401,
    403: DownloadFailureCode.transferHttp403,
    404: DownloadFailureCode.transferHttp404,
    503: DownloadFailureCode.transferHttp5xx,
  }.entries) {
    test(
      'transport classifies HTTP ${entry.key} without exposing URL',
      () async {
        final transport = HttpDownloadTransport(
          clientFactory: () => _StreamingClient(
            (_) => http.StreamedResponse(const Stream.empty(), entry.key),
          ),
        );

        await expectLater(
          transport.transfer(
            uri: readySession().downloadUri!,
            sink: _MemorySink(),
            cancellation: DownloadCancellation(),
            onProgress: (_, _) {},
          ),
          throwsA(
            isA<DownloadTransferException>()
                .having((error) => error.code, 'code', entry.value)
                .having(
                  (error) => error.message,
                  'message',
                  isNot(contains('token=')),
                )
                .having(
                  (error) => error.detail,
                  'detail',
                  allOf(
                    contains('HTTP ${entry.key}'),
                    isNot(contains('token=')),
                  ),
                ),
          ),
        );
      },
    );
  }

  test(
    'transport distinguishes local sink writes from connection failures',
    () async {
      final transport = HttpDownloadTransport(
        clientFactory: () => _StreamingClient(
          (_) => http.StreamedResponse(
            Stream.fromIterable(const [
              [1, 2, 3],
            ]),
            200,
            contentLength: 3,
          ),
        ),
      );

      await expectLater(
        transport.transfer(
          uri: readySession().downloadUri!,
          sink: _FailingSink(),
          cancellation: DownloadCancellation(),
          onProgress: (_, _) {},
        ),
        throwsA(
          isA<DownloadTransferException>().having(
            (error) => error.code,
            'code',
            DownloadFailureCode.localFileWriteFailed,
          ),
        ),
      );
    },
  );

  for (final entry in <(Object, DownloadFailureCode)>[
    (
      const SocketException('Failed host lookup: stream.mux.com'),
      DownloadFailureCode.transferDnsFailed,
    ),
    (
      const SocketException('Connection reset by peer'),
      DownloadFailureCode.transferConnectionReset,
    ),
    (
      const SocketException(
        'Connection closed before full header was received',
      ),
      DownloadFailureCode.transferConnectionClosed,
    ),
    (
      const SocketException('Network is unreachable'),
      DownloadFailureCode.transferSocketFailed,
    ),
    (
      const HandshakeException('CERTIFICATE_VERIFY_FAILED'),
      DownloadFailureCode.transferTlsFailed,
    ),
    (
      TimeoutException('Connection timed out'),
      DownloadFailureCode.transferConnectTimeout,
    ),
  ]) {
    test('transport classifies ${entry.$2.wireValue}', () {
      final failure = classifyDownloadTransportFailure(
        entry.$1,
        phase: DownloadTransferPhase.connecting,
      );

      expect(failure.code, entry.$2);
      expect(failure.detail, isNotNull);
      expect(failure.detail, isNot(contains('token=')));
    });
  }

  test('transport redacts signed URLs and credentials from client errors', () {
    final failure = classifyDownloadTransportFailure(
      http.ClientException(
        'Request failed for '
        'https://stream.mux.com/protected/movie.mp4?token=secret-token '
        'authorization=Bearer-secret',
        Uri.parse(
          'https://stream.mux.com/protected/movie.mp4?token=secret-token',
        ),
      ),
      phase: DownloadTransferPhase.connecting,
    );

    expect(failure.code, DownloadFailureCode.transferHttpClientFailed);
    expect(failure.detail, contains('[redacted-url]'));
    expect(failure.detail, isNot(contains('secret-token')));
    expect(failure.detail, isNot(contains('/protected/movie.mp4')));
  });

  test(
    'response stream socket reset is classified without exposing URL',
    () async {
      final transport = HttpDownloadTransport(
        clientFactory: () => _StreamingClient(
          (_) => http.StreamedResponse(
            Stream<List<int>>.error(
              const SocketException('Connection reset by peer'),
            ),
            200,
          ),
        ),
      );

      await expectLater(
        transport.transfer(
          uri: readySession().downloadUri!,
          sink: _MemorySink(),
          cancellation: DownloadCancellation(),
          onProgress: (_, _) {},
        ),
        throwsA(
          isA<DownloadTransferException>()
              .having(
                (error) => error.code,
                'code',
                DownloadFailureCode.transferConnectionReset,
              )
              .having(
                (error) => error.detail,
                'detail',
                'SocketException: Connection reset by peer',
              ),
        ),
      );
    },
  );

  test(
    'successful transfer promotes part, persists record and progress',
    () async {
      final fixture = await _Fixture.create(
        transport: _ChunkTransport(const [
          [1, 2],
          [3, 4],
        ]),
      );
      addTearDown(fixture.close);
      final progress = <double>[];
      fixture.container.listen(localDownloadManagerProvider, (_, next) {
        if (next.records.isNotEmpty) progress.add(next.records.first.progress);
      });

      await fixture.manager.start(
        titleId: titleId,
        title: title,
        quality: DownloadQuality.dataSaver,
        authorizedSession: readySession(quality: DownloadQuality.dataSaver),
      );

      final record = fixture.state.records.single;
      expect(record.status, LocalDownloadStatus.complete);
      expect(record.progress, 1);
      expect(progress.any((value) => value > 0 && value < 1), isTrue);
      expect(await File(record.localFilePath!).exists(), isTrue);
      expect(
        fixture.root.listSync().whereType<File>().any(
          (file) => file.path.endsWith('.part'),
        ),
        isFalse,
      );
      final persisted = await fixture.store.load();
      expect(persisted.single.status, LocalDownloadStatus.complete);
      final manifest = await File(
        '${fixture.root.path}${Platform.pathSeparator}offline_movies${Platform.pathSeparator}downloads.json',
      ).readAsString();
      expect(manifest, isNot(contains('token=')));
      expect(manifest, isNot(contains('stream.mux.com')));
    },
  );

  test('episode downloads are isolated by their concrete episode id', () async {
    final fixture = await _Fixture.create(
      transport: _ChunkTransport(const [
        [1, 2],
      ]),
    );
    addTearDown(fixture.close);

    await fixture.manager.start(
      titleId: titleId,
      title: 'Pilot',
      episodeId: 'episode-1',
      seriesTitle: 'Offline Test Series',
      seasonNumber: 1,
      episodeNumber: 1,
      runtimeMinutes: 44,
      quality: DownloadQuality.p720,
      authorizedSession: readySession(),
    );
    await fixture.manager.start(
      titleId: titleId,
      title: 'Second episode',
      episodeId: 'episode-2',
      seriesTitle: 'Offline Test Series',
      seasonNumber: 1,
      episodeNumber: 2,
      runtimeMinutes: 45,
      quality: DownloadQuality.p720,
      authorizedSession: readySession(),
    );

    final records = fixture.state.records;
    expect(
      records.map((record) => record.episodeId),
      containsAll(['episode-1', 'episode-2']),
    );
    final first = records.singleWhere(
      (record) => record.episodeId == 'episode-1',
    );
    final second = records.singleWhere(
      (record) => record.episodeId == 'episode-2',
    );
    expect(first.id, isNot(second.id));
    await fixture.manager.delete(first.id);
    expect(fixture.state.records.single.id, second.id);
  });

  for (final quality in [DownloadQuality.p480, DownloadQuality.p720]) {
    test(
      '${quality.label} connection closure resumes with Range and completes',
      () async {
        final transport = _PartialThenResumeTransport();
        final sessions = _SessionRepository([
          readySession(quality: quality),
          readySession(quality: quality),
        ]);
        final fixture = await _Fixture.create(
          transport: transport,
          sessions: sessions,
          transferRetryDelay: (_) async {},
        );
        addTearDown(fixture.close);
        final observedBytes = <int>[];
        fixture.container.listen(localDownloadManagerProvider, (_, next) {
          if (next.records.isNotEmpty) {
            observedBytes.add(next.records.first.bytesReceived);
          }
        });

        await fixture.manager.start(
          titleId: titleId,
          title: title,
          quality: quality,
        );

        final record = fixture.state.records.single;
        expect(record.status, LocalDownloadStatus.complete);
        expect(record.quality, quality);
        expect(transport.offsets, [0, 3]);
        expect(
          sessions.calls,
          2,
          reason: 'resume must use fresh authorization',
        );
        final firstPartial = observedBytes.indexOf(3);
        expect(firstPartial, greaterThanOrEqualTo(0));
        expect(
          observedBytes.skip(firstPartial),
          everyElement(greaterThanOrEqualTo(3)),
        );
        expect(await File(record.localFilePath!).readAsBytes(), [
          1,
          2,
          3,
          4,
          5,
          6,
        ]);
      },
    );
  }

  test('range ignored during resume truncates before full restart', () async {
    final root = await Directory.systemTemp.createTemp('toby-download-test-');
    addTearDown(() => root.delete(recursive: true));
    final store = IoLocalDownloadStore(root: root);
    final failed = record(
      status: LocalDownloadStatus.failed,
    ).copyWith(bytesReceived: 3, totalBytes: 6, progress: .5);
    final part = await store.openPart(failed.id);
    await part.add([9, 9, 9]);
    await part.close();
    await store.save([failed]);
    final transport = _RangeIgnoredThenFullTransport();
    final sessions = _SessionRepository([readySession(), readySession()]);
    final fixture = await _Fixture.create(
      root: root,
      store: store,
      transport: transport,
      sessions: sessions,
      transferRetryDelay: (_) async {},
    );
    addTearDown(fixture.disposeContainer);

    await fixture.manager.retry(failed.id);

    final completed = fixture.state.records.single;
    expect(completed.status, LocalDownloadStatus.complete);
    expect(transport.offsets, [3, 0]);
    expect(await File(completed.localFilePath!).readAsBytes(), [
      1,
      2,
      3,
      4,
      5,
      6,
    ]);
  });

  test(
    'native part sink applies back-pressure during large transfers',
    () async {
      final root = await Directory.systemTemp.createTemp('toby-download-test-');
      addTearDown(() => root.delete(recursive: true));
      final store = IoLocalDownloadStore(root: root);
      final sink = await store.openPart('large-transfer');
      final chunk = List<int>.filled(128 * 1024, 7);

      await sink.add(chunk);
      await sink.add(chunk);
      expect(await store.partLength('large-transfer'), 2 * chunk.length);

      await sink.close();
      expect(await store.partLength('large-transfer'), 2 * chunk.length);
    },
  );

  test('bounded transient failures preserve partial bytes for Retry', () async {
    final transport = _AlwaysClosingTransport();
    final sessions = _SessionRepository(
      List.generate(4, (_) => readySession()),
    );
    final fixture = await _Fixture.create(
      transport: transport,
      sessions: sessions,
      transferRetryDelay: (_) async {},
    );
    addTearDown(fixture.close);

    await fixture.manager.start(
      titleId: titleId,
      title: title,
      quality: DownloadQuality.p720,
    );

    final failed = fixture.state.records.single;
    expect(transport.calls, 4);
    expect(sessions.calls, 4);
    expect(failed.status, LocalDownloadStatus.failed);
    expect(failed.failureCode, DownloadFailureCode.transferConnectionClosed);
    expect(failed.bytesReceived, 4);
    expect(await fixture.store.partLength(failed.id), 4);
    expect(failed.localFilePath, isNull);
  });

  test('cancellation during backoff prevents automatic retry', () async {
    final delay = _ControlledRetryDelay();
    final transport = _AlwaysClosingTransport();
    final sessions = _SessionRepository([readySession(), readySession()]);
    final fixture = await _Fixture.create(
      transport: transport,
      sessions: sessions,
      transferRetryDelay: delay.call,
    );
    addTearDown(fixture.close);
    final id = downloadId(DownloadQuality.p720);

    final work = fixture.manager.start(
      titleId: titleId,
      title: title,
      quality: DownloadQuality.p720,
    );
    await delay.started.future;
    await fixture.manager.cancel(id);
    await work;

    expect(transport.calls, 1);
    expect(sessions.calls, 1);
    expect(await fixture.store.partLength(id), 0);
  });

  for (final entry in const {
    DownloadFailureCode.transferHttp401: 2,
    DownloadFailureCode.transferHttp403: 2,
    DownloadFailureCode.transferHttp404: 1,
  }.entries) {
    test(
      '${entry.key.wireValue} uses only the safe authorization policy',
      () async {
        final transport = _CodeFailureTransport(entry.key);
        final sessions = _SessionRepository(
          List.generate(entry.value, (_) => readySession()),
        );
        final fixture = await _Fixture.create(
          transport: transport,
          sessions: sessions,
          transferRetryDelay: (_) async {},
        );
        addTearDown(fixture.close);

        await fixture.manager.start(
          titleId: titleId,
          title: title,
          quality: DownloadQuality.p720,
        );

        expect(transport.calls, entry.value);
        expect(sessions.calls, entry.value);
        expect(fixture.state.records.single.failureCode, entry.key);
      },
    );
  }

  test('final byte mismatch never promotes the partial file', () async {
    final fixture = await _Fixture.create(
      transport: const _MismatchedResultTransport(),
      transferMaxAttempts: 1,
    );
    addTearDown(fixture.close);

    await fixture.manager.start(
      titleId: titleId,
      title: title,
      quality: DownloadQuality.p720,
      authorizedSession: readySession(),
    );

    final failed = fixture.state.records.single;
    expect(failed.status, LocalDownloadStatus.failed);
    expect(failed.failureCode, DownloadFailureCode.transferLengthMismatch);
    expect(failed.localFilePath, isNull);
    expect(await fixture.store.partLength(failed.id), 2);
  });

  test('cancel removes partial data and leaves a retryable record', () async {
    final transport = _ControlledTransport();
    final fixture = await _Fixture.create(transport: transport);
    addTearDown(fixture.close);

    final work = fixture.manager.start(
      titleId: titleId,
      title: title,
      quality: DownloadQuality.p480,
      authorizedSession: readySession(quality: DownloadQuality.p480),
    );
    await transport.started.future;
    await fixture.manager.cancel(downloadId(DownloadQuality.p480));
    await work;

    final record = fixture.state.records.single;
    expect(record.status, LocalDownloadStatus.failed);
    expect(record.failureMessage, contains('cancelled'));
    expect(
      fixture.root
          .listSync(recursive: true)
          .whereType<File>()
          .any((file) => file.path.endsWith('.part')),
      isFalse,
    );
  });

  test(
    'validated 206 response appends from the requested byte offset',
    () async {
      late http.BaseRequest captured;
      final sink = _MemorySink();
      final transport = HttpDownloadTransport(
        clientFactory: () => _StreamingClient((request) {
          captured = request;
          return http.StreamedResponse(
            Stream.fromIterable(const [
              [4, 5, 6],
            ]),
            206,
            contentLength: 3,
            headers: const {'content-range': 'bytes 3-5/6'},
          );
        }),
      );

      final result = await transport.transfer(
        uri: readySession().downloadUri!,
        sink: sink,
        cancellation: DownloadCancellation(),
        startOffset: 3,
        onProgress: (_, _) {},
      );

      expect(captured.headers['range'], 'bytes=3-');
      expect(sink.writes, const [
        [4, 5, 6],
      ]);
      expect(result.bytesReceived, 6);
      expect(result.totalBytes, 6);
    },
  );

  test(
    'range ignored with 200 requests a safe restart before writing',
    () async {
      final sink = _MemorySink();
      final transport = HttpDownloadTransport(
        clientFactory: () => _StreamingClient(
          (_) => http.StreamedResponse(
            Stream.fromIterable(const [
              [1, 2, 3, 4, 5, 6],
            ]),
            200,
            contentLength: 6,
          ),
        ),
      );

      await expectLater(
        transport.transfer(
          uri: readySession().downloadUri!,
          sink: sink,
          cancellation: DownloadCancellation(),
          startOffset: 3,
          onProgress: (_, _) {},
        ),
        throwsA(isA<DownloadRangeRestartException>()),
      );
      expect(sink.writes, isEmpty);
    },
  );

  test('wrong Content-Range offset never appends', () async {
    final sink = _MemorySink();
    final transport = HttpDownloadTransport(
      clientFactory: () => _StreamingClient(
        (_) => http.StreamedResponse(
          Stream.fromIterable(const [
            [4, 5, 6],
          ]),
          206,
          contentLength: 3,
          headers: const {'content-range': 'bytes 2-4/6'},
        ),
      ),
    );

    await expectLater(
      transport.transfer(
        uri: readySession().downloadUri!,
        sink: sink,
        cancellation: DownloadCancellation(),
        startOffset: 3,
        onProgress: (_, _) {},
      ),
      throwsA(isA<DownloadRangeRestartException>()),
    );
    expect(sink.writes, isEmpty);
  });

  test('failed HTTP removes partial file', () async {
    final fixture = await _Fixture.create(
      transport: HttpDownloadTransport(
        clientFactory: () => _StreamingClient(
          (_) => http.StreamedResponse(const Stream.empty(), 503),
        ),
      ),
      transferMaxAttempts: 1,
    );
    addTearDown(fixture.close);

    await fixture.manager.start(
      titleId: titleId,
      title: title,
      quality: DownloadQuality.p720,
      authorizedSession: readySession(),
    );

    expect(fixture.state.records.single.status, LocalDownloadStatus.failed);
    expect(
      fixture.state.records.single.failureCode,
      DownloadFailureCode.transferHttp5xx,
    );
    expect(
      (await fixture.store.load()).single.failureCode,
      DownloadFailureCode.transferHttp5xx,
    );
    expect(
      fixture.root
          .listSync(recursive: true)
          .whereType<File>()
          .any((file) => file.path.endsWith('.part')),
      isFalse,
    );
  });

  test(
    'safe transport detail is persisted for physical debug diagnosis',
    () async {
      final fixture = await _Fixture.create(
        transport: const _DiagnosticFailureTransport(),
        transferMaxAttempts: 1,
      );
      addTearDown(fixture.close);

      await fixture.manager.start(
        titleId: titleId,
        title: title,
        quality: DownloadQuality.p720,
        authorizedSession: readySession(),
      );

      final record = fixture.state.records.single;
      expect(record.status, LocalDownloadStatus.failed);
      expect(record.failureCode, DownloadFailureCode.transferConnectionReset);
      expect(record.failureDetail, 'SocketException: Connection reset by peer');
      final persisted = (await fixture.store.load()).single;
      expect(persisted.failureCode, record.failureCode);
      expect(persisted.failureDetail, record.failureDetail);
    },
  );

  test('retry requests a fresh authorization and starts from zero', () async {
    final transport = _SequenceTransport();
    final sessions = _SessionRepository([readySession(), readySession()]);
    final fixture = await _Fixture.create(
      transport: transport,
      sessions: sessions,
    );
    addTearDown(fixture.close);
    final id = downloadId(DownloadQuality.p720);

    await fixture.manager.start(
      titleId: titleId,
      title: title,
      quality: DownloadQuality.p720,
    );
    expect(fixture.state.records.single.status, LocalDownloadStatus.failed);
    expect(
      fixture.state.records.single.failureCode,
      DownloadFailureCode.unknownDownloadFailure,
    );

    await fixture.manager.retry(id);

    expect(sessions.calls, 2);
    expect(transport.calls, 2);
    expect(fixture.state.records.single.status, LocalDownloadStatus.complete);
    expect(fixture.state.records.single.failureCode, isNull);
  });

  test('expired READY authorization is refreshed before transfer', () async {
    final sessions = _SessionRepository([readySession()]);
    final fixture = await _Fixture.create(sessions: sessions);
    addTearDown(fixture.close);

    await fixture.manager.start(
      titleId: titleId,
      title: title,
      quality: DownloadQuality.p720,
      authorizedSession: readySession(
        expiresAt: DateTime.now().subtract(const Duration(seconds: 1)),
      ),
    );

    expect(sessions.calls, 1);
    expect(fixture.state.records.single.status, LocalDownloadStatus.complete);
  });

  test('duplicate starts share one active transfer', () async {
    final transport = _ControlledTransport();
    final fixture = await _Fixture.create(transport: transport);
    addTearDown(fixture.close);

    final first = fixture.manager.start(
      titleId: titleId,
      title: title,
      quality: DownloadQuality.p480,
      authorizedSession: readySession(quality: DownloadQuality.p480),
    );
    final second = fixture.manager.start(
      titleId: titleId,
      title: title,
      quality: DownloadQuality.p480,
      authorizedSession: readySession(quality: DownloadQuality.p480),
    );

    expect(identical(first, second), isTrue);
    await transport.started.future;
    await fixture.manager.cancel(downloadId(DownloadQuality.p480));
    await first;
    expect(transport.calls, 1);
  });

  test(
    'different qualities retain distinct truthful download records',
    () async {
      final fixture = await _Fixture.create();
      addTearDown(fixture.close);

      for (final quality in [DownloadQuality.p480, DownloadQuality.p720]) {
        await fixture.manager.start(
          titleId: titleId,
          title: title,
          quality: quality,
          authorizedSession: readySession(quality: quality),
        );
      }

      final records = fixture.state.records;
      expect(records, hasLength(2));
      expect(records.map((record) => record.quality).toSet(), {
        DownloadQuality.p480,
        DownloadQuality.p720,
      });
      expect(records.map((record) => record.id).toSet(), hasLength(2));
      expect(
        records.every(
          (record) => record.status == LocalDownloadStatus.complete,
        ),
        isTrue,
      );
    },
  );

  test('mismatched READY quality fails closed before transfer', () async {
    final transport = _ChunkTransport(const [
      [1, 2, 3],
    ]);
    final fixture = await _Fixture.create(
      transport: transport,
      sessions: _SessionRepository([
        readySession(quality: DownloadQuality.p480),
      ]),
    );
    addTearDown(fixture.close);

    await fixture.manager.start(
      titleId: titleId,
      title: title,
      quality: DownloadQuality.p720,
    );

    final record = fixture.state.records.single;
    expect(record.quality, DownloadQuality.p720);
    expect(record.status, LocalDownloadStatus.failed);
    expect(record.failureCode, DownloadFailureCode.sessionResponseInvalid);
    expect(transport.calls, 0);
  });

  test(
    'intent is immediate then preparation transitions through transfer',
    () async {
      final sessions = _ControlledSessionRepository();
      final transport = _GatedCompletionTransport();
      final fixture = await _Fixture.create(
        sessions: sessions,
        transport: transport,
      );
      addTearDown(fixture.close);

      final work = fixture.manager.start(
        titleId: titleId,
        title: title,
        quality: DownloadQuality.p720,
      );

      expect(fixture.state.records.single.status, LocalDownloadStatus.queued);
      await sessions.requested.future;
      sessions.complete(readySession());
      await transport.started.future;
      expect(
        fixture.state.records.single.status,
        LocalDownloadStatus.downloading,
      );

      transport.release.complete();
      await work;
      expect(fixture.state.records.single.status, LocalDownloadStatus.complete);
    },
  );

  test('backend preparation failure remains visible and retryable', () async {
    final sessions = _SessionRepository([
      DownloadSession(
        status: DownloadSessionStatus.failed,
        quality: DownloadQuality.p720,
        message: 'Preparation failed. Try again.',
      ),
    ]);
    final fixture = await _Fixture.create(sessions: sessions);
    addTearDown(fixture.close);

    await fixture.manager.start(
      titleId: titleId,
      title: title,
      quality: DownloadQuality.p720,
    );

    expect(fixture.state.records.single.status, LocalDownloadStatus.failed);
    expect(fixture.state.records.single.failureMessage, contains('failed'));
    expect(
      fixture.state.records.single.failureCode,
      DownloadFailureCode.renditionPreparationFailed,
    );
  });

  test(
    'local preparation budget pauses truthfully and Check again resumes',
    () async {
      var elapsed = Duration.zero;
      final sessions = _SessionRepository([
        const DownloadSession(
          status: DownloadSessionStatus.preparing,
          quality: DownloadQuality.p720,
          message: 'Preparing',
          retryAfterSeconds: 5,
        ),
        readySession(),
      ]);
      final fixture = await _Fixture.create(
        sessions: sessions,
        preparationBudget: const Duration(seconds: 2),
        pollClock: () => elapsed,
        pollDelay: (duration) async => elapsed += duration,
      );
      addTearDown(fixture.close);
      final id = downloadId(DownloadQuality.p720);

      await fixture.manager.start(
        titleId: titleId,
        title: title,
        quality: DownloadQuality.p720,
      );
      expect(
        fixture.state.records.single.status,
        LocalDownloadStatus.checkAgain,
      );
      expect(
        fixture.state.records.single.failureCode,
        DownloadFailureCode.renditionPreparingTimeout,
      );

      await fixture.manager.retry(id);
      expect(sessions.calls, 2);
      expect(fixture.state.records.single.status, LocalDownloadStatus.complete);
    },
  );

  test(
    'repeated PREPARING responses poll and expose safe attempt counts',
    () async {
      final observedDetails = <String>[];
      final sessions = _SessionRepository([
        const DownloadSession(
          status: DownloadSessionStatus.preparing,
          quality: DownloadQuality.p480,
          message: 'Preparing',
          retryAfterSeconds: 1,
        ),
        const DownloadSession(
          status: DownloadSessionStatus.preparing,
          quality: DownloadQuality.p480,
          message: 'Preparing',
          retryAfterSeconds: 1,
        ),
        readySession(quality: DownloadQuality.p480),
      ]);
      final fixture = await _Fixture.create(
        sessions: sessions,
        pollDelay: (_) async {},
      );
      addTearDown(fixture.close);
      fixture.container.listen(localDownloadManagerProvider, (_, next) {
        if (next.records.isEmpty) return;
        final record = next.records.single;
        if (record.failureCode == DownloadFailureCode.renditionPreparing &&
            record.failureDetail != null) {
          observedDetails.add(record.failureDetail!);
        }
      });

      await fixture.manager.start(
        titleId: titleId,
        title: title,
        quality: DownloadQuality.p480,
      );

      expect(sessions.calls, 3);
      expect(observedDetails, [
        'Requested: 480p · Poll attempts: 1',
        'Requested: 480p · Poll attempts: 2',
      ]);
      expect(fixture.state.records.single.status, LocalDownloadStatus.complete);
      expect(fixture.state.records.single.failureCode, isNull);
    },
  );

  test('startup converts stale downloading state to interrupted', () async {
    final root = await Directory.systemTemp.createTemp('toby-download-test-');
    addTearDown(() => root.delete(recursive: true));
    final store = IoLocalDownloadStore(root: root);
    final stale = record(status: LocalDownloadStatus.downloading);
    final part = await store.openPart(stale.id);
    await part.add([1, 2, 3]);
    await part.close();
    await store.save([stale]);
    final transport = _PartialThenResumeTransport();
    final fixture = await _Fixture.create(
      root: root,
      store: store,
      transport: transport,
      sessions: _SessionRepository([readySession()]),
      transferRetryDelay: (_) async {},
    );
    addTearDown(fixture.disposeContainer);

    final restored = fixture.state.records.single;
    expect(restored.status, LocalDownloadStatus.failed);
    expect(restored.failureMessage, contains('interrupted'));
    expect(
      restored.failureDetail,
      'The app closed before this transfer completed.',
    );
    expect(restored.bytesReceived, 3);
    expect(await store.partLength(stale.id), 3);

    await fixture.manager.retry(stale.id);
    expect(fixture.state.records.single.status, LocalDownloadStatus.complete);
    expect(transport.offsets, [3]);
  });

  test('malformed manifest fails safely as an empty collection', () async {
    final root = await Directory.systemTemp.createTemp('toby-download-test-');
    addTearDown(() => root.delete(recursive: true));
    final downloads = Directory(
      '${root.path}${Platform.pathSeparator}offline_movies',
    );
    await downloads.create();
    await File(
      '${downloads.path}${Platform.pathSeparator}downloads.json',
    ).writeAsString('{not valid json');
    final store = IoLocalDownloadStore(root: root);

    expect(await store.load(), isEmpty);
  });

  test('delete removes the local file and manifest record', () async {
    final fixture = await _Fixture.create(
      transport: _ChunkTransport(const [
        [1, 2, 3],
      ]),
    );
    addTearDown(fixture.close);
    await fixture.manager.start(
      titleId: titleId,
      title: title,
      quality: DownloadQuality.dataSaver,
      authorizedSession: readySession(quality: DownloadQuality.dataSaver),
    );
    final completed = fixture.state.records.single;

    await fixture.manager.delete(completed.id);

    expect(await File(completed.localFilePath!).exists(), isFalse);
    expect(fixture.state.records, isEmpty);
    expect(await fixture.store.load(), isEmpty);
  });

  test(
    'account deletion cleanup removes every active-owner download',
    () async {
      final fixture = await _Fixture.create(
        transport: _ChunkTransport(const [
          [1, 2, 3],
        ]),
      );
      addTearDown(fixture.close);
      for (final quality in [DownloadQuality.p480, DownloadQuality.p720]) {
        await fixture.manager.start(
          titleId: '$titleId-${quality.name}',
          title: '$title ${quality.label}',
          quality: quality,
          authorizedSession: readySession(quality: quality),
        );
      }
      final paths = fixture.state.records
          .map((record) => record.localFilePath!)
          .toList(growable: false);

      await fixture.manager.deleteAllOwned();

      expect(fixture.state.records, isEmpty);
      expect(await fixture.store.load(), isEmpty);
      for (final path in paths) {
        expect(await File(path).exists(), isFalse);
      }
    },
  );

  test(
    'download visibility and playback follow the authenticated account across restart',
    () async {
      final root = await Directory.systemTemp.createTemp(
        'toby-download-owner-test-',
      );
      addTearDown(() async {
        if (await root.exists()) await root.delete(recursive: true);
      });
      final store = IoLocalDownloadStore(root: root);
      final container = _ownerAwareContainer(
        store: store,
        transport: _ChunkTransport(const [
          [1, 2, 3],
        ]),
      );
      final manager = container.read(localDownloadManagerProvider.notifier);
      await manager.initialized;

      await manager.start(
        titleId: titleId,
        title: title,
        quality: DownloadQuality.p720,
        authorizedSession: readySession(),
      );
      final ownedRecord = container
          .read(localDownloadManagerProvider)
          .records
          .single;
      expect(ownedRecord.ownerAccountId, downloadOwner.accountId);
      expect(await manager.isPlayable(ownedRecord), isTrue);

      container.read(_testDownloadOwnerProvider.notifier).setOwner(null);
      expect(container.read(localDownloadManagerProvider).records, isEmpty);
      expect(await manager.isPlayable(ownedRecord), isFalse);
      await expectLater(
        manager.start(
          titleId: titleId,
          title: title,
          quality: DownloadQuality.p480,
          authorizedSession: readySession(quality: DownloadQuality.p480),
        ),
        throwsA(isA<StateError>()),
      );

      container
          .read(_testDownloadOwnerProvider.notifier)
          .setOwner(otherDownloadOwner);
      expect(container.read(localDownloadManagerProvider).records, isEmpty);
      expect(await manager.isPlayable(ownedRecord), isFalse);
      final spoofedRecord = LocalDownloadRecord(
        id: ownedRecord.id,
        titleId: ownedRecord.titleId,
        title: ownedRecord.title,
        quality: ownedRecord.quality,
        status: LocalDownloadStatus.complete,
        progress: 1,
        bytesReceived: ownedRecord.bytesReceived,
        totalBytes: ownedRecord.totalBytes,
        localFilePath: ownedRecord.localFilePath,
        createdAt: ownedRecord.createdAt,
        completedAt: ownedRecord.completedAt,
        ownerAccountId: otherDownloadOwner.accountId,
      );
      expect(await manager.isPlayable(spoofedRecord), isFalse);
      await manager.delete(ownedRecord.id);
      expect(await store.fileExists(ownedRecord.localFilePath!), isTrue);
      expect(await store.load(), hasLength(1));

      container
          .read(_testDownloadOwnerProvider.notifier)
          .setOwner(downloadOwner);
      expect(
        container.read(localDownloadManagerProvider).records.single.id,
        ownedRecord.id,
      );
      expect(await manager.isPlayable(ownedRecord), isTrue);
      container.dispose();

      final restarted = ProviderContainer(
        overrides: [
          localDownloadOwnerScopeProvider.overrideWithValue(downloadOwner),
          localDownloadStoreProvider.overrideWithValue(store),
          downloadTransportProvider.overrideWithValue(
            _ChunkTransport(const [
              [1],
            ]),
          ),
        ],
      );
      addTearDown(restarted.dispose);
      final restartedManager = restarted.read(
        localDownloadManagerProvider.notifier,
      );
      await restartedManager.initialized;
      final restored = restarted
          .read(localDownloadManagerProvider)
          .records
          .single;
      expect(restored.ownerAccountId, downloadOwner.accountId);
      expect(await restartedManager.isPlayable(restored), isTrue);
    },
  );

  test(
    'legacy unscoped records remain hidden and are never auto-claimed',
    () async {
      final root = await Directory.systemTemp.createTemp(
        'toby-download-legacy-test-',
      );
      addTearDown(() async {
        if (await root.exists()) await root.delete(recursive: true);
      });
      final store = IoLocalDownloadStore(root: root);
      final legacyId = LocalDownloadRecord.stableId(
        titleId,
        DownloadQuality.dataSaver,
      );
      final part = await store.openPart(legacyId);
      await part.add([1, 2, 3]);
      await part.close();
      final path = await store.promotePart(legacyId);
      final legacy = LocalDownloadRecord(
        id: legacyId,
        titleId: titleId,
        title: title,
        quality: DownloadQuality.dataSaver,
        status: LocalDownloadStatus.complete,
        progress: 1,
        bytesReceived: 3,
        totalBytes: 3,
        localFilePath: path,
        createdAt: DateTime.utc(2026),
        completedAt: DateTime.utc(2026),
      );
      await store.save([legacy]);
      final container = ProviderContainer(
        overrides: [
          localDownloadOwnerScopeProvider.overrideWithValue(downloadOwner),
          localDownloadStoreProvider.overrideWithValue(store),
        ],
      );
      addTearDown(container.dispose);
      final manager = container.read(localDownloadManagerProvider.notifier);
      await manager.initialized;

      expect(container.read(localDownloadManagerProvider).records, isEmpty);
      expect(await manager.isPlayable(legacy), isFalse);
      final persisted = (await store.load()).single;
      expect(persisted.ownerAccountId, isNull);
      expect(await store.fileExists(path), isTrue);
    },
  );

  test('active owner transfer survives account visibility changes', () async {
    final root = await Directory.systemTemp.createTemp(
      'toby-download-active-owner-test-',
    );
    addTearDown(() async {
      if (await root.exists()) await root.delete(recursive: true);
    });
    final store = IoLocalDownloadStore(root: root);
    final transport = _GatedCompletionTransport();
    final container = _ownerAwareContainer(store: store, transport: transport);
    addTearDown(container.dispose);
    final manager = container.read(localDownloadManagerProvider.notifier);
    await manager.initialized;

    final work = manager.start(
      titleId: titleId,
      title: title,
      quality: DownloadQuality.p480,
      authorizedSession: readySession(quality: DownloadQuality.p480),
    );
    await transport.started.future;
    container
        .read(_testDownloadOwnerProvider.notifier)
        .setOwner(otherDownloadOwner);
    expect(container.read(localDownloadManagerProvider).records, isEmpty);

    transport.release.complete();
    await work;
    expect(container.read(localDownloadManagerProvider).records, isEmpty);
    final persisted = (await store.load()).single;
    expect(persisted.status, LocalDownloadStatus.complete);
    expect(persisted.ownerAccountId, downloadOwner.accountId);

    container.read(_testDownloadOwnerProvider.notifier).setOwner(downloadOwner);
    expect(
      container.read(localDownloadManagerProvider).records.single.status,
      LocalDownloadStatus.complete,
    );
  });

  test(
    'unsupported platform prepares but never transfers or stores a file',
    () async {
      final sessions = _SessionRepository([readySession()]);
      final transport = _ChunkTransport(const [
        [1],
      ]);
      final container = ProviderContainer(
        overrides: [
          localDownloadOwnerScopeProvider.overrideWithValue(downloadOwner),
          localDownloadStoreProvider.overrideWithValue(
            const UnsupportedLocalDownloadStore(),
          ),
          downloadTransportProvider.overrideWithValue(transport),
          downloadSessionRepositoryProvider.overrideWithValue(sessions),
        ],
      );
      addTearDown(container.dispose);
      final manager = container.read(localDownloadManagerProvider.notifier);
      await manager.initialized;

      await manager.start(
        titleId: titleId,
        title: title,
        quality: DownloadQuality.p720,
      );

      expect(container.read(localDownloadManagerProvider).supported, isFalse);
      expect(sessions.calls, 1);
      expect(transport.calls, 0);
      expect(
        container.read(localDownloadManagerProvider).records.single.status,
        LocalDownloadStatus.unavailable,
      );
    },
  );
}

ProviderContainer _ownerAwareContainer({
  required LocalDownloadStore store,
  required DownloadTransport transport,
}) => ProviderContainer(
  overrides: [
    localDownloadOwnerScopeProvider.overrideWith(
      (ref) => ref.watch(_testDownloadOwnerProvider),
    ),
    localDownloadStoreProvider.overrideWithValue(store),
    downloadTransportProvider.overrideWithValue(transport),
    downloadProgressThrottleProvider.overrideWithValue(Duration.zero),
  ],
);

class _TestDownloadOwner extends Notifier<LocalDownloadOwnerScope?> {
  @override
  LocalDownloadOwnerScope? build() => downloadOwner;

  void setOwner(LocalDownloadOwnerScope? owner) => state = owner;
}

class _OwnerAuthController extends AuthController {
  _OwnerAuthController(this.initialState);

  final AuthState initialState;

  @override
  Future<AuthState> build() async => initialState;

  void setAuthState(AuthState value) => state = AsyncData(value);
}

DownloadSession readySession({
  DateTime? expiresAt,
  DownloadQuality quality = DownloadQuality.p720,
}) => DownloadSession(
  status: DownloadSessionStatus.ready,
  quality: quality,
  message: 'Ready',
  downloadUri: Uri.parse(
    'https://stream.mux.com/protected/${quality.label}.mp4?token=unit-test-token',
  ),
  expiresAt: expiresAt ?? DateTime.now().add(const Duration(hours: 1)),
);

LocalDownloadRecord record({required LocalDownloadStatus status}) =>
    LocalDownloadRecord(
      id: downloadId(DownloadQuality.p720),
      titleId: titleId,
      title: title,
      quality: DownloadQuality.p720,
      status: status,
      progress: .4,
      bytesReceived: 4,
      createdAt: DateTime.utc(2026),
      ownerAccountId: downloadOwner.accountId,
    );

class _Fixture {
  _Fixture(this.root, this.store, this.container);

  static Future<_Fixture> create({
    Directory? root,
    IoLocalDownloadStore? store,
    DownloadTransport? transport,
    DownloadSessionRepository? sessions,
    Duration? preparationBudget,
    LocalDownloadPollDelay? pollDelay,
    LocalDownloadPollClock? pollClock,
    int? transferMaxAttempts,
    LocalDownloadRetryDelay? transferRetryDelay,
  }) async {
    final resolvedRoot =
        root ?? await Directory.systemTemp.createTemp('toby-download-test-');
    final resolvedStore = store ?? IoLocalDownloadStore(root: resolvedRoot);
    final container = ProviderContainer(
      overrides: [
        localDownloadOwnerScopeProvider.overrideWithValue(downloadOwner),
        localDownloadStoreProvider.overrideWithValue(resolvedStore),
        downloadTransportProvider.overrideWithValue(
          transport ??
              _ChunkTransport(const [
                [1],
              ]),
        ),
        downloadProgressThrottleProvider.overrideWithValue(Duration.zero),
        downloadSessionRepositoryProvider.overrideWithValue(
          sessions ?? _SessionRepository(const []),
        ),
        if (preparationBudget != null)
          localDownloadPreparationBudgetProvider.overrideWithValue(
            preparationBudget,
          ),
        if (pollDelay != null)
          localDownloadPollDelayProvider.overrideWithValue(pollDelay),
        if (pollClock != null)
          localDownloadPollClockProvider.overrideWithValue(pollClock),
        if (transferMaxAttempts != null)
          localDownloadTransferMaxAttemptsProvider.overrideWithValue(
            transferMaxAttempts,
          ),
        if (transferRetryDelay != null)
          localDownloadTransferRetryDelayProvider.overrideWithValue(
            transferRetryDelay,
          ),
      ],
    );
    final fixture = _Fixture(resolvedRoot, resolvedStore, container);
    await fixture.manager.initialized;
    return fixture;
  }

  final Directory root;
  final IoLocalDownloadStore store;
  final ProviderContainer container;

  LocalDownloadManager get manager =>
      container.read(localDownloadManagerProvider.notifier);
  LocalDownloadsState get state => container.read(localDownloadManagerProvider);

  Future<void> close() async {
    container.dispose();
    if (await root.exists()) await root.delete(recursive: true);
  }

  void disposeContainer() => container.dispose();
}

class _SessionRepository implements DownloadSessionRepository {
  _SessionRepository(this.responses);
  final List<DownloadSession> responses;
  var calls = 0;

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

class _ControlledSessionRepository implements DownloadSessionRepository {
  final requested = Completer<void>();
  final _response = Completer<DownloadSession>();
  var calls = 0;

  void complete(DownloadSession session) => _response.complete(session);

  @override
  Future<DownloadSession> create({
    String? titleId,
    String? episodeId,
    required DownloadQuality quality,
  }) {
    calls += 1;
    if (!requested.isCompleted) requested.complete();
    return _response.future;
  }
}

class _ChunkTransport implements DownloadTransport {
  _ChunkTransport(this.chunks);
  final List<List<int>> chunks;
  var calls = 0;

  @override
  Future<DownloadTransferResult> transfer({
    required Uri uri,
    required LocalDownloadByteSink sink,
    required DownloadCancellation cancellation,
    required DownloadProgress onProgress,
    int startOffset = 0,
  }) async {
    calls += 1;
    final total = chunks.fold<int>(0, (sum, chunk) => sum + chunk.length);
    var received = 0;
    for (final chunk in chunks) {
      cancellation.throwIfCancelled();
      await sink.add(chunk);
      received += chunk.length;
      onProgress(received, total);
    }
    return DownloadTransferResult(bytesReceived: received, totalBytes: total);
  }
}

class _ControlledTransport implements DownloadTransport {
  final started = Completer<void>();
  var calls = 0;

  @override
  Future<DownloadTransferResult> transfer({
    required Uri uri,
    required LocalDownloadByteSink sink,
    required DownloadCancellation cancellation,
    required DownloadProgress onProgress,
    int startOffset = 0,
  }) async {
    calls += 1;
    await sink.add([1, 2]);
    onProgress(2, 4);
    if (!started.isCompleted) started.complete();
    await cancellation.whenCancelled;
    throw const DownloadCancelledException();
  }
}

class _GatedCompletionTransport implements DownloadTransport {
  final started = Completer<void>();
  final release = Completer<void>();

  @override
  Future<DownloadTransferResult> transfer({
    required Uri uri,
    required LocalDownloadByteSink sink,
    required DownloadCancellation cancellation,
    required DownloadProgress onProgress,
    int startOffset = 0,
  }) async {
    await sink.add([1]);
    onProgress(1, 2);
    started.complete();
    await release.future;
    cancellation.throwIfCancelled();
    await sink.add([2]);
    onProgress(2, 2);
    return const DownloadTransferResult(bytesReceived: 2, totalBytes: 2);
  }
}

class _SequenceTransport implements DownloadTransport {
  var calls = 0;

  @override
  Future<DownloadTransferResult> transfer({
    required Uri uri,
    required LocalDownloadByteSink sink,
    required DownloadCancellation cancellation,
    required DownloadProgress onProgress,
    int startOffset = 0,
  }) async {
    calls += 1;
    if (calls == 1) {
      await sink.add([1]);
      throw const DownloadTransferException('Download interrupted.');
    }
    await sink.add([1, 2, 3]);
    onProgress(3, 3);
    return const DownloadTransferResult(bytesReceived: 3, totalBytes: 3);
  }
}

class _DiagnosticFailureTransport implements DownloadTransport {
  const _DiagnosticFailureTransport();

  @override
  Future<DownloadTransferResult> transfer({
    required Uri uri,
    required LocalDownloadByteSink sink,
    required DownloadCancellation cancellation,
    required DownloadProgress onProgress,
    int startOffset = 0,
  }) => throw const DownloadTransferException(
    'The offline file could not be downloaded. Try again.',
    code: DownloadFailureCode.transferConnectionReset,
    detail: 'SocketException: Connection reset by peer',
  );
}

class _PartialThenResumeTransport implements DownloadTransport {
  final offsets = <int>[];

  @override
  Future<DownloadTransferResult> transfer({
    required Uri uri,
    required LocalDownloadByteSink sink,
    required DownloadCancellation cancellation,
    required DownloadProgress onProgress,
    int startOffset = 0,
  }) async {
    offsets.add(startOffset);
    if (startOffset == 0) {
      await sink.add([1, 2, 3]);
      onProgress(3, 6);
      throw const DownloadTransferException(
        'The offline file could not be downloaded. Try again.',
        code: DownloadFailureCode.transferConnectionClosed,
      );
    }
    expect(startOffset, 3);
    await sink.add([4, 5, 6]);
    onProgress(6, 6);
    return const DownloadTransferResult(bytesReceived: 6, totalBytes: 6);
  }
}

class _RangeIgnoredThenFullTransport implements DownloadTransport {
  final offsets = <int>[];

  @override
  Future<DownloadTransferResult> transfer({
    required Uri uri,
    required LocalDownloadByteSink sink,
    required DownloadCancellation cancellation,
    required DownloadProgress onProgress,
    int startOffset = 0,
  }) async {
    offsets.add(startOffset);
    if (startOffset > 0) throw const DownloadRangeRestartException();
    await sink.add([1, 2, 3, 4, 5, 6]);
    onProgress(6, 6);
    return const DownloadTransferResult(bytesReceived: 6, totalBytes: 6);
  }
}

class _AlwaysClosingTransport implements DownloadTransport {
  var calls = 0;

  @override
  Future<DownloadTransferResult> transfer({
    required Uri uri,
    required LocalDownloadByteSink sink,
    required DownloadCancellation cancellation,
    required DownloadProgress onProgress,
    int startOffset = 0,
  }) async {
    calls += 1;
    await sink.add([calls]);
    onProgress(startOffset + 1, 10);
    throw const DownloadTransferException(
      'The offline file could not be downloaded. Try again.',
      code: DownloadFailureCode.transferConnectionClosed,
    );
  }
}

class _CodeFailureTransport implements DownloadTransport {
  _CodeFailureTransport(this.code);

  final DownloadFailureCode code;
  var calls = 0;

  @override
  Future<DownloadTransferResult> transfer({
    required Uri uri,
    required LocalDownloadByteSink sink,
    required DownloadCancellation cancellation,
    required DownloadProgress onProgress,
    int startOffset = 0,
  }) {
    calls += 1;
    throw DownloadTransferException(
      'The offline file could not be downloaded. Try again.',
      code: code,
    );
  }
}

class _MismatchedResultTransport implements DownloadTransport {
  const _MismatchedResultTransport();

  @override
  Future<DownloadTransferResult> transfer({
    required Uri uri,
    required LocalDownloadByteSink sink,
    required DownloadCancellation cancellation,
    required DownloadProgress onProgress,
    int startOffset = 0,
  }) async {
    await sink.add([1, 2]);
    onProgress(2, 3);
    return const DownloadTransferResult(bytesReceived: 2, totalBytes: 3);
  }
}

class _ControlledRetryDelay {
  final started = Completer<void>();
  final _never = Completer<void>();

  Future<void> call(Duration _) {
    if (!started.isCompleted) started.complete();
    return _never.future;
  }
}

class _MemorySink implements LocalDownloadByteSink {
  final List<List<int>> writes = [];

  @override
  Future<void> add(List<int> bytes) async => writes.add([...bytes]);

  @override
  Future<void> close() async {}
}

class _FailingSink implements LocalDownloadByteSink {
  @override
  Future<void> add(List<int> bytes) async => throw StateError('write failed');

  @override
  Future<void> close() async {}
}

class _StreamingClient extends http.BaseClient {
  _StreamingClient(this.handler);

  final http.StreamedResponse Function(http.BaseRequest request) handler;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async =>
      handler(request);
}
