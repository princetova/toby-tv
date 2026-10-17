import 'dart:convert';

import 'download_diagnostics.dart';
import 'download_session.dart';

enum LocalDownloadStatus {
  queued,
  checkAgain,
  unavailable,
  downloading,
  failed,
  complete,
}

class LocalDownloadRecord {
  const LocalDownloadRecord({
    required this.id,
    required this.titleId,
    required this.title,
    required this.quality,
    required this.status,
    required this.progress,
    required this.bytesReceived,
    required this.createdAt,
    this.ownerAccountId,
    this.episodeId,
    this.seriesTitle,
    this.seasonNumber,
    this.episodeNumber,
    this.runtimeMinutes,
    this.artworkRef,
    this.mediaVersion,
    this.totalBytes,
    this.localFilePath,
    this.completedAt,
    this.watchedAt,
    this.failureMessage,
    this.failureCode,
    this.failureDetail,
  });

  factory LocalDownloadRecord.fromJson(Map<String, dynamic> json) {
    final status = LocalDownloadStatus.values.byName(
      json['status'] as String? ?? '',
    );
    final progress = (json['progress'] as num?)?.toDouble() ?? 0;
    final bytesReceived = json['bytesReceived'] as int? ?? 0;
    final totalBytes = json['totalBytes'] as int?;
    final createdAt = DateTime.parse(json['createdAt'] as String);
    final completedAtValue = json['completedAt'] as String?;
    final watchedAtValue = json['watchedAt'] as String?;
    return LocalDownloadRecord(
      id: json['id'] as String,
      titleId: json['titleId'] as String,
      title: json['title'] as String,
      quality: DownloadQuality.fromApiValue(json['quality'] as String),
      status: status,
      progress: progress.clamp(0, 1),
      bytesReceived: bytesReceived < 0 ? 0 : bytesReceived,
      totalBytes: totalBytes != null && totalBytes > 0 ? totalBytes : null,
      localFilePath: json['localFilePath'] as String?,
      createdAt: createdAt,
      ownerAccountId: _nonEmptyString(json['ownerAccountId']),
      episodeId: _nonEmptyString(json['episodeId']),
      seriesTitle: _nonEmptyString(json['seriesTitle']),
      seasonNumber: json['seasonNumber'] as int?,
      episodeNumber: json['episodeNumber'] as int?,
      runtimeMinutes: json['runtimeMinutes'] as int?,
      artworkRef: _nonEmptyString(json['artworkRef']),
      mediaVersion: _nonEmptyString(json['mediaVersion']),
      completedAt: completedAtValue == null
          ? null
          : DateTime.parse(completedAtValue),
      watchedAt: watchedAtValue == null ? null : DateTime.parse(watchedAtValue),
      failureMessage: json['failureMessage'] as String?,
      failureCode: DownloadFailureCode.tryParse(json['failureCode'] as String?),
      failureDetail: json['failureDetail'] as String?,
    );
  }

  static String stableId(String titleId, DownloadQuality quality) =>
      '$titleId:${quality.apiValue}';

  /// Existing movie ids deliberately stay unchanged so prior offline files are
  /// retained. Episode ids are namespaced by the concrete episode, never the
  /// parent series title.
  static String stableEpisodeId(String episodeId, DownloadQuality quality) =>
      'episode:$episodeId:${quality.apiValue}';

  static String ownedId(
    LocalDownloadOwnerScope owner,
    String titleId,
    DownloadQuality quality,
  ) => '${owner.storageNamespace}:${stableId(titleId, quality)}';

  final String id;
  final String titleId;
  final String title;
  final DownloadQuality quality;
  final LocalDownloadStatus status;
  final double progress;
  final int bytesReceived;
  final int? totalBytes;
  final String? localFilePath;
  final DateTime createdAt;
  final String? ownerAccountId;
  final String? episodeId;
  final String? seriesTitle;
  final int? seasonNumber;
  final int? episodeNumber;
  final int? runtimeMinutes;
  final String? artworkRef;
  final String? mediaVersion;
  final DateTime? completedAt;
  final DateTime? watchedAt;
  final String? failureMessage;
  final DownloadFailureCode? failureCode;
  final String? failureDetail;

