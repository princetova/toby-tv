enum DownloadQuality {
  dataSaver('DATA_SAVER', 'Data Saver'),
  p480('480P', '480p'),
  p720('720P', '720p');

  const DownloadQuality(this.apiValue, this.label);

  final String apiValue;
  final String label;

  static DownloadQuality fromApiValue(String value) => switch (value) {
    'DATA_SAVER' => DownloadQuality.dataSaver,
    '480P' => DownloadQuality.p480,
    '720P' => DownloadQuality.p720,
    _ => throw const FormatException('Invalid download quality'),
  };
}

enum DownloadSessionStatus { preparing, ready, failed, unavailable }

class DownloadSession {
  const DownloadSession({
    required this.status,
    required this.quality,
    required this.message,
    this.retryAfterSeconds,
    this.downloadUri,
    this.expiresAt,
    this.mediaVersion,
  });

  factory DownloadSession.fromJson(Map<String, dynamic> json, {DateTime? now}) {
    final status = switch (json['status']) {
      'PREPARING' => DownloadSessionStatus.preparing,
      'READY' => DownloadSessionStatus.ready,
      'FAILED' => DownloadSessionStatus.failed,
      'UNAVAILABLE' => DownloadSessionStatus.unavailable,
      _ => throw const FormatException('Invalid download status'),
    };
    final quality = DownloadQuality.fromApiValue(
      json['quality'] as String? ?? '',
    );
    final message = json['message'] as String? ?? '';
    final retryAfterSeconds = json['retryAfterSeconds'] as int?;
    if (message.isEmpty ||
        (retryAfterSeconds != null && retryAfterSeconds <= 0)) {
      throw const FormatException('Invalid download session response');
    }

    Uri? downloadUri;
    DateTime? expiresAt;
    if (status == DownloadSessionStatus.ready) {
      downloadUri = Uri.tryParse(json['downloadUrl'] as String? ?? '');
      expiresAt = DateTime.tryParse(json['expiresAt'] as String? ?? '');
      final consumedAt = now ?? DateTime.now();
      if (downloadUri == null ||
          downloadUri.scheme != 'https' ||
          downloadUri.host != 'stream.mux.com' ||
          downloadUri.queryParameters['token']?.isNotEmpty != true ||
          expiresAt == null ||
          !expiresAt.isAfter(consumedAt)) {
        throw const FormatException('Invalid ready download session');
      }
    }

    return DownloadSession(
      status: status,
      quality: quality,
      message: message,
      retryAfterSeconds: retryAfterSeconds,
      downloadUri: downloadUri,
      expiresAt: expiresAt,
      mediaVersion: _nonEmptyString(json['mediaVersion']),
    );
  }

  final DownloadSessionStatus status;
  final DownloadQuality quality;
  final String message;
  final int? retryAfterSeconds;
  final Uri? downloadUri;
  final DateTime? expiresAt;
  final String? mediaVersion;
}

String? _nonEmptyString(Object? value) {
  if (value is! String) return null;
  final normalized = value.trim();
  return normalized.isEmpty ? null : normalized;
}
