import 'dart:typed_data';

import 'package:http/http.dart' as http;

class ArtworkUploadTransportNetworkException implements Exception {
  const ArtworkUploadTransportNetworkException();
}

Future<int> putArtworkBytes({
  required Uint8List bytes,
  required Uri uploadUrl,
  required Map<String, String> headers,
  required http.Client client,
}) async {
  final request = http.Request('PUT', uploadUrl)
    ..headers.addAll(headers)
    ..bodyBytes = bytes;
  final response = await client.send(request);
  await response.stream.drain<void>();
  return response.statusCode;
}
