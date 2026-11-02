import 'dart:async';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

class ArtworkUploadTransportNetworkException implements Exception {
  const ArtworkUploadTransportNetworkException();
}

class ArtworkUploadTransportTimeoutException implements Exception {
  const ArtworkUploadTransportTimeoutException();
}

Future<int> putArtworkBytes({
  required Uint8List bytes,
  required Uri uploadUrl,
  required Map<String, String> headers,
  required http.Client client,
  required Duration timeout,
  required void Function(double progress) onProgress,
}) async {
  final request = http.StreamedRequest('PUT', uploadUrl)
    ..headers.addAll(headers)
    ..contentLength = bytes.length;
  final responseFuture = client.send(request).timeout(timeout);
  const chunkSize = 64 * 1024;
  for (var offset = 0; offset < bytes.length; offset += chunkSize) {
    final end = offset + chunkSize < bytes.length
        ? offset + chunkSize
        : bytes.length;
    request.sink.add(Uint8List.sublistView(bytes, offset, end));
    onProgress((end / bytes.length).clamp(0, 0.99).toDouble());
    await Future<void>.delayed(Duration.zero);
  }
  await request.sink.close();
  final response = await responseFuture;
  await response.stream.drain<void>().timeout(timeout);
  return response.statusCode;
}
