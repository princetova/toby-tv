import 'dart:async';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:web/web.dart';

class ArtworkUploadTransportNetworkException implements Exception {
  const ArtworkUploadTransportNetworkException();
}

/// Sends the browser PUT without attempting to set Content-Length.
///
/// `package:http`'s BrowserClient derives a Content-Length header from its
/// request body. Browsers prohibit scripts from setting that header, which
/// prevents a cross-origin R2 PUT from reaching storage. XHR lets the browser
/// own Content-Length while we send only the headers included in the signature.
Future<int> putArtworkBytes({
  required Uint8List bytes,
  required Uri uploadUrl,
  required Map<String, String> headers,
  required http.Client client,
}) {
  final request = XMLHttpRequest();
  final result = Completer<int>();

  request.onLoad.listen((_) {
    if (result.isCompleted) return;
    final status = request.status;
    if (status == 0) {
      result.completeError(const ArtworkUploadTransportNetworkException());
    } else {
      result.complete(status);
    }
  });
  request.onError.listen((_) {
    if (!result.isCompleted) {
      result.completeError(const ArtworkUploadTransportNetworkException());
    }
  });

  try {
    request.open('PUT', uploadUrl.toString());
    headers.forEach((name, value) {
      request.setRequestHeader(name, value);
    });
    request.send(bytes.toJS);
  } catch (_) {
    if (!result.isCompleted) {
      result.completeError(const ArtworkUploadTransportNetworkException());
    }
  }

  return result.future;
}

