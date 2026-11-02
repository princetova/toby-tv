import 'dart:async';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:http/http.dart' as http;

import 'admin_artwork_upload_transport.dart';
import '../domain/admin_models.dart';

const artworkUploadTimeout = Duration(minutes: 4);
const artworkUploadSessionRefreshMargin = Duration(seconds: 90);
const artworkUploadMaxAttempts = 3;
const adminArtworkMaxFileSizeBytes = 10 * 1024 * 1024;

class PickedAdminArtwork {
  const PickedAdminArtwork({
    required this.name,
    required this.bytes,
    required this.mimeType,
  });

  final String name;
  final Uint8List bytes;
  final String mimeType;
  int get size => bytes.length;
}

abstract interface class AdminArtworkPicker {
  Future<PickedAdminArtwork?> pickArtwork();
}

class FilePickerAdminArtworkPicker implements AdminArtworkPicker {
  @override
  Future<PickedAdminArtwork?> pickArtwork() async {
    final file = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: const ['jpg', 'jpeg', 'png', 'webp'],
    );

    if (file == null) return null;

    try {
      final mimeType = _mimeType(file.extension);
      if (mimeType == null) {
        throw const AdminArtworkUploadFailure.invalidFile();
      }
      final size = await file.length();
      if (size <= 0) {
        throw const AdminArtworkUploadFailure.invalidFile();
      }
      if (size > adminArtworkMaxFileSizeBytes) {
        throw const AdminArtworkUploadFailure.fileTooLarge();
      }
      final bytes = await file.readAsBytes();
      if (bytes.isEmpty || bytes.length > adminArtworkMaxFileSizeBytes) {
        throw bytes.length > adminArtworkMaxFileSizeBytes
            ? const AdminArtworkUploadFailure.fileTooLarge()
            : const AdminArtworkUploadFailure.invalidFile();
      }

      return PickedAdminArtwork(
        name: file.name,
        bytes: bytes,
        mimeType: mimeType,
      );
    } on AdminArtworkUploadFailure {
      rethrow;
    } catch (_) {
      throw const AdminArtworkUploadFailure();
    }
  }

  static String? _mimeType(String? extension) =>
      switch (extension?.toLowerCase()) {
        'jpg' || 'jpeg' => 'image/jpeg',
        'png' => 'image/png',
        'webp' => 'image/webp',
        _ => null,
      };
}

abstract interface class AdminArtworkUploadClient {
  Future<void> upload({
    required PickedAdminArtwork artwork,
    required Uri uploadUrl,
    required Map<String, String> headers,
    required void Function(double progress) onProgress,
  });
}

class HttpAdminArtworkUploadClient implements AdminArtworkUploadClient {
  HttpAdminArtworkUploadClient({http.Client? client})
    : _client = client ?? http.Client();

  final http.Client _client;

  @override
  Future<void> upload({
    required PickedAdminArtwork artwork,
    required Uri uploadUrl,
    required Map<String, String> headers,
    required void Function(double progress) onProgress,
  }) async {
    try {
      // The Web transport uses native XHR so the browser, rather than Dart,
      // owns the forbidden Content-Length header. The R2 signature requires
      // only the returned Content-Type header.
      onProgress(0.99);
      final statusCode = await putArtworkBytes(
        bytes: artwork.bytes,
        uploadUrl: uploadUrl,
        headers: headers,
        client: _client,
        timeout: artworkUploadTimeout,
        onProgress: onProgress,
      ).timeout(artworkUploadTimeout + const Duration(seconds: 10));
      if (statusCode < 200 || statusCode >= 300) {
        throw AdminArtworkUploadFailure.rejected(statusCode);
      }
      onProgress(1);
    } on AdminArtworkUploadFailure {
      rethrow;
    } on TimeoutException {
      throw const AdminArtworkUploadFailure.timedOut();
    } on ArtworkUploadTransportTimeoutException {
      throw const AdminArtworkUploadFailure.timedOut();
    } on http.ClientException {
      // Browser CORS and offline failures intentionally surface the same way:
      // neither one exposes a trustworthy HTTP response to Flutter Web.
      throw const AdminArtworkUploadFailure.networkOrCors();
    } on ArtworkUploadTransportNetworkException {
      throw const AdminArtworkUploadFailure.networkOrCors();
    } catch (_) {
      throw const AdminArtworkUploadFailure.unexpected();
    }
  }
}

/// Retries only interruptions where R2 never returned an HTTP response. The
/// selected artwork bytes remain in memory; a new session is requested only
/// when the existing presigned URL is too close to expiry to be trustworthy.
Future<AdminArtworkUploadSession> uploadArtworkWithRetry({
  required PickedAdminArtwork artwork,
  required Future<AdminArtworkUploadSession> Function() createSession,
  required AdminArtworkUploadClient uploadClient,
  required void Function(double progress) onProgress,
  void Function(int attempt)? onRetry,
  Future<void> Function(Duration delay)? delay,
  DateTime Function()? now,
}) async {
  final clock = now ?? DateTime.now;
  final wait = delay ?? Future<void>.delayed;
  AdminArtworkUploadSession? session;
  AdminArtworkUploadFailure? lastFailure;

  for (var attempt = 1; attempt <= artworkUploadMaxAttempts; attempt++) {
    if (session == null ||
        !session.expiresAt.isAfter(
          clock().add(artworkUploadSessionRefreshMargin),
        )) {
      session = await createSession();
    }

    try {
      await uploadClient.upload(
        artwork: artwork,
        uploadUrl: session.uploadUrl,
        headers: session.requiredHeaders,
        onProgress: onProgress,
      );
      return session;
    } on AdminArtworkUploadFailure catch (error) {
      lastFailure = error;
      if (!error.isTransient || attempt == artworkUploadMaxAttempts) rethrow;
      onRetry?.call(attempt + 1);
      await wait(Duration(milliseconds: 500 * attempt));
    }
  }

  throw lastFailure ?? const AdminArtworkUploadFailure.unexpected();
}

class AdminArtworkUploadFailure implements Exception {
  const AdminArtworkUploadFailure._(this.diagnosticCode, {this.statusCode});

  const AdminArtworkUploadFailure() : this._('unexpected');

  const AdminArtworkUploadFailure.networkOrCors() : this._('network-or-cors');

  const AdminArtworkUploadFailure.timedOut() : this._('timed-out');

  const AdminArtworkUploadFailure.fileTooLarge() : this._('file-too-large');

  const AdminArtworkUploadFailure.invalidFile() : this._('invalid-file');

  const AdminArtworkUploadFailure.unexpected() : this._('unexpected');

  const AdminArtworkUploadFailure.rejected(int statusCode)
    : this._('storage-http-$statusCode', statusCode: statusCode);

  /// Stable, non-secret classification for debug logs and tests. It never
  /// includes a signed URL, storage key, provider response body, or headers.
  final String diagnosticCode;
  final int? statusCode;

  bool get isTransient =>
      diagnosticCode == 'network-or-cors' || diagnosticCode == 'timed-out';
}
