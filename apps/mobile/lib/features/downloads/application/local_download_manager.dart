import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/download_transport.dart';
import '../data/local_download_store.dart';
import '../data/local_download_store_factory.dart';
import '../data/download_session_repository.dart';
import '../domain/download_session.dart';
import '../domain/local_download.dart';
import 'download_session_controller.dart';

class LocalDownloadsState {
  const LocalDownloadsState({
    required this.supported,
    this.loading = false,
    this.records = const [],
    this.error,
  });

  final bool supported;
  final bool loading;
  final List<LocalDownloadRecord> records;
  final String? error;

  LocalDownloadsState copyWith({
    bool? loading,
    List<LocalDownloadRecord>? records,
    Object? error = _unset,
  }) => LocalDownloadsState(
    supported: supported,
    loading: loading ?? this.loading,
    records: records ?? this.records,
    error: identical(error, _unset) ? this.error : error as String?,
  );
}

final localDownloadStoreProvider = Provider<LocalDownloadStore>(
  (_) => createLocalDownloadStore(),
);

final downloadTransportProvider = Provider<DownloadTransport>(
  (_) => HttpDownloadTransport(),
);

final downloadProgressThrottleProvider = Provider<Duration>(
  (_) => const Duration(milliseconds: 250),
);

typedef LocalDownloadPollDelay = Future<void> Function(Duration duration);
typedef LocalDownloadPollClock = Duration Function();

final localDownloadPreparationBudgetProvider = Provider<Duration>(
  (_) => const Duration(minutes: 15),
);

final localDownloadPollDelayProvider = Provider<LocalDownloadPollDelay>(
  (_) => Future<void>.delayed,
);

final localDownloadPollClockProvider = Provider<LocalDownloadPollClock>((_) {
  final stopwatch = Stopwatch()..start();
  return () => stopwatch.elapsed;
});

final localDownloadManagerProvider =
    NotifierProvider<LocalDownloadManager, LocalDownloadsState>(
      LocalDownloadManager.new,
    );

class LocalDownloadManager extends Notifier<LocalDownloadsState> {
  late LocalDownloadStore _store;
  late DownloadTransport _transport;
  late Completer<void> _ready;
  late Duration _progressThrottle;
  late Duration _preparationBudget;
  late LocalDownloadPollDelay _pollDelay;
  late LocalDownloadPollClock _pollClock;

  final Map<String, Future<void>> _active = {};
  final Map<String, DownloadCancellation> _cancellations = {};
  final Map<String, LocalDownloadRecord> _pendingIntents = {};

  @override
  LocalDownloadsState build() {
    _store = ref.watch(localDownloadStoreProvider);
    _transport = ref.watch(downloadTransportProvider);
    _progressThrottle = ref.watch(downloadProgressThrottleProvider);
    _preparationBudget = ref.watch(localDownloadPreparationBudgetProvider);
    _pollDelay = ref.watch(localDownloadPollDelayProvider);
    _pollClock = ref.watch(localDownloadPollClockProvider);
    _ready = Completer<void>();
    unawaited(_restore());
    return LocalDownloadsState(
      supported: _store.supported,
      loading: _store.supported,
    );
  }

  Future<void> get initialized => _ready.future;

  Future<void> reload() => _restore();

  Future<void> _restore() async {
    if (!_store.supported) {
      state = LocalDownloadsState(
        supported: false,
        records: _pendingIntents.values.toList(growable: false),
      );
      if (!_ready.isCompleted) _ready.complete();
      return;
    }
    try {
      final loaded = await _store.load();
      var changed = false;
      final recovered = <LocalDownloadRecord>[];
      for (final record in loaded) {
        if (record.status == LocalDownloadStatus.queued ||
            record.status == LocalDownloadStatus.downloading) {
          changed = true;
          await _store.removePart(record.id);
          recovered.add(
            record.copyWith(
              status: LocalDownloadStatus.failed,
              localFilePath: null,
              failureMessage:
                  'Download interrupted. Retry to start again from the beginning.',
            ),
          );
          continue;
        }
        if (record.status == LocalDownloadStatus.complete &&
            (record.localFilePath == null ||
                !await _store.fileExists(record.localFilePath!))) {
          changed = true;
          recovered.add(
            record.copyWith(
              status: LocalDownloadStatus.failed,
              progress: 0,
              bytesReceived: 0,
              totalBytes: null,
              localFilePath: null,
              completedAt: null,
              failureMessage:
                  'The offline file is missing. Retry the download.',
            ),
          );
          continue;
        }
        recovered.add(record);
      }
      for (final pending in _pendingIntents.values) {
        final index = recovered.indexWhere((item) => item.id == pending.id);
        if (index < 0) {
          recovered.add(pending);
        } else if (recovered[index].status != LocalDownloadStatus.complete) {
          recovered[index] = pending;
        }
      }
      recovered.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      if (changed) await _store.save(recovered);
      state = LocalDownloadsState(supported: true, records: recovered);
    } catch (_) {
      state = const LocalDownloadsState(
        supported: true,
        error: 'Saved downloads could not be loaded. Try again.',
      );
    } finally {
      if (!_ready.isCompleted) _ready.complete();
    }
  }

