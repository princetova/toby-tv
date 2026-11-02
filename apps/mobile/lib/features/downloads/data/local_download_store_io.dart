import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import '../domain/local_download.dart';
import 'local_download_store.dart';

LocalDownloadStore createLocalDownloadStore() => IoLocalDownloadStore();

class IoLocalDownloadStore implements LocalDownloadStore, LocalOrphanPartStore {
  static const _temporaryTraversalLimit = 500;
  IoLocalDownloadStore({Directory? root}) : _providedRoot = root;

  final Directory? _providedRoot;
  Directory? _resolvedRoot;

  @override
  bool get supported => true;

  Future<Directory> get _root async {
    final existing = _resolvedRoot;
    if (existing != null) return existing;
    final base = _providedRoot ?? await getApplicationSupportDirectory();
    final root = Directory(
      '${base.path}${Platform.pathSeparator}offline_movies',
    );
    await root.create(recursive: true);
    return _resolvedRoot = root;
  }

  Future<File> get _manifest async =>
      File('${(await _root).path}${Platform.pathSeparator}downloads.json');

  @override
  Future<List<LocalDownloadRecord>> load() async {
    final manifest = await _manifest;
    final backup = File('${manifest.path}.bak');
    for (final candidate in [manifest, backup]) {
      try {
        if (!await candidate.exists()) continue;
        final decoded = jsonDecode(await candidate.readAsString());
        if (decoded is! List<dynamic>) continue;
        return decoded
            .whereType<Map<String, dynamic>>()
            .map(LocalDownloadRecord.fromJson)
            .toList(growable: false);
      } catch (_) {
        // Try the backup before failing safely as an empty collection.
      }
    }
    return const [];
  }

  @override
  Future<void> save(List<LocalDownloadRecord> records) async {
    final manifest = await _manifest;
    final temporary = File('${manifest.path}.tmp');
    final backup = File('${manifest.path}.bak');
    await temporary.writeAsString(
      jsonEncode(records.map((record) => record.toJson()).toList()),
      flush: true,
    );
    if (await backup.exists()) await backup.delete();
    if (await manifest.exists()) await manifest.rename(backup.path);
    try {
      await temporary.rename(manifest.path);
      if (await backup.exists()) await backup.delete();
    } catch (_) {
      if (await backup.exists() && !await manifest.exists()) {
        await backup.rename(manifest.path);
      }
      rethrow;
    }
  }

  @override
  Future<int> partLength(String recordId) async {
    final file = File(await _partPath(recordId));
    return await file.exists() ? file.length() : 0;
  }

  @override
  Future<LocalDownloadByteSink> openPart(
    String recordId, {
    bool append = false,
  }) async {
    final file = File(await _partPath(recordId));
    return _IoDownloadByteSink(
      file.openWrite(mode: append ? FileMode.append : FileMode.write),
    );
  }

  @override
  Future<String> promotePart(String recordId) async {
    final part = File(await _partPath(recordId));
    if (!await part.exists()) throw StateError('Partial download is missing.');
    final target = File(await _finalPath(recordId));
    if (await target.exists()) await target.delete();
    return (await part.rename(target.path)).path;
  }

  @override
  Future<void> removePart(String recordId) async {
    final part = File(await _partPath(recordId));
    if (await part.exists()) await part.delete();
  }

  @override
  Future<void> removeFile(String path) async {
    final file = await _approvedCompletedFile(path);
    if (await FileSystemEntity.type(file.path, followLinks: false) ==
        FileSystemEntityType.file) {
      await file.delete();
    }
  }

  @override
  Future<bool> fileExists(String path) async {
    try {
      final file = await _approvedCompletedFile(path);
      return await FileSystemEntity.type(file.path, followLinks: false) ==
          FileSystemEntityType.file;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<int?> fileLength(String path) async {
    final file = await _approvedCompletedFile(path);
    if (await FileSystemEntity.type(file.path, followLinks: false) !=
        FileSystemEntityType.file) {
      return null;
    }
    return file.length();
  }

  Future<File> _approvedCompletedFile(String path) async {
    final rootPath = _normalizedAbsolute((await _root).path);
    final file = File(path).absolute;
    final filePath = _normalizedAbsolute(file.path);
    final parentPath = _normalizedAbsolute(file.parent.path);
    if (parentPath != rootPath || !filePath.endsWith('.mp4')) {
      throw StateError('Download path is outside TOBY TV storage.');
    }
    return file;
  }

  String _normalizedAbsolute(String value) {
    final normalized = File(value).absolute.path.replaceAll('\\', '/');
    return Platform.isWindows ? normalized.toLowerCase() : normalized;
  }

  Future<String> _partPath(String id) async =>
      '${(await _root).path}${Platform.pathSeparator}${_safeName(id)}.part';

  Future<String> _finalPath(String id) async =>
      '${(await _root).path}${Platform.pathSeparator}${_safeName(id)}.mp4';

  String _safeName(String value) =>
      value.replaceAll(RegExp('[^A-Za-z0-9_-]'), '_');

  @override
  Future<LocalOrphanPartResult> inspectOrphanParts({
    required String ownerStorageNamespace,
    required Set<String> knownRecordIds,
  }) => _orphanParts(
    ownerStorageNamespace: ownerStorageNamespace,
    knownRecordIds: knownRecordIds,
    remove: false,
  );

  @override
  Future<LocalOrphanPartResult> clearOrphanParts({
    required String ownerStorageNamespace,
    required Set<String> knownRecordIds,
  }) => _orphanParts(
    ownerStorageNamespace: ownerStorageNamespace,
    knownRecordIds: knownRecordIds,
    remove: true,
  );

  Future<LocalOrphanPartResult> _orphanParts({
    required String ownerStorageNamespace,
    required Set<String> knownRecordIds,
    required bool remove,
  }) async {
    final prefix = '${_safeName(ownerStorageNamespace)}_';
    final knownNames = knownRecordIds
        .map((id) => '${_safeName(id)}.part')
        .toSet();
    var count = 0;
    var bytes = 0;
    var failed = 0;
    var inspected = 0;
    await for (final entity in (await _root).list(followLinks: false)) {
      if (inspected++ >= _temporaryTraversalLimit) break;
      if (await FileSystemEntity.type(entity.path, followLinks: false) !=
          FileSystemEntityType.file) {
        continue;
      }
      final name = entity.uri.pathSegments.last;
      if (!name.startsWith(prefix) ||
          !name.endsWith('.part') ||
          knownNames.contains(name)) {
        continue;
      }
      try {
        final file = File(entity.path);
        final length = await file.length();
        if (remove) await file.delete();
        count++;
        bytes += length;
      } catch (_) {
        failed++;
      }
    }
    return LocalOrphanPartResult(
      count: count,
      bytes: bytes,
      failedCount: failed,
    );
  }
}

class _IoDownloadByteSink implements LocalDownloadByteSink {
  static const _flushThresholdBytes = 256 * 1024;

  _IoDownloadByteSink(this._sink);

  final IOSink _sink;
  var _closed = false;
  var _bufferedBytes = 0;

  @override
  Future<void> add(List<int> bytes) async {
    if (_closed) throw StateError('Download sink is closed.');
    _sink.add(bytes);
    _bufferedBytes += bytes.length;
    // IOSink.add is deliberately non-blocking. Bound the outstanding write
    // buffer during a large Mux MP4 transfer so Android does not retain the
    // entire response in memory before it reaches app-private storage.
    if (_bufferedBytes >= _flushThresholdBytes) {
      await _sink.flush();
      _bufferedBytes = 0;
    }
  }

  @override
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    await _sink.flush();
    await _sink.close();
  }
}
