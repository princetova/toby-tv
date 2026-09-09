import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../product/application/local_preferences.dart';
import '../data/local_download_store.dart';
import '../domain/local_download.dart';
import '../domain/smart_storage.dart';
import 'local_download_manager.dart';

final smartStorageControllerProvider =
    AsyncNotifierProvider<SmartStorageController, SmartStorageSnapshot>(
      SmartStorageController.new,
    );

class SmartStorageController extends AsyncNotifier<SmartStorageSnapshot> {
  static const _policyPrefix = 'downloads.cleanupPolicy.';

  late LocalDownloadStore _store;
  late LocalDownloadManager _manager;
  late LocalPreferenceStore _preferences;
  LocalDownloadOwnerScope? _owner;
  Future<void>? _activeRefresh;
  Future<StorageCleanupResult>? _activeCleanup;
  var _generation = 0;

  @override
  Future<SmartStorageSnapshot> build() async {
    final generation = ++_generation;
    _owner = ref.watch(localDownloadOwnerScopeProvider);
    _store = ref.read(localDownloadStoreProvider);
    _manager = ref.read(localDownloadManagerProvider.notifier);
    _preferences = ref.read(localPreferenceStoreProvider);
    final owner = _owner;
    if (owner == null || !_store.supported) {
      return SmartStorageSnapshot.empty();
    }
    await _manager.initialized;
    final policy = await _loadPolicy(owner);
    var snapshot = await _calculate(policy);
    if (!_isCurrent(owner, generation)) return SmartStorageSnapshot.empty();
    final automatic = await _targetsForPolicy(snapshot, policy);
    if (automatic.isNotEmpty) {
      await _delete(automatic);
      snapshot = await _calculate(policy);
    }
    return _isCurrent(owner, generation)
        ? snapshot
        : SmartStorageSnapshot.empty();
  }

  Future<void> refresh() {
    final active = _activeRefresh;
    if (active != null) return active;
    final owner = _owner;
    if (owner == null) return Future.value();
    final generation = _generation;
    late final Future<void> operation;
    operation = _refresh(owner, generation).whenComplete(() {
      if (identical(_activeRefresh, operation)) _activeRefresh = null;
    });
    _activeRefresh = operation;
    return operation;
  }

  Future<void> _refresh(LocalDownloadOwnerScope owner, int generation) async {
    final previous = state.value;
    if (previous != null) {
      state = AsyncData(previous.copyWith(refreshing: true, message: null));
    }
    try {
      final policy = previous?.policy ?? await _loadPolicy(owner);
      var next = await _calculate(policy);
      if (!_isCurrent(owner, generation)) return;
      final automatic = await _targetsForPolicy(next, policy);
      if (automatic.isNotEmpty) {
        final result = await _delete(automatic);
        next = (await _calculate(policy)).copyWith(
          message: result.failedCount == 0
              ? '${result.removedCount} download${result.removedCount == 1 ? '' : 's'} removed by your cleanup policy.'
              : 'Some automatic cleanup items could not be removed.',
        );
      }
      if (_isCurrent(owner, generation)) state = AsyncData(next);
    } catch (error, stackTrace) {
      if (!_isCurrent(owner, generation)) return;
      state = previous == null
          ? AsyncError(error, stackTrace)
          : AsyncData(
              previous.copyWith(
                refreshing: false,
                message: 'Storage could not be refreshed. Try again.',
              ),
            );
    }
  }

  Future<void> setPolicy(AutomaticCleanupPolicy policy) async {
    final owner = _owner;
    if (owner == null) return;
    await _preferences.setString(
      '$_policyPrefix${owner.storageNamespace}',
      policy.name,
    );
    final current = state.value ?? SmartStorageSnapshot.empty();
    state = AsyncData(current.copyWith(policy: policy, message: null));
    await refresh();
  }

  Future<StorageCleanupResult> deleteSelected(Set<String> recordIds) {
    final current = state.value;
    final targets =
        current?.downloads
            .where((item) => recordIds.contains(item.record.id))
            .toList(growable: false) ??
        const <SmartStorageDownload>[];
    return _runCleanup(targets);
  }

  Future<StorageCleanupResult> removeWatched() {
    final targets = state.value?.watchedDownloads ?? const [];
    return _runCleanup(targets);
  }

  Future<StorageCleanupResult> _runCleanup(List<SmartStorageDownload> targets) {
    final active = _activeCleanup;
    if (active != null) return active;
    final owner = _owner;
    if (owner == null || targets.isEmpty) {
      return Future.value(StorageCleanupResult.none);
    }
    final generation = _generation;
    late final Future<StorageCleanupResult> operation;
    operation = _delete(targets)
        .then((result) async {
          if (_isCurrent(owner, generation)) {
            final policy = state.value?.policy ?? AutomaticCleanupPolicy.never;
            state = AsyncData(
              (await _calculate(
                policy,
              )).copyWith(message: _cleanupMessage(result)),
            );
          }
          return result;
        })
        .whenComplete(() {
          if (identical(_activeCleanup, operation)) _activeCleanup = null;
        });
    _activeCleanup = operation;
    return operation;
  }

  Future<StorageCleanupResult> clearTemporaryFiles() async {
    final active = _activeCleanup;
    if (active != null) return active;
    final owner = _owner;
    if (owner == null) return StorageCleanupResult.none;
    final generation = _generation;
    late final Future<StorageCleanupResult> operation;
    operation = _clearTemporary(owner, generation).whenComplete(() {
      if (identical(_activeCleanup, operation)) _activeCleanup = null;
    });
    _activeCleanup = operation;
    return operation;
  }

