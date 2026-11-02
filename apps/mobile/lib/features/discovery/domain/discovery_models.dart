import '../../catalogue/domain/catalogue_models.dart';

class MyListItem {
  const MyListItem({
    required this.id,
    required this.addedAt,
    required this.title,
  });

  factory MyListItem.fromJson(Map<String, dynamic> json) => MyListItem(
    id: json['id'] as String,
    addedAt: DateTime.parse(json['addedAt'] as String),
    title: CatalogueTitle.fromJson(json['title'] as Map<String, dynamic>),
  );

  final String id;
  final DateTime addedAt;
  final CatalogueTitle title;
}

class ContinueWatchingItem {
  const ContinueWatchingItem({
    required this.id,
    required this.title,
    required this.positionSeconds,
    required this.durationSeconds,
    required this.completed,
    required this.lastWatchedAt,
    this.episode,
  });

  factory ContinueWatchingItem.fromJson(Map<String, dynamic> json) =>
      ContinueWatchingItem(
        id: json['id'] as String,
        title: CatalogueTitle.fromJson(json['title'] as Map<String, dynamic>),
        episode: json['episode'] is Map<String, dynamic>
            ? CatalogueEpisode.fromJson(json['episode'] as Map<String, dynamic>)
            : null,
        positionSeconds: json['positionSeconds'] as int,
        durationSeconds: json['durationSeconds'] as int,
        completed: json['completed'] as bool? ?? false,
        lastWatchedAt: DateTime.parse(json['lastWatchedAt'] as String),
      );

  final String id;
  final CatalogueTitle title;
  final CatalogueEpisode? episode;
  final int positionSeconds;
  final int durationSeconds;
  final bool completed;
  final DateTime lastWatchedAt;

  double get fraction => durationSeconds <= 0
      ? 0
      : (positionSeconds / durationSeconds).clamp(0, 1);
  Duration get position => Duration(seconds: positionSeconds);
  Duration get duration => Duration(seconds: durationSeconds);
  int get remainingSeconds =>
      (durationSeconds - positionSeconds).clamp(0, durationSeconds);
}

const continueWatchingMinimumPosition = Duration(seconds: 30);

class DiscoveryRail {
  const DiscoveryRail({
    required this.key,
    required this.title,
    required this.items,
  });

  factory DiscoveryRail.fromJson(Map<String, dynamic> json) => DiscoveryRail(
    key: json['key'] as String,
    title: json['title'] as String,
    items: (json['items'] as List<dynamic>? ?? const [])
        .map((value) => CatalogueTitle.fromJson(value as Map<String, dynamic>))
        .toList(growable: false),
  );

  final String key;
  final String title;
  final List<CatalogueTitle> items;
}

class HomeDiscovery {
  const HomeDiscovery({
    required this.continueWatching,
    required this.rails,
    this.featured,
  });

  factory HomeDiscovery.fromJson(Map<String, dynamic> json) => HomeDiscovery(
    featured: json['featured'] is Map<String, dynamic>
        ? CatalogueTitle.fromJson(json['featured'] as Map<String, dynamic>)
        : null,
    continueWatching: (json['continueWatching'] as List<dynamic>? ?? const [])
        .map(
          (value) =>
              ContinueWatchingItem.fromJson(value as Map<String, dynamic>),
        )
        .toList(growable: false),
    rails: (json['rails'] as List<dynamic>? ?? const [])
        .map((value) => DiscoveryRail.fromJson(value as Map<String, dynamic>))
        .toList(growable: false),
  );

  final CatalogueTitle? featured;
  final List<ContinueWatchingItem> continueWatching;
  final List<DiscoveryRail> rails;

  bool containsInMyList(String titleId) => rails
      .where((rail) => rail.key == 'my-list')
      .expand((rail) => rail.items)
      .any((title) => title.id == titleId);
}

class DiscoveryPage<T> {
  const DiscoveryPage({required this.items, this.nextCursor});

  final List<T> items;
  final String? nextCursor;
}

typedef PlaybackProgressSave =
    Future<void> Function(Duration position, Duration duration);
