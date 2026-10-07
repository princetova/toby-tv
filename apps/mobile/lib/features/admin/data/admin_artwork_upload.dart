import 'dart:async';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:http/http.dart' as http;

import 'admin_artwork_upload_transport.dart';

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
      final bytes = await file.readAsBytes();

      return PickedAdminArtwork(
        name: file.name,
        bytes: bytes,
        mimeType: _mimeType(file.extension),
      );
    } catch (_) {
      throw const AdminArtworkUploadFailure();
    }
  }

  static String _mimeType(String? extension) =>
      switch (extension?.toLowerCase()) {
        'jpg' || 'jpeg' => 'image/jpeg',
        'png' => 'image/png',
        'webp' => 'image/webp',
        _ => 'application/octet-stream',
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
      ).timeout(const Duration(minutes: 2));
      if (statusCode < 200 || statusCode >= 300) {
        throw AdminArtworkUploadFailure.rejected(statusCode);
      }
      onProgress(1);
    } on AdminArtworkUploadFailure {
      rethrow;
    } on TimeoutException {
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

class AdminArtworkUploadFailure implements Exception {
  const AdminArtworkUploadFailure._(this.diagnosticCode, {this.statusCode});

  const AdminArtworkUploadFailure() : this._('unexpected');

  const AdminArtworkUploadFailure.networkOrCors() : this._('network-or-cors');

  const AdminArtworkUploadFailure.timedOut() : this._('timed-out');

  const AdminArtworkUploadFailure.unexpected() : this._('unexpected');

  const AdminArtworkUploadFailure.rejected(int statusCode)
    : this._('storage-http-$statusCode', statusCode: statusCode);

  /// Stable, non-secret classification for debug logs and tests. It never
  /// includes a signed URL, storage key, provider response body, or headers.
  final String diagnosticCode;
  final int? statusCode;
}