  Future<StorageCleanupResult> _clearTemporary(
    LocalDownloadOwnerScope owner,
    int generation,
  ) async {
    var removed = 0;
    var failed = 0;
    var freed = 0;
    final records = ref.read(localDownloadManagerProvider).records;
    for (final record in records) {
      if (!_isCurrent(owner, generation) ||
          _manager.isTransferActive(record.id) ||
          record.status == LocalDownloadStatus.queued ||
          record.status == LocalDownloadStatus.downloading) {
        continue;
      }
      final bytes = await _safePartLength(record.id);
      if (bytes <= 0) continue;
      try {
        if (await _manager.clearPartial(record.id)) {
          removed++;
          freed += bytes;
        }
      } catch (_) {
        failed++;
      }
    }
    final orphanStore = _store;
    if (_isCurrent(owner, generation) && orphanStore is LocalOrphanPartStore) {
      final orphanResult = await (orphanStore as LocalOrphanPartStore)
          .clearOrphanParts(
            ownerStorageNamespace: owner.storageNamespace,
            knownRecordIds: records.map((record) => record.id).toSet(),
          );
      removed += orphanResult.count;
      freed += orphanResult.bytes;
      failed += orphanResult.failedCount;
    }
    final result = StorageCleanupResult(
      removedCount: removed,
      freedBytes: freed,
      failedCount: failed,
    );
    if (_isCurrent(owner, generation)) {
      final policy = state.value?.policy ?? AutomaticCleanupPolicy.never;
      state = AsyncData(
        (await _calculate(policy)).copyWith(message: _cleanupMessage(result)),
      );
    }
    return result;
  }

  Future<SmartStorageSnapshot> _calculate(AutomaticCleanupPolicy policy) async {
    final records = ref.read(localDownloadManagerProvider).records;
    final downloads = <SmartStorageDownload>[];
    var downloadBytes = 0;
    var temporaryBytes = 0;
    var clearableTemporaryBytes = 0;
    for (final record in records) {
      if (record.status == LocalDownloadStatus.complete) {
        final path = record.localFilePath;
        final bytes = path == null ? null : await _safeFileLength(path);
        final missing = bytes == null;
        final actual = bytes ?? 0;
        downloadBytes += actual;
        downloads.add(
          SmartStorageDownload(
            record: record,
            actualBytes: actual,
            fileMissing: missing,
          ),
        );
      } else {
        final partBytes = await _safePartLength(record.id);
        temporaryBytes += partBytes;
        if (!_manager.isTransferActive(record.id) &&
            record.status != LocalDownloadStatus.queued &&
            record.status != LocalDownloadStatus.downloading) {
          clearableTemporaryBytes += partBytes;
        }
      }
    }
    final orphanStore = _store;
    final owner = _owner;
    if (orphanStore is LocalOrphanPartStore && owner != null) {
      final orphanResult = await (orphanStore as LocalOrphanPartStore)
          .inspectOrphanParts(
            ownerStorageNamespace: owner.storageNamespace,
            knownRecordIds: records.map((record) => record.id).toSet(),
          );
      temporaryBytes += orphanResult.bytes;
      clearableTemporaryBytes += orphanResult.bytes;
    }
    return SmartStorageSnapshot(
      policy: policy,
      downloads: List.unmodifiable(downloads),
      downloadBytes: downloadBytes,
      temporaryBytes: temporaryBytes,
      clearableTemporaryBytes: clearableTemporaryBytes,
    );
  }

  Future<List<SmartStorageDownload>> _targetsForPolicy(
    SmartStorageSnapshot snapshot,
    AutomaticCleanupPolicy policy,
  ) async {
    if (policy == AutomaticCleanupPolicy.never) return const [];
    final retention = policy.retention;
    final cutoff = retention == null
        ? null
        : DateTime.now().toUtc().subtract(retention);
    return snapshot.watchedDownloads
        .where((item) {
          final watchedAt = item.record.watchedAt;
          return watchedAt != null &&
              (cutoff == null || !watchedAt.isAfter(cutoff));
        })
        .toList(growable: false);
  }

  Future<StorageCleanupResult> _delete(
    List<SmartStorageDownload> targets,
  ) async {
    var removed = 0;
    var failed = 0;
    var freed = 0;
    for (final target in targets) {
      try {
        if (await _manager.delete(target.record.id)) {
          removed++;
          freed += target.actualBytes;
        }
      } catch (_) {
        failed++;
      }
    }
    return StorageCleanupResult(
      removedCount: removed,
      freedBytes: freed,
      failedCount: failed,
    );
  }

  Future<AutomaticCleanupPolicy> _loadPolicy(
    LocalDownloadOwnerScope owner,
  ) async {
    final saved = await _preferences.getString(
      '$_policyPrefix${owner.storageNamespace}',
    );
    return AutomaticCleanupPolicy.values.firstWhere(
      (value) => value.name == saved,
      orElse: () => AutomaticCleanupPolicy.never,
    );
  }

  Future<int?> _safeFileLength(String path) async {
    try {
      return await _store.fileLength(path);
    } catch (_) {
      return null;
    }
  }

  Future<int> _safePartLength(String recordId) async {
    try {
      return await _store.partLength(recordId);
    } catch (_) {
      return 0;
    }
  }

  bool _isCurrent(LocalDownloadOwnerScope owner, int generation) =>
      _generation == generation && _owner == owner;

  String _cleanupMessage(StorageCleanupResult result) {
    if (result.removedCount == 0 && result.failedCount == 0) {
      return 'Nothing needed to be removed.';
    }
    if (result.failedCount > 0) {
      return '${result.removedCount} removed; ${result.failedCount} could not be removed.';
    }
    return '${result.removedCount} item${result.removedCount == 1 ? '' : 's'} removed · ${formatStorageBytes(result.freedBytes)} freed.';
  }
}
