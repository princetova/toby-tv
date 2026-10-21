import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/application/auth_controller.dart';
import '../data/download_transport.dart';
import '../data/local_download_store.dart';
import '../data/local_download_store_factory.dart';
import '../data/download_session_repository.dart';
import '../domain/download_diagnostics.dart';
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
typedef LocalDownloadRetryDelay = Future<void> Function(Duration duration);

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

final localDownloadTransferMaxAttemptsProvider = Provider<int>((_) => 4);

final localDownloadTransferRetryDelayProvider =
    Provider<LocalDownloadRetryDelay>((_) => Future<void>.delayed);

final localDownloadOwnerScopeProvider = Provider<LocalDownloadOwnerScope?>((
  ref,
) {
  final auth = ref.watch(authControllerProvider).value;
  final accountId = auth?.user?.id.trim();
  if (auth == null ||
      !auth.isAuthenticated ||
      accountId == null ||
      accountId.isEmpty) {
    return null;
  }
  return LocalDownloadOwnerScope(accountId: accountId);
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
  late int _transferMaxAttempts;
  late LocalDownloadRetryDelay _transferRetryDelay;
  LocalDownloadOwnerScope? _activeOwner;
  List<LocalDownloadRecord> _allRecords = const [];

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
    _transferMaxAttempts = ref.watch(localDownloadTransferMaxAttemptsProvider);
    _transferRetryDelay = ref.watch(localDownloadTransferRetryDelayProvider);
    _activeOwner = ref.read(localDownloadOwnerScopeProvider);
    ref.listen(localDownloadOwnerScopeProvider, (_, owner) {
      _activeOwner = owner;
      _publishVisibleRecords();
    });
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
        records: _visibleRecords(_pendingIntents.values),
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
          final partialBytes = await _store.partLength(record.id);
          final totalBytes = record.totalBytes;
          recovered.add(
            record.copyWith(
              status: LocalDownloadStatus.failed,
              localFilePath: null,
              bytesReceived: partialBytes,
              progress: _progressFor(partialBytes, totalBytes),
              failureMessage: partialBytes > 0
                  ? 'Download interrupted. Retry to continue.'
                  : 'Download interrupted. Retry to start again.',
              failureCode: DownloadFailureCode.unknownDownloadFailure,
              failureDetail: 'The app closed before this transfer completed.',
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
              failureCode: DownloadFailureCode.localFilePromotionFailed,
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
      _allRecords = List.unmodifiable(recovered);
      if (changed) await _store.save(_allRecords);
      state = LocalDownloadsState(
        supported: true,
        records: _visibleRecords(_allRecords),
      );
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
    String? episodeId,
    String? seriesTitle,
    int? seasonNumber,
    int? episodeNumber,
    int? runtimeMinutes,
    String? artworkRef,
    DownloadSession? authorizedSession,
    DownloadSessionRepository? repository,
  }) {
    final owner = _activeOwner;
    if (owner == null) {
      return Future<void>.error(
        StateError('An authenticated account is required for downloads.'),
      );
    }
    final stableId = episodeId == null
        ? LocalDownloadRecord.stableId(titleId, quality)
        : LocalDownloadRecord.stableEpisodeId(episodeId, quality);
    final id = '${owner.storageNamespace}:$stableId';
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
      progress: current?.progress ?? 0,
      bytesReceived: current?.bytesReceived ?? 0,
      totalBytes: current?.totalBytes,
      createdAt: current?.createdAt ?? DateTime.now().toUtc(),
      ownerAccountId: owner.accountId,
      episodeId: episodeId,
      seriesTitle: seriesTitle,
      seasonNumber: seasonNumber,
      episodeNumber: episodeNumber,
      runtimeMinutes: runtimeMinutes,
      artworkRef: artworkRef,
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
    try {
      await _persistOrThrow(record, persist: _store.supported);
      final initialSession = await _authorizedSession(
        recordId: record.id,
        titleId: record.titleId,
        episodeId: record.episodeId,
        quality: record.quality,
        initial: authorizedSession,
        repository: repository,
        cancellation: cancellation,
      );
      var transferRecord = record;
      final sessionVersion = initialSession.mediaVersion;
      if (sessionVersion != null &&
          transferRecord.mediaVersion != null &&
          transferRecord.mediaVersion != sessionVersion) {
        await _removePartial(record.id);
        transferRecord = transferRecord.copyWith(
          bytesReceived: 0,
          progress: 0,
          totalBytes: null,
        );
      }
      if (sessionVersion != null) {
        transferRecord = transferRecord.copyWith(mediaVersion: sessionVersion);
        await _persistOrThrow(transferRecord, persist: _store.supported);
      }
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
      final result = await _transferWithRetries(
        record: transferRecord,
        initialSession: initialSession,
        repository: repository,
        cancellation: cancellation,
      );
      cancellation.throwIfCancelled();
      final partBytes = await _store.partLength(record.id);
      if (partBytes != result.bytesReceived ||
          (result.totalBytes != null && partBytes != result.totalBytes)) {
        throw const DownloadTransferException(
          'The offline file was incomplete. Try again.',
          code: DownloadFailureCode.transferLengthMismatch,
        );
      }
      final String path;
      try {
        path = await _store.promotePart(record.id);
        if (!await _store.fileExists(path)) {
          throw StateError('Promoted file is missing.');
        }
      } catch (_) {
        throw const DownloadDiagnosticException(
          code: DownloadFailureCode.localFilePromotionFailed,
          message: 'The offline file could not be finalized. Try again.',
        );
      }
      await _persistOrThrow(
        record.copyWith(
          status: LocalDownloadStatus.complete,
          progress: 1,
          bytesReceived: result.bytesReceived,
          totalBytes: result.totalBytes,
          localFilePath: path,
          completedAt: DateTime.now().toUtc(),
          failureMessage: null,
          failureCode: null,
          failureDetail: null,
        ),
        persist: true,
      );
    } on DownloadCancelledException {
      await _removePartial(record.id);
      await _markFailed(
        record,
        'Download cancelled. Retry to start again from the beginning.',
      );
    } on _PreparationStillPendingException catch (error) {
      await _markCheckAgain(record, error.message, error.code);
    } on _UnavailableException catch (error) {
      await _removePartial(record.id);
      await _markUnavailable(record, error.message, error.code);
    } on _PreparationException catch (error) {
      await _removePartial(record.id);
      await _markFailed(record, error.message, code: error.code);
    } on DownloadTransferException catch (error) {
      final preservePartial =
          _isTransient(error.code) ||
          error.code == DownloadFailureCode.transferHttp401 ||
          error.code == DownloadFailureCode.transferHttp403;
      if (!preservePartial) await _removePartial(record.id);
      await _markFailed(
        record,
        error.message,
        code: error.code,
        detail: error.detail,
        preservePartial: preservePartial,
      );
    } on DownloadDiagnosticException catch (error) {
      await _markFailed(
        record,
        error.message,
        code: error.code,
        preservePartial: true,
      );
    } catch (_) {
      await _markFailed(
        record,
        'The download could not be completed. Try again.',
        code: DownloadFailureCode.unknownDownloadFailure,
        preservePartial: true,
      );
    }
  }

  Future<DownloadTransferResult> _transferWithRetries({
    required LocalDownloadRecord record,
    required DownloadSession initialSession,
    required DownloadSessionRepository? repository,
    required DownloadCancellation cancellation,
  }) async {
    var session = initialSession;
    var attempt = 1;
    var authorizationRefreshUsed = false;

    while (true) {
      cancellation.throwIfCancelled();
      final offset = await _store.partLength(record.id);
      final current = _record(record.id) ?? record;
      await _persistOrThrow(
        current.copyWith(
          status: LocalDownloadStatus.downloading,
          bytesReceived: offset,
          progress: _progressFor(offset, current.totalBytes),
          failureMessage: null,
          failureCode: null,
          failureDetail: null,
        ),
        persist: true,
      );

      LocalDownloadByteSink? sink;
      try {
        try {
          sink = await _store.openPart(record.id, append: offset > 0);
        } catch (_) {
          throw const DownloadDiagnosticException(
            code: DownloadFailureCode.localFileOpenFailed,
            message: 'The offline file could not be created. Try again.',
          );
        }
        final progressClock = Stopwatch()..start();
        var lastProgress = Duration.zero;
        final result = await _transport.transfer(
          uri: session.downloadUri!,
          sink: sink,
          cancellation: cancellation,
          startOffset: offset,
          onProgress: (received, total) {
            final now = progressClock.elapsed;
            if (now - lastProgress < _progressThrottle &&
                (total == null || received < total)) {
              return;
            }
            lastProgress = now;
            final latest = _record(record.id) ?? record;
            _replaceInMemory(
              latest.copyWith(
                status: LocalDownloadStatus.downloading,
                progress: _progressFor(received, total),
                bytesReceived: received,
                totalBytes: total,
              ),
            );
          },
        );
        await _closeSink(sink);
        return result;
      } on DownloadRangeRestartException {
        await _closeSink(sink);
        if (offset == 0 || attempt >= _transferMaxAttempts) {
          throw const DownloadTransferException(
            'The offline file was incomplete. Try again.',
            code: DownloadFailureCode.transferLengthMismatch,
          );
        }
        attempt += 1;
        await _store.removePart(record.id);
        session = await _authorizedSession(
          recordId: record.id,
          titleId: record.titleId,
          episodeId: record.episodeId,
          quality: record.quality,
          initial: null,
          repository: repository,
          cancellation: cancellation,
        );
      } on DownloadCancelledException {
        await _closeSink(sink);
        rethrow;
      } on DownloadTransferException catch (error) {
        await _closeSink(sink);
        final refreshAuthorization =
            !authorizationRefreshUsed &&
            (error.code == DownloadFailureCode.transferHttp401 ||
                error.code == DownloadFailureCode.transferHttp403);
        final retryable = refreshAuthorization || _isTransient(error.code);
        if (!retryable || attempt >= _transferMaxAttempts) rethrow;
        if (refreshAuthorization) authorizationRefreshUsed = true;
        final partialBytes = await _store.partLength(record.id);
        final latest = _record(record.id) ?? record;
        await _persistOrThrow(
          latest.copyWith(
            status: LocalDownloadStatus.downloading,
            bytesReceived: partialBytes,
            progress: _progressFor(partialBytes, latest.totalBytes),
          ),
          persist: true,
        );
        final retryDelay = Duration(seconds: 1 << (attempt - 1));
        attempt += 1;
        final completedDelay = await Future.any<bool>([
          _transferRetryDelay(retryDelay).then((_) => true),
          cancellation.whenCancelled.then((_) => false),
        ]);
        if (!completedDelay) throw const DownloadCancelledException();
        session = await _authorizedSession(
          recordId: record.id,
          titleId: record.titleId,
          episodeId: record.episodeId,
          quality: record.quality,
          initial: null,
          repository: repository,
          cancellation: cancellation,
        );
      } catch (_) {
        await _closeSink(sink);
        rethrow;
      }
    }
  }

  Future<DownloadSession> _authorizedSession({
    required String recordId,
    required String titleId,
    required String? episodeId,
    required DownloadQuality quality,
    required DownloadSession? initial,
    required DownloadSessionRepository? repository,
    required DownloadCancellation cancellation,
  }) async {
    if (_isFreshReady(initial, quality)) return initial!;
    final DownloadSessionRepository sessions =
        repository ?? ref.read(downloadSessionRepositoryProvider);
    final startedAt = _pollClock();
    var pollAttempts = 0;
    while (_pollClock() - startedAt < _preparationBudget) {
      cancellation.throwIfCancelled();
      final session = await sessions.create(
        titleId: episodeId == null ? titleId : null,
        episodeId: episodeId,
        quality: quality,
      );
      cancellation.throwIfCancelled();
      if (session.quality != quality) {
        throw const DownloadDiagnosticException(
          code: DownloadFailureCode.sessionResponseInvalid,
          message: 'TOBY TV received an invalid download response. Try again.',
        );
      }
      switch (session.status) {
        case DownloadSessionStatus.ready:
          if (_isFreshReady(session, quality)) return session;
          throw const DownloadDiagnosticException(
            code: DownloadFailureCode.signedUrlInvalid,
            message: 'The download authorization was invalid. Try again.',
          );
        case DownloadSessionStatus.failed:
          throw _PreparationException(
            session.message,
            DownloadFailureCode.renditionPreparationFailed,
          );
        case DownloadSessionStatus.unavailable:
          throw _UnavailableException(
            session.message,
            DownloadFailureCode.renditionUnavailable,
          );
        case DownloadSessionStatus.preparing:
          pollAttempts += 1;
          _showPreparingDiagnostic(recordId, quality, pollAttempts);
          if (_pollClock() - startedAt >= _preparationBudget) {
            throw const _PreparationStillPendingException(
              'Your download is still being prepared. Check again.',
              DownloadFailureCode.renditionPreparingTimeout,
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
      DownloadFailureCode.renditionPreparingTimeout,
    );
  }

  void _showPreparingDiagnostic(
    String recordId,
    DownloadQuality quality,
    int pollAttempts,
  ) {
    final current = _record(recordId);
    if (current == null) return;
    _replaceInMemory(
      current.copyWith(
        failureCode: DownloadFailureCode.renditionPreparing,
        failureDetail:
            'Requested: ${quality.label} · Poll attempts: $pollAttempts',
      ),
    );
  }

  bool _isFreshReady(
    DownloadSession? session,
    DownloadQuality expectedQuality,
  ) =>
      session?.status == DownloadSessionStatus.ready &&
      session?.quality == expectedQuality &&
      session?.downloadUri != null &&
      session!.expiresAt != null &&
      session.expiresAt!.isAfter(
        DateTime.now().add(const Duration(seconds: 5)),
      );

  bool _isTransient(DownloadFailureCode code) => switch (code) {
    DownloadFailureCode.transferDnsFailed ||
    DownloadFailureCode.transferConnectTimeout ||
    DownloadFailureCode.transferConnectionReset ||
    DownloadFailureCode.transferConnectionClosed ||
    DownloadFailureCode.transferStreamAborted ||
    DownloadFailureCode.transferHttpClientFailed ||
    DownloadFailureCode.transferSocketFailed ||
    DownloadFailureCode.transferConnectionFailed ||
    DownloadFailureCode.transferHttp5xx ||
    DownloadFailureCode.transferLengthMismatch => true,
    _ => false,
  };

  double _progressFor(int received, int? total) => total == null || total <= 0
      ? 0
      : (received / total).clamp(0, 1).toDouble();

  Future<void> cancel(String id) async {
    if (!_isOwnedByActiveAccount(_record(id))) return;
    _cancellations[id]?.cancel();
    await _active[id];
  }

  Future<void> retry(String id) async {
    await _ready.future;
    final record = _record(id);
    if (record == null || !_isOwnedByActiveAccount(record)) return;
    if (record.status != LocalDownloadStatus.failed &&
        record.status != LocalDownloadStatus.checkAgain) {
      return;
    }
    await start(
      titleId: record.titleId,
      title: record.title,
      quality: record.quality,
      episodeId: record.episodeId,
      seriesTitle: record.seriesTitle,
      seasonNumber: record.seasonNumber,
      episodeNumber: record.episodeNumber,
      runtimeMinutes: record.runtimeMinutes,
      artworkRef: record.artworkRef,
    );
  }

  Future<bool> delete(String id) async {
    await _ready.future;
    if (!_isOwnedByActiveAccount(_record(id))) return false;
    _cancellations[id]?.cancel();
    await _active[id];
    final record = _record(id);
    if (record == null || !_isOwnedByActiveAccount(record)) return false;
    if (_store.supported && record.localFilePath != null) {
      await _store.removeFile(record.localFilePath!);
    }
    if (_store.supported) await _store.removePart(id);
    _allRecords = List.unmodifiable(
      [..._allRecords]..removeWhere((value) => value.id == id),
    );
    _publishVisibleRecords();
    if (_store.supported) await _store.save(_allRecords);
    return true;
  }

  Future<void> deleteAllOwned() async {
    await _ready.future;
    final ids = _visibleRecords(
      _allRecords,
    ).map((record) => record.id).toList(growable: false);
    Object? firstFailure;
    for (final id in ids) {
      try {
        await delete(id);
      } catch (error) {
        firstFailure ??= error;
      }
    }
    if (firstFailure != null) throw firstFailure;
  }

  bool isTransferActive(String id) => _active.containsKey(id);

  Future<void> markWatched(String id, {DateTime? watchedAt}) async {
    await _ready.future;
    final record = _record(id);
    if (!_isOwnedByActiveAccount(record) ||
        record!.status != LocalDownloadStatus.complete) {
      return;
    }
    final timestamp = (watchedAt ?? DateTime.now()).toUtc();
    if (record.watchedAt != null && !timestamp.isAfter(record.watchedAt!)) {
      return;
    }
    await _replace(record.copyWith(watchedAt: timestamp), persist: true);
  }

  Future<void> markTitleWatched(String titleId, {DateTime? watchedAt}) async {
    await _ready.future;
    final owned = _visibleRecords(_allRecords)
        .where(
          (record) =>
              record.titleId == titleId &&
              record.status == LocalDownloadStatus.complete,
        )
        .map((record) => record.id)
        .toList(growable: false);
    for (final id in owned) {
      await markWatched(id, watchedAt: watchedAt);
    }
  }

  Future<bool> clearPartial(String id) async {
    await _ready.future;
    final record = _record(id);
    if (!_isOwnedByActiveAccount(record) ||
        isTransferActive(id) ||
        record!.status == LocalDownloadStatus.queued ||
        record.status == LocalDownloadStatus.downloading) {
      return false;
    }
    if (_store.supported) await _store.removePart(id);
    await _replace(
      record.copyWith(bytesReceived: 0, progress: 0),
      persist: _store.supported,
    );
    return true;
  }

  Future<bool> isPlayable(LocalDownloadRecord record) async {
    final stored = _record(record.id);
    return _isOwnedByActiveAccount(stored) &&
        stored!.status == LocalDownloadStatus.complete &&
        stored.localFilePath != null &&
        await _store.fileExists(stored.localFilePath!);
  }

  Future<int?> actualBytes(LocalDownloadRecord record) async {
    final stored = _record(record.id);
    if (!_isOwnedByActiveAccount(stored) || !_store.supported) return null;
    if (stored!.status == LocalDownloadStatus.complete) {
      final path = stored.localFilePath;
      if (path == null) return null;
      try {
        return await _store.fileLength(path);
      } catch (_) {
        return null;
      }
    }
    try {
      return await _store.partLength(stored.id);
    } catch (_) {
      return null;
    }
  }

  LocalDownloadRecord? _record(String id) {
    for (final record in _allRecords) {
      if (record.id == id) return record;
    }
    return null;
  }

  Future<void> _markFailed(
    LocalDownloadRecord record,
    String message, {
    DownloadFailureCode? code,
    String? detail,
    bool preservePartial = false,
  }) async {
    final current = _record(record.id) ?? record;
    final bytes = preservePartial && _store.supported
        ? await _store.partLength(record.id)
        : 0;
    if (preservePartial && bytes == 0) await _removePartial(record.id);
    await _replaceFailure(
      current.copyWith(
        status: LocalDownloadStatus.failed,
        progress: _progressFor(bytes, current.totalBytes),
        bytesReceived: bytes,
        totalBytes: preservePartial ? current.totalBytes : null,
        localFilePath: null,
        completedAt: null,
        failureMessage: message,
        failureCode: code,
        failureDetail: detail,
      ),
    );
  }

  Future<void> _markCheckAgain(
    LocalDownloadRecord record,
    String message,
    DownloadFailureCode code,
  ) async {
    final current = _record(record.id) ?? record;
    final bytes = _store.supported ? await _store.partLength(record.id) : 0;
    await _replaceFailure(
      current.copyWith(
        status: LocalDownloadStatus.checkAgain,
        progress: _progressFor(bytes, current.totalBytes),
        bytesReceived: bytes,
        localFilePath: null,
        completedAt: null,
        failureMessage: message,
        failureCode: code,
        failureDetail: null,
      ),
    );
  }

  Future<void> _markUnavailable(
    LocalDownloadRecord record,
    String message,
    DownloadFailureCode code,
  ) => _replaceFailure(
    record.copyWith(
      status: LocalDownloadStatus.unavailable,
      progress: 0,
      bytesReceived: 0,
      totalBytes: null,
      localFilePath: null,
      completedAt: null,
      failureMessage: message,
      failureCode: code,
      failureDetail: null,
    ),
  );

  Future<void> _replaceFailure(LocalDownloadRecord record) async {
    _replaceInMemory(record);
    if (!_store.supported) return;
    try {
      await _store.save(_allRecords);
    } catch (_) {
      _replaceInMemory(
        record.copyWith(
          failureMessage:
              'Download state could not be saved. Close TOBY TV and try again.',
          failureCode: DownloadFailureCode.manifestWriteFailed,
          failureDetail: null,
        ),
      );
    }
  }

  Future<void> _persistOrThrow(
    LocalDownloadRecord record, {
    required bool persist,
  }) async {
    try {
      await _replace(record, persist: persist);
    } catch (_) {
      throw const DownloadDiagnosticException(
        code: DownloadFailureCode.manifestWriteFailed,
        message: 'Download state could not be saved. Try again.',
      );
    }
  }

  Future<void> _closeSink(LocalDownloadByteSink? sink) async {
    try {
      await sink?.close();
    } catch (_) {
      // Preserve the original safe diagnostic.
    }
  }

  Future<void> _removePartial(String recordId) async {
    if (!_store.supported) return;
    try {
      await _store.removePart(recordId);
    } catch (_) {
      // Preserve the original safe diagnostic.
    }
  }

  Future<void> _replace(
    LocalDownloadRecord record, {
    required bool persist,
  }) async {
    _replaceInMemory(record);
    if (persist) await _store.save(_allRecords);
  }

  void _replaceInMemory(LocalDownloadRecord record) {
    final next = [..._allRecords];
    final index = next.indexWhere((value) => value.id == record.id);
    if (index < 0) {
      next.insert(0, record);
    } else {
      next[index] = record;
    }
    _allRecords = List.unmodifiable(next);
    _publishVisibleRecords();
  }

  bool _isOwnedByActiveAccount(LocalDownloadRecord? record) {
    final owner = _activeOwner;
    return owner != null && record != null && owner.owns(record);
  }

  List<LocalDownloadRecord> _visibleRecords(
    Iterable<LocalDownloadRecord> records,
  ) {
    final owner = _activeOwner;
    if (owner == null) return const [];
    return List.unmodifiable(records.where(owner.owns));
  }

  void _publishVisibleRecords() {
    state = state.copyWith(records: _visibleRecords(_allRecords), error: null);
  }
}

class _PreparationException implements Exception {
  const _PreparationException(this.message, this.code);
  final String message;
  final DownloadFailureCode code;
}

class _PreparationStillPendingException extends _PreparationException {
  const _PreparationStillPendingException(super.message, super.code);
}

class _UnavailableException extends _PreparationException {
  const _UnavailableException(super.message, super.code);
}

const _unset = Object();
