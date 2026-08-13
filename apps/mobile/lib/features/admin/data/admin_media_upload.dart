import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:http/http.dart' as http;

class PickedAdminVideo {
  const PickedAdminVideo({
    required this.name,
    required this.size,
    required this.openRead,
  });

  final String name;
  final int size;
  final Stream<List<int>> Function() openRead;
}

abstract interface class AdminVideoPicker {
  Future<PickedAdminVideo?> pickVideo();
}

class FilePickerAdminVideoPicker implements AdminVideoPicker {
  @override
  Future<PickedAdminVideo?> pickVideo() async {
    final result = await FilePicker.pickFiles(
      type: FileType.video,
      allowMultiple: false,
    );
    if (result == null || result.files.isEmpty) return null;
    final file = result.files.single;
    final xFile = file.xFile;
    return PickedAdminVideo(
      name: file.name,
      size: file.size,
      openRead: xFile.openRead,
    );
  }
}

class AdminUploadCancellation {
  bool _cancelled = false;
  void Function()? _onCancel;

  bool get isCancelled => _cancelled;

  void attach(void Function() callback) {
    _onCancel = callback;
    if (_cancelled) callback();
  }

  void cancel() {
    if (_cancelled) return;
    _cancelled = true;
    _onCancel?.call();
  }
}

class AdminUploadCancelled implements Exception {
  const AdminUploadCancelled();
}

abstract interface class AdminDirectUploadClient {
  Future<void> upload({
    required PickedAdminVideo video,
    required Uri uploadUrl,
    required AdminUploadCancellation cancellation,
    required void Function(double progress) onProgress,
  });
}

class HttpAdminDirectUploadClient implements AdminDirectUploadClient {
  @override
  Future<void> upload({
    required PickedAdminVideo video,
    required Uri uploadUrl,
    required AdminUploadCancellation cancellation,
    required void Function(double progress) onProgress,
  }) async {
    if (cancellation.isCancelled) throw const AdminUploadCancelled();
    final client = http.Client();
    cancellation.attach(client.close);
    var sent = 0;
    final source = video.openRead().map((chunk) {
      if (cancellation.isCancelled) throw const AdminUploadCancelled();
      sent += chunk.length;
      onProgress(video.size <= 0 ? 0 : (sent / video.size).clamp(0, 1));
      return chunk;
    });
    final request = _DirectUploadRequest(uploadUrl, source, video.size);
    try {
      final response = await client.send(request);
      if (cancellation.isCancelled) throw const AdminUploadCancelled();
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw const HttpExceptionForAdminUpload();
      }
      await response.stream.drain<void>();
      onProgress(1);
    } on AdminUploadCancelled {
      rethrow;
    } catch (_) {
      if (cancellation.isCancelled) throw const AdminUploadCancelled();
      throw const HttpExceptionForAdminUpload();
    } finally {
      client.close();
    }
  }
}

class HttpExceptionForAdminUpload implements Exception {
  const HttpExceptionForAdminUpload();
}

class _DirectUploadRequest extends http.BaseRequest {
  _DirectUploadRequest(Uri url, this._stream, int length) : super('PUT', url) {
    contentLength = length;
    headers['content-type'] = 'application/octet-stream';
  }

  final Stream<List<int>> _stream;

  @override
  http.ByteStream finalize() {
    super.finalize();
    return http.ByteStream(_stream);
  }
}
