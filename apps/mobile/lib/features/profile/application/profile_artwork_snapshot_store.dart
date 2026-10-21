import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../catalogue/domain/catalogue_models.dart';
import '../../catalogue/presentation/widgets/catalogue_artwork.dart';
import '../../product/application/local_preferences.dart';
import 'profile_artwork_file_store.dart';

/// Durable metadata for the small Profile Entry artwork carousel.
///
/// The durable identity never contains a signed URL. The locally cached image
/// is what makes a returning launch independent from an artwork request.
class ProfileArtworkSnapshot {
  const ProfileArtworkSnapshot({
    required this.titleId,
    required this.title,
    required this.isPortrait,
    required this.artworkIdentity,
    this.localPath,
    this.ambientColor,
    this.panelColor,
  });

  factory ProfileArtworkSnapshot.fromJson(Map<String, dynamic> json) {
    Color? color(String key) {
      final value = json[key];
      return value is int ? Color(value) : null;
    }

    return ProfileArtworkSnapshot(
      titleId: json['titleId'] as String,
      title: json['title'] as String,
      isPortrait: json['isPortrait'] as bool? ?? false,
      artworkIdentity: json['artworkIdentity'] as String,
      localPath: json['localPath'] as String?,
      ambientColor: color('ambientColor'),
      panelColor: color('panelColor'),
    );
  }

  final String titleId;
  final String title;
  final bool isPortrait;
  final String artworkIdentity;
  final String? localPath;
  final Color? ambientColor;
  final Color? panelColor;

  ProfileArtworkSnapshot copyWith({
    String? localPath,
    Color? ambientColor,
    Color? panelColor,
  }) => ProfileArtworkSnapshot(
    titleId: titleId,
    title: title,
    isPortrait: isPortrait,
    artworkIdentity: artworkIdentity,
    localPath: localPath ?? this.localPath,
    ambientColor: ambientColor ?? this.ambientColor,
    panelColor: panelColor ?? this.panelColor,
  );

  Map<String, dynamic> toJson() => {
    'titleId': titleId,
    'title': title,
    'isPortrait': isPortrait,
    'artworkIdentity': artworkIdentity,
    if (localPath != null) 'localPath': localPath,
    if (ambientColor != null) 'ambientColor': ambientColor!.toARGB32(),
    if (panelColor != null) 'panelColor': panelColor!.toARGB32(),
  };
}

class ProfileArtworkSnapshotStore {
  ProfileArtworkSnapshotStore(this._preferences, this._files);

  // v2 excludes historical mixed Home-rail snapshots, which could contain a
  // Series or a backdrop. Profile Entry now accepts only canonical movies
  // with posters from its dedicated server endpoint.
  static const _key = 'profile_artwork_snapshot.v2';

  final LocalPreferenceStore _preferences;
  final ProfileArtworkFileStore _files;

  Future<List<ProfileArtworkSnapshot>> read() async {
    try {
      final raw = await _preferences.getString(_key);
      if (raw == null || raw.isEmpty) return const [];
      final values = jsonDecode(raw) as List<dynamic>;
      final snapshots = values
          .whereType<Map<String, dynamic>>()
          .map(ProfileArtworkSnapshot.fromJson)
          .take(3);
      final usable = <ProfileArtworkSnapshot>[];
      for (final snapshot in snapshots) {
        final path = snapshot.localPath;
        if (path != null && await _files.exists(path)) usable.add(snapshot);
      }
      return List.unmodifiable(usable);
    } on Object {
      return const [];
    }
  }

