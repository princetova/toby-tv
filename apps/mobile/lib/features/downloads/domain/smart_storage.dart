import 'local_download.dart';

enum AutomaticCleanupPolicy {
  never,
  watched,
  watchedAfter7Days,
  watchedAfter30Days;

  String get label => switch (this) {
    AutomaticCleanupPolicy.never => 'Never automatically remove downloads',
    AutomaticCleanupPolicy.watched => 'Remove watched downloads',
    AutomaticCleanupPolicy.watchedAfter7Days =>
      'Remove watched downloads after 7 days',
    AutomaticCleanupPolicy.watchedAfter30Days =>
      'Remove watched downloads after 30 days',
  };

  Duration? get retention => switch (this) {
    AutomaticCleanupPolicy.never || AutomaticCleanupPolicy.watched => null,
    AutomaticCleanupPolicy.watchedAfter7Days => const Duration(days: 7),
    AutomaticCleanupPolicy.watchedAfter30Days => const Duration(days: 30),
  };
}

class SmartStorageDownload {
  const SmartStorageDownload({
    required this.record,
    required this.actualBytes,
    required this.fileMissing,
  });

  final LocalDownloadRecord record;
  final int actualBytes;
  final bool fileMissing;

  bool get watched => record.watchedAt != null;
}

class SmartStorageSnapshot {
  const SmartStorageSnapshot({
    required this.policy,
    required this.downloads,
    required this.downloadBytes,
    required this.temporaryBytes,
    required this.clearableTemporaryBytes,
    this.refreshing = false,
    this.message,
  });

  factory SmartStorageSnapshot.empty({
    AutomaticCleanupPolicy policy = AutomaticCleanupPolicy.never,
  }) => SmartStorageSnapshot(
    policy: policy,
    downloads: const [],
    downloadBytes: 0,
    temporaryBytes: 0,
    clearableTemporaryBytes: 0,
  );

  final AutomaticCleanupPolicy policy;
  final List<SmartStorageDownload> downloads;
  final int downloadBytes;
  final int temporaryBytes;
  final int clearableTemporaryBytes;
  final bool refreshing;
  final String? message;

  int get totalBytes => downloadBytes + temporaryBytes;

  List<SmartStorageDownload> get largestDownloads {
    final items = downloads
        .where((item) => !item.fileMissing && item.actualBytes > 0)
        .toList(growable: false);
    items.sort((left, right) {
      final bytes = right.actualBytes.compareTo(left.actualBytes);
      return bytes != 0
          ? bytes
          : left.record.title.compareTo(right.record.title);
    });
    return items;
  }

  List<SmartStorageDownload> get watchedDownloads => downloads
      .where((item) => item.watched && !item.fileMissing)
      .toList(growable: false);

  int get watchedBytes =>
      watchedDownloads.fold(0, (total, item) => total + item.actualBytes);

  SmartStorageSnapshot copyWith({
    AutomaticCleanupPolicy? policy,
    List<SmartStorageDownload>? downloads,
    int? downloadBytes,
    int? temporaryBytes,
    int? clearableTemporaryBytes,
    bool? refreshing,
    Object? message = _unset,
  }) => SmartStorageSnapshot(
    policy: policy ?? this.policy,
    downloads: downloads ?? this.downloads,
    downloadBytes: downloadBytes ?? this.downloadBytes,
    temporaryBytes: temporaryBytes ?? this.temporaryBytes,
    clearableTemporaryBytes:
        clearableTemporaryBytes ?? this.clearableTemporaryBytes,
    refreshing: refreshing ?? this.refreshing,
    message: identical(message, _unset) ? this.message : message as String?,
  );
}

class StorageCleanupResult {
  const StorageCleanupResult({
    required this.removedCount,
    required this.freedBytes,
    required this.failedCount,
  });

  static const none = StorageCleanupResult(
    removedCount: 0,
    freedBytes: 0,
    failedCount: 0,
  );

  final int removedCount;
  final int freedBytes;
  final int failedCount;
}

String formatStorageBytes(int bytes) {
  final safe = bytes < 0 ? 0 : bytes;
  const kib = 1024;
  const mib = kib * 1024;
  const gib = mib * 1024;
  if (safe < kib) return '$safe B';
  if (safe < mib) return '${_display(safe / kib)} KB';
  if (safe < gib) return '${_display(safe / mib)} MB';
  return '${_display(safe / gib)} GB';
}

String _display(double value) {
  final decimals = value >= 100 ? 0 : (value >= 10 ? 1 : 2);
  return value.toStringAsFixed(decimals).replaceFirst(RegExp(r'\.0+$'), '');
}

const _unset = Object();
