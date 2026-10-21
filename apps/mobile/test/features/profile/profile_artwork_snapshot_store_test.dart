import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:toby_tv/features/catalogue/domain/catalogue_models.dart';
import 'package:toby_tv/features/product/application/local_preferences.dart';
import 'package:toby_tv/features/profile/application/profile_artwork_file_store.dart';
import 'package:toby_tv/features/profile/application/profile_artwork_snapshot_store.dart';
import 'package:toby_tv/features/profile/presentation/widgets/profile_cinematic_artwork.dart';

void main() {
  test(
    'persists locally cached newest artwork without a signed source URL',
    () async {
      final preferences = _MemoryPreferences();
      final files = _MemoryArtworkFiles();
      final store = ProfileArtworkSnapshotStore(preferences, files);

      await store.cacheTitles([
        _title(
          'newest',
          poster:
              'https://art.example.test/posters/newest.jpg?signature=secret',
        ),
        _title('second', poster: 'https://art.example.test/posters/second.jpg'),
      ]);

      final snapshots = await store.read();
      expect(snapshots.map((item) => item.titleId), ['newest', 'second']);
      expect(snapshots.first.localPath, isNotNull);
      expect(snapshots.first.artworkIdentity, endsWith('/posters/newest.jpg'));
      expect(
        selectCachedProfileArtwork(snapshots).first.localPath,
        snapshots.first.localPath,
      );
      expect(
        preferences.values.values.join(),
        isNot(contains('signature=secret')),
      );
    },
  );

  test(
    'keeps an existing local image while a later latest-three update caches',
    () async {
      final preferences = _MemoryPreferences();
      final files = _MemoryArtworkFiles();
      final store = ProfileArtworkSnapshotStore(preferences, files);
      await store.cacheTitles([
        _title('old', poster: 'https://art.example.test/old.jpg'),
      ]);

      await store.cacheTitles([
        _title('new', poster: 'https://art.example.test/new.jpg'),
        _title('old', poster: 'https://art.example.test/old.jpg'),
        _title('third', poster: 'https://art.example.test/third.jpg'),
      ]);

      expect((await store.read()).map((item) => item.titleId), [
        'new',
        'old',
        'third',
      ]);
      expect(files.paths, hasLength(3));
    },
  );

  test(
    'keeps the stale poster visible until a new first movie is cached',
    () async {
      final preferences = _MemoryPreferences();
      final files = _GatedArtworkFiles();
      final store = ProfileArtworkSnapshotStore(preferences, files);
      await store.cacheTitles([
        _title('old', poster: 'https://art.example.test/old.jpg'),
      ]);

      final update = store.cacheTitles([
        _title('new', poster: 'https://art.example.test/new.jpg'),
        _title('old', poster: 'https://art.example.test/old.jpg'),
      ]);
      await Future<void>.delayed(Duration.zero);

      expect((await store.read()).map((item) => item.titleId), ['old']);

      files.releaseNewPoster();
      await update;
      expect((await store.read()).map((item) => item.titleId), ['new', 'old']);
    },
  );

  test(
    'removes obsolete snapshots when the authoritative movie result is empty',
    () async {
      final preferences = _MemoryPreferences();
      final files = _MemoryArtworkFiles();
      final store = ProfileArtworkSnapshotStore(preferences, files);
      await store.cacheTitles([
        _title('old', poster: 'https://art.example.test/old.jpg'),
      ]);

      await store.cacheTitles(const []);

      expect(await store.read(), isEmpty);
    },
  );
}

CatalogueTitle _title(String id, {String? poster}) => CatalogueTitle(
  id: id,
  kind: CatalogueKind.movie,
  title: id,
  slug: id,
  synopsis: 'Snapshot fixture.',
  releaseYear: 2026,
  maturityRating: 'PG',
  posterRef: poster,
  genres: const [],
);

class _MemoryArtworkFiles implements ProfileArtworkFileStore {
  final paths = <String>{};

  @override
  Future<String?> cache(String source, String cacheKey) async {
    final path = '/profile/$cacheKey.img';
    paths.add(path);
    return path;
  }

  @override
  Future<bool> exists(String path) async => paths.contains(path);
}

class _GatedArtworkFiles implements ProfileArtworkFileStore {
  final paths = <String>{};
  final _newPoster = Completer<void>();

  @override
  Future<String?> cache(String source, String cacheKey) async {
    if (source.endsWith('/new.jpg')) await _newPoster.future;
    final path = '/profile/$cacheKey.img';
    paths.add(path);
    return path;
  }

  void releaseNewPoster() => _newPoster.complete();

  @override
  Future<bool> exists(String path) async => paths.contains(path);
}

class _MemoryPreferences implements LocalPreferenceStore {
  final values = <String, Object>{};

  @override
  Future<bool?> getBool(String key) async => values[key] as bool?;

  @override
  Future<String?> getString(String key) async => values[key] as String?;

  @override
  Future<Set<String>> getStringSet(String key) async {
    final value = values[key];
    return value is Set<String> ? {...value} : <String>{};
  }

  @override
  Future<void> setBool(String key, bool value) async => values[key] = value;

  @override
  Future<void> setString(String key, String value) async => values[key] = value;

  @override
  Future<void> setStringSet(String key, Set<String> value) async =>
      values[key] = {...value};
}