  LocalDownloadRecord copyWith({
    LocalDownloadStatus? status,
    double? progress,
    int? bytesReceived,
    Object? totalBytes = _unset,
    Object? localFilePath = _unset,
    Object? completedAt = _unset,
    Object? watchedAt = _unset,
    Object? failureMessage = _unset,
    Object? failureCode = _unset,
    Object? failureDetail = _unset,
    Object? mediaVersion = _unset,
  }) => LocalDownloadRecord(
    id: id,
    titleId: titleId,
    title: title,
    quality: quality,
    status: status ?? this.status,
    progress: (progress ?? this.progress).clamp(0, 1),
    bytesReceived: bytesReceived ?? this.bytesReceived,
    totalBytes: identical(totalBytes, _unset)
        ? this.totalBytes
        : totalBytes as int?,
    localFilePath: identical(localFilePath, _unset)
        ? this.localFilePath
        : localFilePath as String?,
    createdAt: createdAt,
    ownerAccountId: ownerAccountId,
    episodeId: episodeId,
    seriesTitle: seriesTitle,
    seasonNumber: seasonNumber,
    episodeNumber: episodeNumber,
    runtimeMinutes: runtimeMinutes,
    artworkRef: artworkRef,
    mediaVersion: identical(mediaVersion, _unset)
        ? this.mediaVersion
        : mediaVersion as String?,
    completedAt: identical(completedAt, _unset)
        ? this.completedAt
        : completedAt as DateTime?,
    watchedAt: identical(watchedAt, _unset)
        ? this.watchedAt
        : watchedAt as DateTime?,
    failureMessage: identical(failureMessage, _unset)
        ? this.failureMessage
        : failureMessage as String?,
    failureCode: identical(failureCode, _unset)
        ? this.failureCode
        : failureCode as DownloadFailureCode?,
    failureDetail: identical(failureDetail, _unset)
        ? this.failureDetail
        : failureDetail as String?,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'titleId': titleId,
    'title': title,
    'quality': quality.apiValue,
    'status': status.name,
    'progress': progress,
    'bytesReceived': bytesReceived,
    if (totalBytes != null) 'totalBytes': totalBytes,
    if (localFilePath != null) 'localFilePath': localFilePath,
    'createdAt': createdAt.toUtc().toIso8601String(),
    if (ownerAccountId != null) 'ownerAccountId': ownerAccountId,
    if (episodeId != null) 'episodeId': episodeId,
    if (seriesTitle != null) 'seriesTitle': seriesTitle,
    if (seasonNumber != null) 'seasonNumber': seasonNumber,
    if (episodeNumber != null) 'episodeNumber': episodeNumber,
    if (runtimeMinutes != null) 'runtimeMinutes': runtimeMinutes,
    if (artworkRef != null) 'artworkRef': artworkRef,
    if (mediaVersion != null) 'mediaVersion': mediaVersion,
    if (completedAt != null)
      'completedAt': completedAt!.toUtc().toIso8601String(),
    if (watchedAt != null) 'watchedAt': watchedAt!.toUtc().toIso8601String(),
    if (failureMessage != null) 'failureMessage': failureMessage,
    if (failureCode != null) 'failureCode': failureCode!.wireValue,
    if (failureDetail != null) 'failureDetail': failureDetail,
  };
}

class LocalDownloadOwnerScope {
  const LocalDownloadOwnerScope({required this.accountId});

  final String accountId;

  String get storageNamespace =>
      base64Url.encode(utf8.encode(accountId)).replaceAll('=', '');

  bool owns(LocalDownloadRecord record) =>
      record.ownerAccountId != null && record.ownerAccountId == accountId;

  @override
  bool operator ==(Object other) =>
      other is LocalDownloadOwnerScope && other.accountId == accountId;

  @override
  int get hashCode => accountId.hashCode;
}

String? _nonEmptyString(Object? value) {
  if (value is! String) return null;
  final normalized = value.trim();
  return normalized.isEmpty ? null : normalized;
}

const _unset = Object();
