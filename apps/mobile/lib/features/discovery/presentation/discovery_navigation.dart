import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../catalogue/domain/catalogue_models.dart';
import '../../catalogue/presentation/movie_details_screen.dart';
import '../../catalogue/presentation/movie_player_screen.dart';
import '../../catalogue/presentation/series_details_screen.dart';
import '../application/discovery_controller.dart';
import '../domain/discovery_models.dart';

Future<void> openDiscoveryTitle(
  BuildContext context,
  WidgetRef ref,
  CatalogueTitle title,
) => Navigator.of(context).push<void>(
  MaterialPageRoute(
    builder: (_) => title.kind == CatalogueKind.movie
        ? MovieDetailsScreen(
            slug: title.slug,
            discoveryRepository: ref.read(discoveryRepositoryProvider),
          )
        : SeriesDetailsScreen(slug: title.slug),
  ),
);

Future<void> playDiscoveryTitle(
  BuildContext context,
  WidgetRef ref,
  CatalogueTitle title, {
  ContinueWatchingItem? initialProgress,
}) async {
  final streamUri = title.playback?.secureStreamUri;
  if (streamUri == null) {
    await openDiscoveryTitle(context, ref, title);
    return;
  }
  final repository = ref.read(discoveryRepositoryProvider);
  await Navigator.of(context).push<void>(
    MaterialPageRoute(
      builder: (_) => MoviePlayerScreen(
        title: title.title,
        titleId: title.id,
        streamUri: streamUri,
        initialProgress: initialProgress,
        loadProgress: () => repository.progress(title.id),
        saveProgress: (position, duration) => repository.saveProgress(
          title.id,
          position: position,
          duration: duration,
        ),
      ),
    ),
  );
  ref.invalidate(homeDiscoveryProvider);
  ref.invalidate(continueWatchingControllerProvider);
}
