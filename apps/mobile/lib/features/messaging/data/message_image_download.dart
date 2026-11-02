import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

final messageImageDownloaderProvider = Provider<MessageImageDownloader>(
  (ref) => const PlatformMessageImageDownloader(),
);

abstract interface class MessageImageDownloader {
  Future<void> save(String approvedMediaRef);
}

class PlatformMessageImageDownloader implements MessageImageDownloader {
  const PlatformMessageImageDownloader();

  static const _channel = MethodChannel('toby_tv/message_gallery');
  static const _maximumBytes = 8 * 1024 * 1024;

  @override
  Future<void> save(String approvedMediaRef) async {
    final uri = Uri.tryParse(approvedMediaRef);
    if (uri == null || uri.scheme != 'https') {
      throw const FormatException('Invalid approved photo reference.');
    }
    final client = http.Client();
    try {
      final response = await client.send(http.Request('GET', uri));
      final type = response.headers['content-type']?.split(';').first.trim();
      final declaredLength = response.contentLength;
      if (response.statusCode != 200 ||
          (declaredLength != null && declaredLength > _maximumBytes) ||
          (type != 'image/jpeg' &&
              type != 'image/webp' &&
              type != 'image/png')) {
        throw StateError('The photo could not be downloaded safely.');
      }
      final bytes = BytesBuilder(copy: false);
      await for (final chunk in response.stream) {
        bytes.add(chunk);
        if (bytes.length > _maximumBytes) {
          throw StateError('The photo could not be downloaded safely.');
        }
      }
      final payload = bytes.takeBytes();
      if (payload.isEmpty) {
        throw StateError('The photo could not be downloaded safely.');
      }
      await _channel.invokeMethod<void>('saveImage', {
        'bytes': payload,
        'mimeType': type,
      });
    } finally {
      client.close();
    }
  }
}
