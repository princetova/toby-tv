import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../catalogue/domain/catalogue_models.dart';
import '../../catalogue/presentation/movie_details_screen.dart';
import '../../catalogue/presentation/movie_player_screen.dart';
import '../../catalogue/presentation/series_details_screen.dart';
import '../../playback/application/playback_session_controller.dart';
import '../application/discovery_controller.dart';
import '../domain/discovery_models.dart';

Future<void> openDiscoveryTitle(
  BuildContext context,
  WidgetRef ref,
  CatalogueTitle title, {
  bool showInitialMetadata = false,
}) => Navigator.of(context).push<void>(
  MaterialPageRoute(
    builder: (_) => title.kind == CatalogueKind.movie
        ? MovieDetailsScreen(
            slug: title.slug,
            initialTitle: showInitialMetadata ? title : null,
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
  if (!title.playbackAvailable) {
    await openDiscoveryTitle(context, ref, title);
    return;
  }
  final repository = ref.read(discoveryRepositoryProvider);
  final playbackRepository = ref.read(playbackSessionRepositoryProvider);
  await Navigator.of(context).push<void>(
    MaterialPageRoute(
      builder: (_) => MoviePlayerScreen(
        title: title.title,
        titleId: title.id,
        loadPlaybackSession: () => playbackRepository.create(titleId: title.id),
        loadPlaybackSessionForQuality: (quality) =>
            playbackRepository.create(titleId: title.id, quality: quality),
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
