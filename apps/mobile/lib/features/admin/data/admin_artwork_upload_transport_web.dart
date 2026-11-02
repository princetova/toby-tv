import 'dart:async';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:web/web.dart';

class ArtworkUploadTransportNetworkException implements Exception {
  const ArtworkUploadTransportNetworkException();
}

class ArtworkUploadTransportTimeoutException implements Exception {
  const ArtworkUploadTransportTimeoutException();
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
  required Duration timeout,
  required void Function(double progress) onProgress,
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
  request.addEventListener(
    'abort',
    ((Event _) {
      if (!result.isCompleted) {
        result.completeError(const ArtworkUploadTransportNetworkException());
      }
    }).toJS,
  );
  request.upload.addEventListener(
    'progress',
    ((ProgressEvent event) {
      if (event.lengthComputable && event.total > 0) {
        onProgress((event.loaded / event.total).clamp(0, 0.99).toDouble());
      }
    }).toJS,
  );
  request.ontimeout = ((Event _) {
    if (!result.isCompleted) {
      request.abort();
      result.completeError(const ArtworkUploadTransportTimeoutException());
    }
  }).toJS;

  try {
    request.open('PUT', uploadUrl.toString());
    request.timeout = timeout.inMilliseconds;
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
