abstract interface class ProfileArtworkFileStore {
  /// Downloads [source] into app-owned persistent storage and returns its
  /// local path. A failed download is deliberately non-fatal to discovery.
  Future<String?> cache(String source, String cacheKey);

  /// Returns whether a previously cached path is still usable.
  Future<bool> exists(String path);
}