  Future<void> start({
    required String titleId,
    required String title,
    required DownloadQuality quality,
    DownloadSession? authorizedSession,
    DownloadSessionRepository? repository,
  }) {
    final id = LocalDownloadRecord.stableId(titleId, quality);
    final existing = _active[id];
    if (existing != null) return existing;

    final current = _record(id);
    if (current?.status == LocalDownloadStatus.complete) {
      return Future<void>.value();
    }

    final record = LocalDownloadRecord(
      id: id,
      titleId: titleId,
      title: title,
      quality: quality,
      status: LocalDownloadStatus.queued,
      progress: 0,
      bytesReceived: 0,
      createdAt: current?.createdAt ?? DateTime.now().toUtc(),
    );
    final cancellation = DownloadCancellation();
    _pendingIntents[id] = record;
    _cancellations[id] = cancellation;
    _replaceInMemory(record);

    late final Future<void> tracked;
    tracked =
        _run(
          record: record,
          authorizedSession: authorizedSession,
          repository: repository,
          cancellation: cancellation,
        ).whenComplete(() {
          if (_active[id] == tracked) {
            _active.remove(id);
            _cancellations.remove(id);
            _pendingIntents.remove(id);
          }
        });
    _active[id] = tracked;
    return tracked;
  }

  Future<void> _run({
    required LocalDownloadRecord record,
    required DownloadSession? authorizedSession,
    required DownloadSessionRepository? repository,
    required DownloadCancellation cancellation,
  }) async {
    await _ready.future;
    final current = _record(record.id);
    if (current?.status == LocalDownloadStatus.complete &&
        current?.localFilePath != null &&
        await _store.fileExists(current!.localFilePath!)) {
      return;
    }
    await _replace(record, persist: _store.supported);

    LocalDownloadByteSink? sink;
    try {
      final session = await _authorizedSession(
        titleId: record.titleId,
        quality: record.quality,
        initial: authorizedSession,
        repository: repository,
        cancellation: cancellation,
      );
      cancellation.throwIfCancelled();
      if (!_store.supported) {
        await _replace(
          record.copyWith(
            status: LocalDownloadStatus.unavailable,
            failureMessage:
                'Offline saving is available in the Android and iOS mobile apps.',
          ),
          persist: false,
        );
        return;
      }
      await _replace(
        record.copyWith(status: LocalDownloadStatus.downloading),
        persist: true,
      );
      sink = await _store.openPart(record.id);
      final progressClock = Stopwatch()..start();
      var lastProgress = Duration.zero;
      final result = await _transport.transfer(
        uri: session.downloadUri!,
        sink: sink,
        cancellation: cancellation,
        onProgress: (received, total) {
          final now = progressClock.elapsed;
          if (now - lastProgress < _progressThrottle &&
              (total == null || received < total)) {
            return;
          }
          lastProgress = now;
          final progress = total == null || total <= 0
              ? 0.0
              : (received / total).clamp(0, 1).toDouble();
          _replaceInMemory(
            record.copyWith(
              status: LocalDownloadStatus.downloading,
              progress: progress,
              bytesReceived: received,
              totalBytes: total,
            ),
          );
        },
      );
      await sink.close();
      sink = null;
      cancellation.throwIfCancelled();
      final path = await _store.promotePart(record.id);
      if (!await _store.fileExists(path)) {
        throw const DownloadTransferException(
          'The offline file could not be saved. Try again.',
        );
      }
      await _replace(
        record.copyWith(
          status: LocalDownloadStatus.complete,
          progress: 1,
          bytesReceived: result.bytesReceived,
          totalBytes: result.totalBytes,
          localFilePath: path,
          completedAt: DateTime.now().toUtc(),
          failureMessage: null,
        ),
        persist: true,
      );
    } on DownloadCancelledException {
      await sink?.close();
      if (_store.supported) await _store.removePart(record.id);
      await _markFailed(
        record,
        'Download cancelled. Retry to start again from the beginning.',
      );
    } on _PreparationStillPendingException catch (error) {
      await sink?.close();
      if (_store.supported) await _store.removePart(record.id);
      await _markCheckAgain(record, error.message);
    } on _UnavailableException catch (error) {
      await sink?.close();
      if (_store.supported) await _store.removePart(record.id);
      await _markUnavailable(record, error.message);
    } on _PreparationException catch (error) {
      await sink?.close();
      if (_store.supported) await _store.removePart(record.id);
      await _markFailed(record, error.message);
    } on DownloadTransferException catch (error) {
      await sink?.close();
      if (_store.supported) await _store.removePart(record.id);
      await _markFailed(record, error.message);
    } catch (_) {
      await sink?.close();
      if (_store.supported) await _store.removePart(record.id);
      await _markFailed(
        record,
        'The download could not be completed. Try again.',
      );
    }
  }

