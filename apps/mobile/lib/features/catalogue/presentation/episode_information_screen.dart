import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_theme.dart';
import '../../../design_system/components/buttons/toby_primary_button.dart';
import '../../../design_system/tokens/app_spacing.dart';
import '../../playback/application/playback_session_controller.dart';
import '../../discovery/application/discovery_controller.dart';
import '../../discovery/domain/discovery_models.dart';
import '../../product/application/app_settings_controller.dart';
import '../../comments/presentation/movie_comments_section.dart';
import '../../micro_reviews/presentation/movie_micro_review_section.dart';
import '../../share_cards/application/movie_share_service.dart';
import '../../share_cards/domain/movie_share_card_models.dart';
import '../../share_cards/presentation/movie_share_button.dart';
import '../application/catalogue_controller.dart';
import '../application/episode_playback_navigation.dart';
import '../domain/catalogue_models.dart';
import 'movie_player_screen.dart';
import 'movie_details_screen.dart' show ContentDownloadAction;
import 'widgets/catalogue_artwork.dart';
import 'widgets/catalogue_states.dart';

class EpisodeInformationScreen extends ConsumerWidget {
  const EpisodeInformationScreen({
    required this.seriesId,
    required this.seriesSlug,
    required this.seasonNumber,
    required this.episodeNumber,
    this.driverFactory = createMoviePlaybackDriver,
    this.shareAction = shareEpisode,
    this.initialProgress,
    super.key,
  });

  final String seriesId;
  final String seriesSlug;
  final int seasonNumber;
  final int episodeNumber;
  final MoviePlaybackDriverFactory driverFactory;
  final EpisodeShareAction shareAction;
  final ContinueWatchingItem? initialProgress;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final request = (
      slug: seriesSlug,
      seasonNumber: seasonNumber,
      episodeNumber: episodeNumber,
    );
    final episode = ref.watch(episodeDetailsProvider(request));
    final retainedEpisode = episode.value;
    return Scaffold(
      backgroundColor: context.tobyColors.pageBackground,
      appBar: AppBar(title: const Text('Episode information')),
      body: retainedEpisode == null
          ? episode.when(
              loading: () => const CatalogueLoadingState(detail: true),
              error: (_, _) => CatalogueErrorState(
                onRetry: () => ref.invalidate(episodeDetailsProvider(request)),
              ),
              data: (_) => const SizedBox.shrink(),
            )
          : Column(
              children: [
                if (episode.isRefreshing) const LinearProgressIndicator(),
                if (episode.hasError)
                  _EpisodeRefreshFailure(
                    onRetry: () =>
                        ref.invalidate(episodeDetailsProvider(request)),
                  ),
                Expanded(
                  child: _EpisodeInformationBody(
                    episode: retainedEpisode,
                    seriesId: seriesId,
                    seriesSlug: seriesSlug,
                    driverFactory: driverFactory,
                    shareAction: shareAction,
                    initialProgress: initialProgress,
                    onRefreshArtwork: () =>
                        ref.invalidate(episodeDetailsProvider(request)),
                  ),
                ),
              ],
            ),
    );
  }
}

class _EpisodeRefreshFailure extends StatelessWidget {
  const _EpisodeRefreshFailure({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(
      horizontal: AppSpacing.screenHorizontal,
      vertical: AppSpacing.small,
    ),
    child: Row(
      children: [
        const Icon(Icons.cloud_off_rounded, size: 18),
        const SizedBox(width: AppSpacing.small),
        const Expanded(child: Text('Current episode details are unavailable.')),
        TextButton(onPressed: onRetry, child: const Text('Retry')),
      ],
    ),
  );
}

class _EpisodeInformationBody extends ConsumerWidget {
  const _EpisodeInformationBody({
    required this.episode,
    required this.seriesId,
    required this.seriesSlug,
    required this.driverFactory,
    required this.shareAction,
    required this.initialProgress,
    required this.onRefreshArtwork,
  });

