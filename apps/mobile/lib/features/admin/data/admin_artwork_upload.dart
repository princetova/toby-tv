import 'dart:async';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:http/http.dart' as http;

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
      final request = http.StreamedRequest('PUT', uploadUrl)
        ..headers.addAll(headers)
        ..contentLength = artwork.size;
      const chunkSize = 64 * 1024;
      var sent = 0;
      unawaited(() async {
        for (var offset = 0; offset < artwork.size; offset += chunkSize) {
          final end = (offset + chunkSize).clamp(0, artwork.size);
          request.sink.add(artwork.bytes.sublist(offset, end));
          sent = end;
          // Bytes queued by the browser are not yet acknowledged by remote
          // storage. Reserve 100% for a successful HTTP response.
          onProgress(sent >= artwork.size ? 0.99 : sent / artwork.size);
          await Future<void>.delayed(Duration.zero);
        }
        await request.sink.close();
      }());
      final response = await _client
          .send(request)
          .timeout(const Duration(minutes: 2));
      await response.stream.drain<void>();
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw const AdminArtworkUploadFailure();
      }
      onProgress(1);
    } catch (_) {
      throw const AdminArtworkUploadFailure();
    }
  }
}

class AdminArtworkUploadFailure implements Exception {
  const AdminArtworkUploadFailure();
}
