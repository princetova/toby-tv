import 'profile_artwork_file_store_contract.dart';

ProfileArtworkFileStore createProfileArtworkFileStore() =>
    const _UnsupportedProfileArtworkFileStore();

class _UnsupportedProfileArtworkFileStore implements ProfileArtworkFileStore {
  const _UnsupportedProfileArtworkFileStore();

  @override
  Future<String?> cache(String source, String cacheKey) async => null;

  @override
  Future<bool> exists(String path) async => false;
}