  final CatalogueEpisode episode;
  final String seriesId;
  final String seriesSlug;
  final MoviePlaybackDriverFactory driverFactory;
  final EpisodeShareAction shareAction;
  final ContinueWatchingItem? initialProgress;
  final VoidCallback onRefreshArtwork;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final series = ref.watch(seriesDetailsProvider(seriesSlug)).value;
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.screenHorizontal,
          AppSpacing.small,
          AppSpacing.screenHorizontal,
          48,
        ),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AspectRatio(
                  aspectRatio: 16 / 9,
                  child: CatalogueArtwork(
                    reference: episode.artworkRef,
                    variant: CatalogueArtworkVariant.backdrop,
                    borderRadius: 18,
                    expiresAt: episode.artworkExpiresAt,
                    onRetry: onRefreshArtwork,
                  ),
                ),
                const SizedBox(height: AppSpacing.large),
                Text(
                  episode.title,
                  style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: AppSpacing.small),
                Text(
                  'Season ${episode.seasonNumber}  •  Episode ${episode.episodeNumber}  •  ${episode.runtimeMinutes} min',
                  style: TextStyle(
                    color: context.tobyColors.secondaryText,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: AppSpacing.large),
                _AvailabilityCard(episode: episode),
                const SizedBox(height: AppSpacing.large),
                _EpisodeNavigation(
                  target: EpisodePlaybackTarget(
                    seriesId: seriesId,
                    seriesSlug: seriesSlug,
                    episode: episode,
                  ),
                  navigator: EpisodePlaybackNavigator(
                    ref.read(catalogueRepositoryProvider),
                  ),
                  driverFactory: driverFactory,
                  shareAction: shareAction,
                ),
                const SizedBox(height: AppSpacing.large),
                if (episode.playbackAvailable) ...[
                  TobyPrimaryButton(
                    key: const ValueKey('episode-details-play'),
                    label: 'Play',
                    fullWidth: true,
                    onPressed: () => _playEpisode(context, ref),
                  ),
                  const SizedBox(height: AppSpacing.large),
                ] else if (episode.isAvailable) ...[
                  Text(
                    'This episode is still processing.',
                    style: TextStyle(color: context.tobyColors.secondaryText),
                  ),
                  const SizedBox(height: AppSpacing.large),
                ],
                ContentDownloadAction(
                  titleId: seriesId,
                  title: episode.title,
                  enabled: episode.playbackAvailable,
                  episodeId: episode.id,
                  seriesTitle: series?.title,
                  seasonNumber: episode.seasonNumber,
                  episodeNumber: episode.episodeNumber,
                  runtimeMinutes: episode.runtimeMinutes,
                  artworkRef: episode.artworkRef,
                  keyPrefix: 'episode',
                ),
                const SizedBox(height: AppSpacing.large),
                if (series != null) ...[
                  EpisodeShareButton(
                    target: EpisodeShareTarget(
                      series: series,
                      episode: episode,
                    ),
                    shareAction: shareAction,
                  ),
                  const SizedBox(height: AppSpacing.large),
                ],
                Text(
                  episode.synopsis,
                  style: const TextStyle(fontSize: 16, height: 1.55),
                ),
                EpisodeCommentsSection(episodeId: episode.id),
                EpisodeMicroReviewSection(episodeId: episode.id),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _playEpisode(BuildContext context, WidgetRef ref) async {
    final playbackRepository = ref.read(playbackSessionRepositoryProvider);
    final discoveryRepository = ref.read(discoveryRepositoryProvider);
    final episodeNavigator = EpisodePlaybackNavigator(
      ref.read(catalogueRepositoryProvider),
    );
    final autoplay =
        ref.read(appSettingsProvider).asData?.value.autoplay ?? true;

    Future<void> saveProgress(
      EpisodePlaybackTarget target,
      Duration position,
      Duration duration,
    ) async {
      final progress = await discoveryRepository.saveProgress(
        target.seriesId,
        episodeId: target.episode.id,
        position: position,
        duration: duration,
      );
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
    }

    final target = EpisodePlaybackTarget(
      seriesId: seriesId,
      seriesSlug: seriesSlug,
      episode: episode,
    );
    if (!context.mounted) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => MoviePlayerScreen(
          title: episode.title,
          titleId: seriesId,
          loadPlaybackSession: () => playbackRepository.create(
            titleId: seriesId,
            episodeId: episode.id,
          ),
          episodePlayback: EpisodePlaybackContext(
            target: target,
            initialProgress: initialProgress?.episode?.id == episode.id
                ? initialProgress
                : null,
            loadSession: (episodeTarget, quality, subtitleTrackId) =>
                playbackRepository.create(
                  titleId: episodeTarget.seriesId,
                  episodeId: episodeTarget.episode.id,
                  quality: quality,
                  subtitleTrackId: subtitleTrackId,
                ),
            loadProgress: (episodeTarget) => discoveryRepository.progress(
              episodeTarget.seriesId,
              episodeId: episodeTarget.episode.id,
            ),
            saveProgress: saveProgress,
            loadNeighbors: episodeNavigator.neighborsFor,
          ),
          autoplayNextEpisodes: autoplay,
          driverFactory: driverFactory,
        ),
      ),
    );
  }
}

