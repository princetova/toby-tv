import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../catalogue/domain/catalogue_models.dart';
import '../../catalogue/presentation/movie_details_screen.dart';
import '../../catalogue/presentation/movie_player_screen.dart';
import '../../catalogue/presentation/episode_information_screen.dart';
import '../../catalogue/presentation/series_details_screen.dart';
import '../../downloads/application/local_download_manager.dart';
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
        : SeriesDetailsScreen(
            slug: title.slug,
            myListRepository: ref.read(discoveryRepositoryProvider),
          ),
  ),
);

Future<void> playDiscoveryTitle(
  BuildContext context,
  WidgetRef ref,
  CatalogueTitle title, {
  ContinueWatchingItem? initialProgress,
}) async {
  final episode = initialProgress?.episode;
  if (title.kind == CatalogueKind.series && episode != null) {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => EpisodeInformationScreen(
          seriesId: title.id,
          seriesSlug: title.slug,
          seasonNumber: episode.seasonNumber,
          episodeNumber: episode.episodeNumber,
          initialProgress: initialProgress,
        ),
      ),
    );
    return;
  }
  if (!title.playbackAvailable) {
    await openDiscoveryTitle(context, ref, title);
    return;
  }
  final repository = ref.read(discoveryRepositoryProvider);
  final playbackRepository = ref.read(playbackSessionRepositoryProvider);
  final progressSession = DiscoveryPlaybackProgressSession(
    initialProgress: initialProgress,
    confirmedSave: (position, duration) => repository.saveProgress(
      title.id,
      position: position,
      duration: duration,
    ),
    mergeConfirmedProgress: (progress) {
      if (progress.completed || progress.fraction >= 0.9) {
        unawaited(
          ref
              .read(localDownloadManagerProvider.notifier)
              .markTitleWatched(title.id, watchedAt: progress.lastWatchedAt),
        );
      }
      if (!context.mounted) return;
      if (ref.exists(homeDiscoveryProvider)) {
        ref
            .read(homeDiscoveryProvider.notifier)
            .applyConfirmedProgress(progress);
      }
      if (ref.exists(continueWatchingControllerProvider)) {
        ref
            .read(continueWatchingControllerProvider.notifier)
            .applyConfirmedProgress(progress);
      }
    },
    backgroundReconcile: () async {
      if (!context.mounted) return;
      final requests = <Future<void>>[];
      if (ref.exists(homeDiscoveryProvider)) {
        requests.add(ref.read(homeDiscoveryProvider.notifier).reconcile());
      }
      if (ref.exists(continueWatchingControllerProvider)) {
        requests.add(
          ref.read(continueWatchingControllerProvider.notifier).reconcile(),
        );
      }
      await Future.wait(requests);
    },
  );
  await Navigator.of(context).push<void>(
    MaterialPageRoute(
      builder: (_) => MoviePlayerScreen(
        title: title.title,
        titleId: title.id,
        loadPlaybackSession: () => playbackRepository.create(titleId: title.id),
        loadPlaybackSessionForQuality: (quality) =>
            playbackRepository.create(titleId: title.id, quality: quality),
        shareTitle: title,
        initialProgress: initialProgress,
        loadProgress: () async {
          final progress = await repository.progress(title.id);
          progressSession.setInitialProgress(progress);
          return progress;
        },
        saveProgress: progressSession.save,
      ),
    ),
  );
  unawaited(progressSession.finish());
}
