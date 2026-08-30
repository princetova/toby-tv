import '../domain/local_download.dart';

abstract interface class LocalDownloadByteSink {
  Future<void> add(List<int> bytes);
  Future<void> close();
}

abstract interface class LocalDownloadStore {
  bool get supported;

  Future<List<LocalDownloadRecord>> load();
  Future<void> save(List<LocalDownloadRecord> records);
  Future<LocalDownloadByteSink> openPart(String recordId);
  Future<String> promotePart(String recordId);
  Future<void> removePart(String recordId);
  Future<void> removeFile(String path);
  Future<bool> fileExists(String path);
}
