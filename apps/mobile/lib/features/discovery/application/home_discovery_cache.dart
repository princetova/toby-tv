import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../catalogue/domain/catalogue_models.dart';
import '../../product/application/local_preferences.dart';
import '../domain/discovery_models.dart';

/// A compact persisted Home snapshot used for stale-while-revalidate startup.
/// It contains only viewer catalogue data and no authentication material.
class HomeDiscoveryCache {
  HomeDiscoveryCache(this._preferences);

  static const _legacyKey = 'home_discovery_snapshot.v1';
  static const _ownerKeyPrefix = 'home_discovery_snapshot.v2';

  final LocalPreferenceStore _preferences;

  Future<HomeDiscovery?> read({String? ownerKey}) async {
    try {
      final raw = await _preferences.getString(_keyFor(ownerKey));
      if (raw == null || raw.isEmpty) return null;
      final json = jsonDecode(raw);
      return json is Map<String, dynamic> ? HomeDiscovery.fromJson(json) : null;
    } on Object {
      return null;
    }
  }

  Future<void> write(HomeDiscovery home, {String? ownerKey}) =>
      _preferences.setString(_keyFor(ownerKey), jsonEncode(_homeJson(home)));

  String _keyFor(String? ownerKey) {
    final normalized = ownerKey?.trim();
    if (normalized == null || normalized.isEmpty) return _legacyKey;
    final encoded = base64UrlEncode(
      utf8.encode(normalized),
    ).replaceAll('=', '');
    return '$_ownerKeyPrefix.$encoded';
  }

  Map<String, dynamic> _homeJson(HomeDiscovery home) => {
    if (home.featured != null) 'featured': _titleJson(home.featured!),
    'continueWatching': home.continueWatching
        .map(
          (item) => {
            'id': item.id,
            'title': _titleJson(item.title),
            if (item.episode != null) 'episode': _episodeJson(item.episode!),
            'positionSeconds': item.positionSeconds,
            'durationSeconds': item.durationSeconds,
            'completed': item.completed,
            'lastWatchedAt': item.lastWatchedAt.toIso8601String(),
          },
        )
        .toList(growable: false),
    'rails': home.rails
        .map(
          (rail) => {
            'key': rail.key,
            'title': rail.title,
            'items': rail.items.map(_titleJson).toList(growable: false),
          },
        )
        .toList(growable: false),
  };

  Map<String, dynamic> _titleJson(CatalogueTitle title) => {
    'id': title.id,
    'kind': title.kind.apiValue,
    'title': title.title,
    'slug': title.slug,
    'synopsis': title.synopsis,
    'releaseYear': title.releaseYear,
    'maturityRating': title.maturityRating,
    if (title.runtimeMinutes != null) 'runtimeMinutes': title.runtimeMinutes,
    // A signed R2/Mux artwork URL is transient transport data, not durable
    // cache identity. Persist public artwork only; the Profile snapshot keeps
    // the actual cached file for signed artwork across process restarts.
    if (title.posterRef != null && title.posterArtworkExpiresAt == null)
      'posterRef': title.posterRef,
    if (title.backdropRef != null && title.backdropArtworkExpiresAt == null)
      'backdropRef': title.backdropRef,
    'playbackAvailable': title.playbackAvailable,
    if (title.licenceName != null) 'licenceName': title.licenceName,
    if (title.attributionText != null) 'attributionText': title.attributionText,
    if (title.rightsSourceUrl != null) 'rightsSourceUrl': title.rightsSourceUrl,
    if (title.availableFrom != null)
      'availableFrom': title.availableFrom!.toIso8601String(),
    if (title.availableUntil != null)
      'availableUntil': title.availableUntil!.toIso8601String(),
    'genres': title.genres
        .map((genre) => {'name': genre.name, 'slug': genre.slug})
        .toList(growable: false),
  };

  Map<String, dynamic> _episodeJson(CatalogueEpisode episode) => {
    'id': episode.id,
    'seasonNumber': episode.seasonNumber,
    'episodeNumber': episode.episodeNumber,
    'title': episode.title,
    'synopsis': episode.synopsis,
    'runtimeMinutes': episode.runtimeMinutes,
    'isAvailable': episode.isAvailable,
    'playbackAvailable': episode.playbackAvailable,
    if (episode.artworkRef != null) 'artworkRef': episode.artworkRef,
    if (episode.artworkExpiresAt != null)
      'artworkExpiresAt': episode.artworkExpiresAt!.toIso8601String(),
    if (episode.availableFrom != null)
      'availableFrom': episode.availableFrom!.toIso8601String(),
    if (episode.availableUntil != null)
      'availableUntil': episode.availableUntil!.toIso8601String(),
  };
}

final homeDiscoveryCacheProvider = Provider<HomeDiscoveryCache>(
  (ref) => HomeDiscoveryCache(ref.watch(localPreferenceStoreProvider)),
);
