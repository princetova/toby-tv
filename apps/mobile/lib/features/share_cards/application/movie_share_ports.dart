import 'dart:typed_data';

abstract interface class ShareCardFileStore {
  Future<String> writeTemporaryPng(Uint8List bytes);
}

abstract interface class NativeShareGateway {
  Future<void> shareImage({required String path, required String text});
}
