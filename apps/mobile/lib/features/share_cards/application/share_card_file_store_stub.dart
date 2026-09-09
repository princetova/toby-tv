import 'dart:typed_data';

import 'movie_share_ports.dart';

ShareCardFileStore createShareCardFileStore() =>
    const _UnsupportedShareCardFileStore();

class _UnsupportedShareCardFileStore implements ShareCardFileStore {
  const _UnsupportedShareCardFileStore();

  @override
  Future<String> writeTemporaryPng(Uint8List bytes) =>
      Future.error(UnsupportedError('Native sharing is unavailable here.'));
}