  Future<DownloadSession> _authorizedSession({
    required String titleId,
    required DownloadQuality quality,
    required DownloadSession? initial,
    required DownloadSessionRepository? repository,
    required DownloadCancellation cancellation,
  }) async {
    if (_isFreshReady(initial)) return initial!;
    final DownloadSessionRepository sessions =
        repository ?? ref.read(downloadSessionRepositoryProvider);
    final startedAt = _pollClock();
    while (_pollClock() - startedAt < _preparationBudget) {
      cancellation.throwIfCancelled();
      final session = await sessions.create(titleId: titleId, quality: quality);
      cancellation.throwIfCancelled();
      switch (session.status) {
        case DownloadSessionStatus.ready:
          if (_isFreshReady(session)) return session;
          continue;
        case DownloadSessionStatus.failed:
          throw _PreparationException(session.message);
        case DownloadSessionStatus.unavailable:
          throw _UnavailableException(session.message);
        case DownloadSessionStatus.preparing:
          if (_pollClock() - startedAt >= _preparationBudget) {
            throw const _PreparationStillPendingException(
              'Your download is still being prepared. Check again.',
            );
          }
          final seconds = (session.retryAfterSeconds ?? 5).clamp(1, 30);
          final completedDelay = await Future.any<bool>([
            _pollDelay(Duration(seconds: seconds)).then((_) => true),
            cancellation.whenCancelled.then((_) => false),
          ]);
          if (!completedDelay) throw const DownloadCancelledException();
      }
    }
    throw const _PreparationStillPendingException(
      'Your download is still being prepared. Check again.',
    );
  }

  bool _isFreshReady(DownloadSession? session) =>
      session?.status == DownloadSessionStatus.ready &&
      session?.downloadUri != null &&
      session!.expiresAt != null &&
      session.expiresAt!.isAfter(
        DateTime.now().add(const Duration(seconds: 5)),
      );

  Future<void> cancel(String id) async {
    _cancellations[id]?.cancel();
    await _active[id];
  }

  Future<void> retry(String id) async {
    await _ready.future;
    final record = _record(id);
    if (record == null ||
        (record.status != LocalDownloadStatus.failed &&
            record.status != LocalDownloadStatus.checkAgain)) {
      return;
    }
    await start(
      titleId: record.titleId,
      title: record.title,
      quality: record.quality,
    );
  }

  Future<void> delete(String id) async {
    await _ready.future;
    _cancellations[id]?.cancel();
    await _active[id];
    final record = _record(id);
    if (record == null) return;
    if (_store.supported && record.localFilePath != null) {
      await _store.removeFile(record.localFilePath!);
    }
    if (_store.supported) await _store.removePart(id);
    final next = [...state.records]..removeWhere((value) => value.id == id);
    state = state.copyWith(records: next, error: null);
    if (_store.supported) await _store.save(next);
  }

  Future<bool> isPlayable(LocalDownloadRecord record) async =>
      record.status == LocalDownloadStatus.complete &&
      record.localFilePath != null &&
      await _store.fileExists(record.localFilePath!);

  LocalDownloadRecord? _record(String id) {
    for (final record in state.records) {
      if (record.id == id) return record;
    }
    return null;
  }

  Future<void> _markFailed(LocalDownloadRecord record, String message) =>
      _replace(
        record.copyWith(
          status: LocalDownloadStatus.failed,
          progress: 0,
          bytesReceived: 0,
          totalBytes: null,
          localFilePath: null,
          completedAt: null,
          failureMessage: message,
        ),
        persist: _store.supported,
      );

  Future<void> _markCheckAgain(LocalDownloadRecord record, String message) =>
      _replace(
        record.copyWith(
          status: LocalDownloadStatus.checkAgain,
          progress: 0,
          bytesReceived: 0,
          totalBytes: null,
          localFilePath: null,
          completedAt: null,
          failureMessage: message,
        ),
        persist: _store.supported,
      );

  Future<void> _markUnavailable(LocalDownloadRecord record, String message) =>
      _replace(
        record.copyWith(
          status: LocalDownloadStatus.unavailable,
          progress: 0,
          bytesReceived: 0,
          totalBytes: null,
          localFilePath: null,
          completedAt: null,
          failureMessage: message,
        ),
        persist: _store.supported,
      );

  Future<void> _replace(
    LocalDownloadRecord record, {
    required bool persist,
  }) async {
    _replaceInMemory(record);
    if (persist) await _store.save(state.records);
  }

  void _replaceInMemory(LocalDownloadRecord record) {
    final next = [...state.records];
    final index = next.indexWhere((value) => value.id == record.id);
    if (index < 0) {
      next.insert(0, record);
    } else {
      next[index] = record;
    }
    state = state.copyWith(records: next, error: null);
  }
}

class _PreparationException implements Exception {
  const _PreparationException(this.message);
  final String message;
}

class _PreparationStillPendingException extends _PreparationException {
  const _PreparationStillPendingException(super.message);
}

class _UnavailableException extends _PreparationException {
  const _UnavailableException(super.message);
}

const _unset = Object();
