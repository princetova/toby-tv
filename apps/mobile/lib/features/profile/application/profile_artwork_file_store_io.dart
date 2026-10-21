import 'dart:io';

import 'package:path_provider/path_provider.dart';

import 'profile_artwork_file_store_contract.dart';

ProfileArtworkFileStore createProfileArtworkFileStore() =>
    const _IoProfileArtworkFileStore();

class _IoProfileArtworkFileStore implements ProfileArtworkFileStore {
  const _IoProfileArtworkFileStore();

  @override
  Future<String?> cache(String source, String cacheKey) async {
    try {
      final uri = Uri.tryParse(source);
      if (uri == null || uri.scheme != 'https' || !uri.hasAuthority) {
        return null;
      }
      final root = await getApplicationSupportDirectory();
      final directory = Directory(
        '${root.path}${Platform.pathSeparator}profile-artwork',
      );
      await directory.create(recursive: true);
      final destination = File(
        '${directory.path}${Platform.pathSeparator}$cacheKey.img',
      );
      final client = HttpClient();
      try {
        final request = await client.getUrl(uri);
        final response = await request.close();
        if (response.statusCode < 200 || response.statusCode >= 300) {
          return null;
        }
        await response.pipe(destination.openWrite());
        return await destination.exists() ? destination.path : null;
      } finally {
        client.close(force: true);
      }
    } on Object {
      return null;
    }
  }

  @override
  Future<bool> exists(String path) => File(path).exists();
}
