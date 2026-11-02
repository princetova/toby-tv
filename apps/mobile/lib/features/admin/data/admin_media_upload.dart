import 'dart:async';
import 'dart:typed_data';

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
    final file = await FilePicker.pickFile(type: FileType.video);

    if (file == null) return null;

    final size = await file.length();

    return PickedAdminVideo(
      name: file.name,
      size: size,
      openRead: () => file.readAsByteStream(),
    );
  }
}

class AdminUploadCancellation {
  bool _cancelled = false;
  void Function()? _onCancel;
  final Completer<void> _cancelledSignal = Completer<void>();

  bool get isCancelled => _cancelled;

  void attach(void Function() callback) {
    _onCancel = callback;
    if (_cancelled) callback();
  }

  void cancel() {
    if (_cancelled) return;
    _cancelled = true;
    _cancelledSignal.complete();
    _onCancel?.call();
  }

  Future<void> waitOrCancel(Duration delay) async {
    if (_cancelled) throw const AdminUploadCancelled();
    await Future.any<void>([
      Future<void>.delayed(delay),
      _cancelledSignal.future,
    ]);
    if (_cancelled) throw const AdminUploadCancelled();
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

/// Uploads Direct Upload files as sequential resumable chunks.
///
/// Mux Direct Upload URLs support resumable PUT requests. Keeping each request
/// bounded avoids buffering an entire multi-gigabyte movie in Flutter Web and
/// allows a failed chunk to be retried without restarting the whole file.
class HttpAdminDirectUploadClient implements AdminDirectUploadClient {
  HttpAdminDirectUploadClient({
    http.Client Function()? clientFactory,
    int chunkSizeBytes = 8 * 1024 * 1024,
    int maxAttemptsPerChunk = 5,
    this._retryBaseDelay = const Duration(milliseconds: 750),
  }) : _clientFactory = clientFactory ?? (() => http.Client()),
       _chunkSizeBytes = chunkSizeBytes,
       _maxAttemptsPerChunk = maxAttemptsPerChunk {
    if (chunkSizeBytes <= 0 || chunkSizeBytes % (256 * 1024) != 0) {
      throw ArgumentError.value(
        chunkSizeBytes,
        'chunkSizeBytes',
        'Mux chunks must be a positive multiple of 256 KiB.',
      );
    }
    if (maxAttemptsPerChunk <= 0) {
      throw ArgumentError.value(
        maxAttemptsPerChunk,
        'maxAttemptsPerChunk',
        'Must be greater than zero.',
      );
    }
  }

  final http.Client Function() _clientFactory;
  final int _chunkSizeBytes;
  final int _maxAttemptsPerChunk;
  final Duration _retryBaseDelay;

  @override
  Future<void> upload({
    required PickedAdminVideo video,
    required Uri uploadUrl,
    required AdminUploadCancellation cancellation,
    required void Function(double progress) onProgress,
  }) async {
    if (cancellation.isCancelled) throw const AdminUploadCancelled();
    if (video.size <= 0) throw const HttpExceptionForAdminUpload();

    final client = _clientFactory();
    cancellation.attach(client.close);
    var uploaded = 0;
    onProgress(0);

    try {
      await for (final chunk in _fixedSizeChunks(
        video.openRead(),
        _chunkSizeBytes,
      )) {
        if (cancellation.isCancelled) throw const AdminUploadCancelled();
        if (chunk.isEmpty || uploaded + chunk.length > video.size) {
          throw const HttpExceptionForAdminUpload();
        }

        final byteStart = uploaded;
        final byteEnd = byteStart + chunk.length - 1;
        await _uploadChunk(
          client: client,
          uploadUrl: uploadUrl,
          bytes: chunk,
          byteStart: byteStart,
          byteEnd: byteEnd,
          totalSize: video.size,
          cancellation: cancellation,
        );

        uploaded += chunk.length;
        onProgress((uploaded / video.size).clamp(0, 1));
      }

      if (uploaded != video.size) {
        throw const HttpExceptionForAdminUpload();
      }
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

  Future<void> _uploadChunk({
    required http.Client client,
    required Uri uploadUrl,
    required Uint8List bytes,
    required int byteStart,
    required int byteEnd,
    required int totalSize,
    required AdminUploadCancellation cancellation,
  }) async {
    for (var attempt = 1; attempt <= _maxAttemptsPerChunk; attempt++) {
      if (cancellation.isCancelled) throw const AdminUploadCancelled();
      try {
        final request = http.Request('PUT', uploadUrl)
          ..headers['content-type'] = 'application/octet-stream'
          ..headers['content-range'] = 'bytes $byteStart-$byteEnd/$totalSize'
          ..bodyBytes = bytes;
        final response = await client.send(request);
        final successful =
            response.statusCode == 308 ||
            (response.statusCode >= 200 && response.statusCode < 300);
        await response.stream.drain<void>();
        if (successful) return;
        if (!_retryableStatus(response.statusCode)) {
          throw AdminUploadHttpFailure(response.statusCode);
        }
      } catch (error) {
        if (cancellation.isCancelled) throw const AdminUploadCancelled();
        if (error is AdminUploadHttpFailure) rethrow;
      }

      if (attempt < _maxAttemptsPerChunk) {
        final multiplier = 1 << (attempt - 1);
        final delay = Duration(
          milliseconds: _retryBaseDelay.inMilliseconds * multiplier,
        );
        if (delay > Duration.zero) {
          await cancellation.waitOrCancel(delay);
        }
      }
    }
    throw const HttpExceptionForAdminUpload();
  }

  bool _retryableStatus(int status) =>
      status == 408 || status == 425 || status == 429 || status >= 500;
}

class HttpExceptionForAdminUpload implements Exception {
  const HttpExceptionForAdminUpload();
}

class AdminUploadHttpFailure implements Exception {
  const AdminUploadHttpFailure(this.statusCode);

  final int statusCode;
}

Stream<Uint8List> _fixedSizeChunks(
  Stream<List<int>> source,
  int chunkSizeBytes,
) async* {
  var buffer = BytesBuilder(copy: false);

  await for (final incoming in source) {
    var offset = 0;
    while (offset < incoming.length) {
      final remaining = chunkSizeBytes - buffer.length;
      final available = incoming.length - offset;
      final take = available < remaining ? available : remaining;
      buffer.add(incoming.sublist(offset, offset + take));
      offset += take;

      if (buffer.length == chunkSizeBytes) {
        yield buffer.takeBytes();
        buffer = BytesBuilder(copy: false);
      }
    }
  }

  if (buffer.length > 0) yield buffer.takeBytes();
}
