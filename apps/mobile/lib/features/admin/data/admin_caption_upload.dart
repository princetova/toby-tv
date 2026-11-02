import 'dart:async';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:http/http.dart' as http;

class PickedAdminCaption {
  const PickedAdminCaption({
    required this.name,
    required this.bytes,
    required this.mimeType,
  });

  final String name;
  final Uint8List bytes;
  final String mimeType;
  int get size => bytes.length;
}

abstract interface class AdminCaptionPicker {
  Future<PickedAdminCaption?> pickCaption();
}

class FilePickerAdminCaptionPicker implements AdminCaptionPicker {
  @override
  Future<PickedAdminCaption?> pickCaption() async {
    final file = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: const ['srt', 'vtt'],
    );
    if (file == null) return null;
    final extension = file.extension?.toLowerCase();
    if (extension != 'srt' && extension != 'vtt') {
      throw const AdminCaptionUploadFailure();
    }
    try {
      return PickedAdminCaption(
        name: file.name,
        bytes: await file.readAsBytes(),
        mimeType: extension == 'vtt' ? 'text/vtt' : 'application/x-subrip',
      );
    } catch (_) {
      throw const AdminCaptionUploadFailure();
    }
  }
}

abstract interface class AdminCaptionUploadClient {
  Future<void> upload({
    required PickedAdminCaption caption,
    required Uri uploadUrl,
    required Map<String, String> headers,
    required void Function(double progress) onProgress,
  });
}

class HttpAdminCaptionUploadClient implements AdminCaptionUploadClient {
  HttpAdminCaptionUploadClient({http.Client? client})
    : _client = client ?? http.Client();

  final http.Client _client;

  @override
  Future<void> upload({
    required PickedAdminCaption caption,
    required Uri uploadUrl,
    required Map<String, String> headers,
    required void Function(double progress) onProgress,
  }) async {
    try {
      final request = http.Request('PUT', uploadUrl)
        ..headers.addAll(headers)
        ..bodyBytes = caption.bytes;
      onProgress(0.1);
      final response = await _client
          .send(request)
          .timeout(const Duration(minutes: 1));
      await response.stream.drain<void>();
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw const AdminCaptionUploadFailure();
      }
      onProgress(1);
    } catch (_) {
      throw const AdminCaptionUploadFailure();
    }
  }
}

class AdminCaptionUploadFailure implements Exception {
  const AdminCaptionUploadFailure();
}