  /// Caches the current newest three without storing their signed source URLs.
  /// [onSnapshotUpdated] runs only after the full ordered replacement is safe
  /// to render, so Profile Entry never adopts a partial new carousel.
  Future<void> cacheTitles(
    Iterable<CatalogueTitle> titles, {
    VoidCallback? onSnapshotUpdated,
  }) async {
    final candidates = _candidates(titles);
    // An empty dedicated response is authoritative (for example every
    // eligible movie was unpublished), so stale snapshots must not linger.
    if (candidates.isEmpty) {
      await _write(const []);
      onSnapshotUpdated?.call();
      return;
    }

    final existing = await read();
    final byIdentity = {
      for (final snapshot in existing) snapshot.artworkIdentity: snapshot,
    };
    final byTitle = {
      for (final snapshot in existing) snapshot.titleId: snapshot,
    };
    final next = <ProfileArtworkSnapshot>[];

    for (final candidate in candidates) {
      final cached = byIdentity[candidate.artworkIdentity];
      if (cached != null) {
        next.add(cached);
        continue;
      }

      final localPath = await _files.cache(
        candidate.networkUri.toString(),
        _cacheKey(candidate),
      );
      if (localPath == null) {
        // A changed poster may be temporarily unreachable. Keep its last
        // verified file in the same slot rather than replacing the working
        // carousel with a partial/black result. If this is a wholly new first
        // movie, defer the entire replacement until a later refresh.
        final stale = byTitle[candidate.snapshot.titleId];
        if (stale != null) {
          next.add(stale);
          continue;
        }
        return;
      }
      next.add(candidate.snapshot.copyWith(localPath: localPath));
    }

    if (next.isEmpty) return;
    await _write(next);
    onSnapshotUpdated?.call();
  }

  Future<void> savePalette(
    String titleId, {
    required Color ambientColor,
    required Color panelColor,
  }) async {
    final snapshots = await read();
    final updated = snapshots
        .map(
          (snapshot) => snapshot.titleId == titleId
              ? snapshot.copyWith(
                  ambientColor: ambientColor,
                  panelColor: panelColor,
                )
              : snapshot,
        )
        .toList(growable: false);
    if (updated.isNotEmpty) await _write(updated);
  }

  Future<void> _write(List<ProfileArtworkSnapshot> items) =>
      _preferences.setString(
        _key,
        jsonEncode(items.take(3).map((item) => item.toJson()).toList()),
      );

  List<_SnapshotCandidate> _candidates(Iterable<CatalogueTitle> titles) {
    final result = <_SnapshotCandidate>[];
    final seen = <String>{};
    for (final title in titles) {
      if (title.kind != CatalogueKind.movie) continue;
      if (!seen.add(title.id)) continue;
      final poster = _usableUri(
        title.posterRef,
        expiresAt: title.posterArtworkExpiresAt,
      );
      if (poster == null) continue;
      final uri = poster;
      final identity = '${uri.scheme}://${uri.authority}${uri.path}';
      result.add(
        _SnapshotCandidate(
          networkUri: uri,
          artworkIdentity: identity,
          snapshot: ProfileArtworkSnapshot(
            titleId: title.id,
            title: title.title,
            isPortrait: true,
            artworkIdentity: identity,
          ),
        ),
      );
      if (result.length == 3) break;
    }
    return result;
  }

  Uri? _usableUri(String? reference, {DateTime? expiresAt}) =>
      expiresAt?.isBefore(DateTime.now()) ?? false
      ? null
      : resolvedHttpsArtworkUri(reference);

  String _cacheKey(_SnapshotCandidate candidate) =>
      '${candidate.snapshot.titleId}_${candidate.artworkIdentity.hashCode.abs()}';
}

class _SnapshotCandidate {
  const _SnapshotCandidate({
    required this.networkUri,
    required this.artworkIdentity,
    required this.snapshot,
  });

  final Uri networkUri;
  final String artworkIdentity;
  final ProfileArtworkSnapshot snapshot;
}

final profileArtworkFileStoreProvider = Provider<ProfileArtworkFileStore>(
  (_) => createProfileArtworkFileStore(),
);

final profileArtworkSnapshotStoreProvider =
    Provider<ProfileArtworkSnapshotStore>(
      (ref) => ProfileArtworkSnapshotStore(
        ref.watch(localPreferenceStoreProvider),
        ref.watch(profileArtworkFileStoreProvider),
      ),
    );

final profileArtworkSnapshotProvider =
    FutureProvider<List<ProfileArtworkSnapshot>>(
      (ref) => ref.watch(profileArtworkSnapshotStoreProvider).read(),
    );
