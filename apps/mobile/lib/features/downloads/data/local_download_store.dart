import '../domain/local_download.dart';

abstract interface class LocalDownloadByteSink {
  Future<void> add(List<int> bytes);
  Future<void> close();
}

abstract interface class LocalDownloadStore {
  bool get supported;

  Future<List<LocalDownloadRecord>> load();
  Future<void> save(List<LocalDownloadRecord> records);
  Future<int> partLength(String recordId);
  Future<LocalDownloadByteSink> openPart(
    String recordId, {
    bool append = false,
  });
  Future<String> promotePart(String recordId);
  Future<void> removePart(String recordId);
  Future<void> removeFile(String path);
  Future<bool> fileExists(String path);
  Future<int?> fileLength(String path);
}

class LocalOrphanPartResult {
  const LocalOrphanPartResult({
    required this.count,
    required this.bytes,
    this.failedCount = 0,
  });

  static const none = LocalOrphanPartResult(count: 0, bytes: 0);

  final int count;
  final int bytes;
  final int failedCount;
}

abstract interface class LocalOrphanPartStore {
  Future<LocalOrphanPartResult> inspectOrphanParts({
    required String ownerStorageNamespace,
    required Set<String> knownRecordIds,
  });

  Future<LocalOrphanPartResult> clearOrphanParts({
    required String ownerStorageNamespace,
    required Set<String> knownRecordIds,
  });
}
