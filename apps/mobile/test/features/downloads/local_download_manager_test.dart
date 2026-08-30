import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:toby_tv/features/downloads/application/download_session_controller.dart';
import 'package:toby_tv/features/downloads/application/local_download_manager.dart';
import 'package:toby_tv/features/downloads/data/download_session_repository.dart';
import 'package:toby_tv/features/downloads/data/download_transport.dart';
import 'package:toby_tv/features/downloads/data/local_download_store.dart';
import 'package:toby_tv/features/downloads/data/local_download_store_io.dart';
import 'package:toby_tv/features/downloads/data/local_download_store_stub.dart';
import 'package:toby_tv/features/downloads/domain/download_session.dart';
import 'package:toby_tv/features/downloads/domain/local_download.dart';

const titleId = '10000000-0000-4000-8000-000000000001';
const title = 'Offline Test Movie';

void main() {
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
        authorizedSession: readySession(),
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

  test('cancel removes partial data and leaves a retryable record', () async {
    final transport = _ControlledTransport();
    final fixture = await _Fixture.create(transport: transport);
    addTearDown(fixture.close);

    final work = fixture.manager.start(
      titleId: titleId,
      title: title,
      quality: DownloadQuality.p480,
      authorizedSession: readySession(),
    );
    await transport.started.future;
    await fixture.manager.cancel(
      LocalDownloadRecord.stableId(titleId, DownloadQuality.p480),
    );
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

  test('failed HTTP removes partial file', () async {
    final fixture = await _Fixture.create(
      transport: HttpDownloadTransport(
        clientFactory: () => _StreamingClient(
          (_) => http.StreamedResponse(const Stream.empty(), 503),
        ),
      ),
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
      fixture.root
          .listSync(recursive: true)
          .whereType<File>()
          .any((file) => file.path.endsWith('.part')),
      isFalse,
    );
  });

  test('retry requests a fresh authorization and starts from zero', () async {
    final transport = _SequenceTransport();
    final sessions = _SessionRepository([readySession(), readySession()]);
    final fixture = await _Fixture.create(
      transport: transport,
      sessions: sessions,
    );
    addTearDown(fixture.close);
    final id = LocalDownloadRecord.stableId(titleId, DownloadQuality.p720);

    await fixture.manager.start(
      titleId: titleId,
      title: title,
      quality: DownloadQuality.p720,
    );
    expect(fixture.state.records.single.status, LocalDownloadStatus.failed);

    await fixture.manager.retry(id);

    expect(sessions.calls, 2);
    expect(transport.calls, 2);
    expect(fixture.state.records.single.status, LocalDownloadStatus.complete);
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
      authorizedSession: readySession(),
    );
    final second = fixture.manager.start(
      titleId: titleId,
      title: title,
      quality: DownloadQuality.p480,
      authorizedSession: readySession(),
    );

    expect(identical(first, second), isTrue);
    await transport.started.future;
    await fixture.manager.cancel(
      LocalDownloadRecord.stableId(titleId, DownloadQuality.p480),
    );
    await first;
    expect(transport.calls, 1);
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
      final id = LocalDownloadRecord.stableId(titleId, DownloadQuality.p720);

      await fixture.manager.start(
        titleId: titleId,
        title: title,
        quality: DownloadQuality.p720,
      );
      expect(
        fixture.state.records.single.status,
        LocalDownloadStatus.checkAgain,
      );

      await fixture.manager.retry(id);
      expect(sessions.calls, 2);
      expect(fixture.state.records.single.status, LocalDownloadStatus.complete);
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
    final fixture = await _Fixture.create(root: root, store: store);
    addTearDown(fixture.disposeContainer);

    final restored = fixture.state.records.single;
    expect(restored.status, LocalDownloadStatus.failed);
    expect(restored.failureMessage, contains('interrupted'));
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
      authorizedSession: readySession(),
    );
    final completed = fixture.state.records.single;

    await fixture.manager.delete(completed.id);

    expect(await File(completed.localFilePath!).exists(), isFalse);
    expect(fixture.state.records, isEmpty);
    expect(await fixture.store.load(), isEmpty);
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

DownloadSession readySession({DateTime? expiresAt}) => DownloadSession(
  status: DownloadSessionStatus.ready,
  quality: DownloadQuality.p720,
  message: 'Ready',
  downloadUri: Uri.parse(
    'https://stream.mux.com/protected/720p.mp4?token=unit-test-token',
  ),
  expiresAt: expiresAt ?? DateTime.now().add(const Duration(hours: 1)),
);

LocalDownloadRecord record({required LocalDownloadStatus status}) =>
    LocalDownloadRecord(
      id: LocalDownloadRecord.stableId(titleId, DownloadQuality.p720),
      titleId: titleId,
      title: title,
      quality: DownloadQuality.p720,
      status: status,
      progress: .4,
      bytesReceived: 4,
      createdAt: DateTime.utc(2026),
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
  }) async {
    final resolvedRoot =
        root ?? await Directory.systemTemp.createTemp('toby-download-test-');
    final resolvedStore = store ?? IoLocalDownloadStore(root: resolvedRoot);
    final container = ProviderContainer(
      overrides: [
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
    required String titleId,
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
    required String titleId,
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

class _MemorySink implements LocalDownloadByteSink {
  final List<List<int>> writes = [];

  @override
  Future<void> add(List<int> bytes) async => writes.add([...bytes]);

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