class _EpisodeNavigation extends StatelessWidget {
  const _EpisodeNavigation({
    required this.target,
    required this.navigator,
    required this.driverFactory,
    required this.shareAction,
  });

  final EpisodePlaybackTarget target;
  final EpisodePlaybackNavigator navigator;
  final MoviePlaybackDriverFactory driverFactory;
  final EpisodeShareAction shareAction;

  @override
  Widget build(BuildContext context) => FutureBuilder<EpisodePlaybackNeighbors>(
    future: navigator.neighborsFor(target),
    builder: (context, snapshot) {
      final neighbors = snapshot.data;
      if (neighbors == null ||
          (neighbors.previous == null && neighbors.next == null)) {
        return const SizedBox.shrink();
      }
      return Row(
        children: [
          Expanded(
            child: TextButton.icon(
              key: const ValueKey('episode-previous'),
              onPressed: neighbors.previous == null
                  ? null
                  : () => _open(context, neighbors.previous!),
              icon: const Icon(Icons.arrow_back_rounded),
              label: const Text('Previous'),
            ),
          ),
          Expanded(
            child: TextButton.icon(
              key: const ValueKey('episode-next'),
              onPressed: neighbors.next == null
                  ? null
                  : () => _open(context, neighbors.next!),
              icon: const Icon(Icons.arrow_forward_rounded),
              iconAlignment: IconAlignment.end,
              label: const Text('Next'),
            ),
          ),
        ],
      );
    },
  );

  void _open(BuildContext context, EpisodePlaybackTarget next) {
    Navigator.of(context).pushReplacement<void, void>(
      MaterialPageRoute(
        builder: (_) => EpisodeInformationScreen(
          seriesId: next.seriesId,
          seriesSlug: next.seriesSlug,
          seasonNumber: next.episode.seasonNumber,
          episodeNumber: next.episode.episodeNumber,
          driverFactory: driverFactory,
          shareAction: shareAction,
        ),
      ),
    );
  }
}

class _AvailabilityCard extends StatelessWidget {
  const _AvailabilityCard({required this.episode});
  final CatalogueEpisode episode;

  @override
  Widget build(BuildContext context) {
    final end = episode.availableUntil;
    final message = episode.isAvailable
        ? end == null
              ? 'Available to watch'
              : 'Available through ${_dateLabel(end)}'
        : 'This episode is currently unavailable';
    return DecoratedBox(
      decoration: BoxDecoration(
        color: context.tobyColors.layeredSurface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: context.tobyColors.outline),
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.medium),
        child: Row(
          children: [
            Icon(
              episode.isAvailable
                  ? Icons.check_circle_outline_rounded
                  : Icons.schedule_rounded,
              color: episode.isAvailable
                  ? context.tobyColors.success
                  : context.tobyColors.secondaryText,
            ),
            const SizedBox(width: AppSpacing.small),
            Expanded(child: Text(message)),
          ],
        ),
      ),
    );
  }

  String _dateLabel(DateTime value) {
    final month = value.month.toString().padLeft(2, '0');
    final day = value.day.toString().padLeft(2, '0');
    return '${value.year}-$month-$day';
  }
}
