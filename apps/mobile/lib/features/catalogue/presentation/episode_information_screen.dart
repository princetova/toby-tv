import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_theme.dart';
import '../../../design_system/tokens/app_spacing.dart';
import '../application/catalogue_controller.dart';
import '../domain/catalogue_models.dart';
import 'widgets/catalogue_artwork.dart';
import 'widgets/catalogue_states.dart';

class EpisodeInformationScreen extends ConsumerWidget {
  const EpisodeInformationScreen({
    required this.seriesSlug,
    required this.seasonNumber,
    required this.episodeNumber,
    super.key,
  });

  final String seriesSlug;
  final int seasonNumber;
  final int episodeNumber;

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
                  child: _EpisodeInformationBody(episode: retainedEpisode),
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

class _EpisodeInformationBody extends StatelessWidget {
  const _EpisodeInformationBody({required this.episode});
  final CatalogueEpisode episode;

  @override
  Widget build(BuildContext context) => SafeArea(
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
              Text(
                episode.synopsis,
                style: const TextStyle(fontSize: 16, height: 1.55),
              ),
              const SizedBox(height: AppSpacing.large),
              Text(
                'Playback and downloads are planned for later milestones.',
                style: TextStyle(color: context.tobyColors.secondaryText),
              ),
            ],
          ),
        ),
      ),
    ),
  );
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
