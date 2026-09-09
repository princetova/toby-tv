import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';

import 'movie_share_ports.dart';

ShareCardFileStore createShareCardFileStore() => const IoShareCardFileStore();

class IoShareCardFileStore implements ShareCardFileStore {
  const IoShareCardFileStore();

  @override
  Future<String> writeTemporaryPng(Uint8List bytes) async {
    final directory = await getTemporaryDirectory();
    await _removeOldCards(directory);
    final file = File(
      '${directory.path}${Platform.pathSeparator}'
      'toby-tv-share-${DateTime.now().microsecondsSinceEpoch}.png',
    );
    await file.writeAsBytes(bytes, flush: true);
    return file.path;
  }

  Future<void> _removeOldCards(Directory directory) async {
    try {
      await for (final entity in directory.list()) {
        if (entity is File &&
            entity.uri.pathSegments.last.startsWith('toby-tv-share-') &&
            entity.path.toLowerCase().endsWith('.png')) {
          await entity.delete();
        }
      }
    } catch (_) {
      // Cache cleanup is best-effort and must not prevent sharing.
    }
  }
}
