import '../domain/local_download.dart';
import 'local_download_store.dart';

LocalDownloadStore createLocalDownloadStore() =>
    const UnsupportedLocalDownloadStore();

class UnsupportedLocalDownloadStore implements LocalDownloadStore {
  const UnsupportedLocalDownloadStore();

  @override
  bool get supported => false;

  @override
  Future<bool> fileExists(String path) async => false;

  @override
  Future<int?> fileLength(String path) async => null;

  @override
  Future<List<LocalDownloadRecord>> load() async => const [];

  @override
  Future<int> partLength(String recordId) async => 0;

  @override
  Future<LocalDownloadByteSink> openPart(
    String recordId, {
    bool append = false,
  }) => throw UnsupportedError('Offline saving requires the mobile app.');

  @override
  Future<String> promotePart(String recordId) =>
      throw UnsupportedError('Offline saving requires the mobile app.');

  @override
  Future<void> removeFile(String path) async {}

  @override
  Future<void> removePart(String recordId) async {}

  @override
  Future<void> save(List<LocalDownloadRecord> records) async {}
}
