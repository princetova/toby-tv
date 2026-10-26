import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_theme.dart';
import '../../../design_system/components/buttons/toby_primary_button.dart';
import '../../../design_system/tokens/app_spacing.dart';
import '../../discovery/application/discovery_controller.dart';
import '../../discovery/data/discovery_repository.dart';
import '../../discovery/domain/discovery_models.dart';
import '../../discovery/presentation/widgets/my_list_action_button.dart';
import '../application/catalogue_controller.dart';
import '../domain/catalogue_models.dart';
import 'episode_information_screen.dart';
import 'episode_list.dart';
import 'season_selector_sheet.dart';
import 'widgets/catalogue_artwork.dart';
import 'widgets/catalogue_detail_layout.dart';
import 'widgets/catalogue_states.dart';

class SeriesDetailsScreen extends ConsumerStatefulWidget {
  const SeriesDetailsScreen({
    required this.slug,
    this.myListRepository,
    super.key,
  });
  final String slug;
  final DiscoveryRepository? myListRepository;

  @override
  ConsumerState<SeriesDetailsScreen> createState() =>
      _SeriesDetailsScreenState();
}

class _SeriesDetailsScreenState extends ConsumerState<SeriesDetailsScreen> {
  Future<ContinueWatchingItem?>? _progressFuture;
  String? _progressTitleId;
  String? _progressOwnerKey;
  bool _isOpeningEpisode = false;

  @override
  Widget build(BuildContext context) {
    final series = ref.watch(seriesDetailsProvider(widget.slug));
    final progressOwnerKey = ref.watch(homeDiscoveryOwnerProvider);
    final selectedSeasonNumber = ref.watch(
      seriesSelectedSeasonProvider(widget.slug),
    );
    return Scaffold(
      backgroundColor: context.tobyColors.pageBackground,
      body: series.when(
        skipError: true,
        loading: () => const CatalogueLoadingState(detail: true),
        error: (_, _) => CatalogueErrorState(onRetry: _retryAll),
        data: (title) {
          final seasons = ref.watch(seriesSeasonsProvider(widget.slug));
          return seasons.when(
            skipError: true,
            loading: () => const CatalogueLoadingState(detail: true),
            error: (_, _) => CatalogueErrorState(onRetry: _retryAll),
            data: (items) {
              final progressFuture = _progressFor(
                title.id,
                ownerKey: progressOwnerKey,
              );
              if (items.isEmpty) {
                return CatalogueDetailLayout(
                  title: title,
                  cinematicSeries: true,
                  actionSemanticLabel: 'Series actions',
                  action: _SeriesHeroActions(
                    title: title,
                    episode: null,
                    progress: null,
                    checkingEpisodes: false,
                    showMyList: widget.myListRepository != null,
                    onOpenEpisode: (episode, {progress}) =>
                        _openEpisode(title, episode, progress: progress),
                  ),
                  children: [
                    const SizedBox(height: AppSpacing.large),
                    Text(
                      'Episodes are not available for this series yet.',
                      style: TextStyle(color: context.tobyColors.secondaryText),
                    ),
                  ],
                );
              }
              final selected = items.firstWhere(
                (season) => season.seasonNumber == selectedSeasonNumber,
                orElse: () => items.first,
              );
              final request = (
                slug: widget.slug,
                seasonNumber: selected.seasonNumber,
              );
              final episodes = ref.watch(seasonEpisodesProvider(request));
              return FutureBuilder<ContinueWatchingItem?>(
                future: progressFuture,
                builder: (context, progressSnapshot) => _SeriesContent(
                  title: title,
                  seasons: items,
                  selected: selected,
                  episodes: episodes,
                  progress: progressSnapshot.data,
                  showMyList: widget.myListRepository != null,
                  isRefreshing:
                      series.isRefreshing ||
                      seasons.isRefreshing ||
                      series.hasError ||
                      seasons.hasError,
                  refreshFailed: series.hasError || seasons.hasError,
                  onRetryAll: _retryAll,
                  onSelectSeason: (season) => ref
                      .read(seriesSelectedSeasonProvider(widget.slug).notifier)
                      .select(season.seasonNumber),
                  onOpenEpisode: (episode, {ContinueWatchingItem? progress}) =>
                      _openEpisode(title, episode, progress: progress),
                  onRetryEpisodes: () =>
                      ref.invalidate(seasonEpisodesProvider(request)),
                ),
              );
            },
          );
        },
      ),
    );
  }

  void _retryAll() {
    ref.invalidate(seriesDetailsProvider(widget.slug));
    ref.invalidate(seriesSeasonsProvider(widget.slug));
  }

  Future<ContinueWatchingItem?> _progressFor(
    String titleId, {
    required String? ownerKey,
  }) {
    if (_progressFuture != null &&
        _progressTitleId == titleId &&
        _progressOwnerKey == ownerKey) {
      return _progressFuture!;
    }
    _progressTitleId = titleId;
    _progressOwnerKey = ownerKey;
    return _progressFuture = _loadProgress(titleId);
  }

  Future<ContinueWatchingItem?> _loadProgress(String titleId) async {
    try {
      final progress = await ref
          .read(discoveryRepositoryProvider)
          .progress(titleId);
      if (progress == null ||
          progress.title.id != titleId ||
          progress.episode == null) {
        return null;
      }
      return progress;
    } catch (_) {
      return null;
    }
  }

  Future<void> _openEpisode(
    CatalogueTitle series,
    CatalogueEpisode episode, {
    ContinueWatchingItem? progress,
  }) async {
    if (_isOpeningEpisode) return;
    _isOpeningEpisode = true;
    try {
      await Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder: (_) => EpisodeInformationScreen(
            seriesId: series.id,
            seriesSlug: widget.slug,
            seasonNumber: episode.seasonNumber,
            episodeNumber: episode.episodeNumber,
            initialProgress: progress,
          ),
        ),
      );
    } finally {
      _isOpeningEpisode = false;
    }
  }
}

class _SeriesContent extends StatelessWidget {
  const _SeriesContent({
    required this.title,
    required this.seasons,
    required this.selected,
    required this.episodes,
    required this.progress,
    required this.showMyList,
    required this.isRefreshing,
    required this.refreshFailed,
    required this.onRetryAll,
    required this.onSelectSeason,
    required this.onOpenEpisode,
    required this.onRetryEpisodes,
  });

  final CatalogueTitle title;
  final List<CatalogueSeason> seasons;
  final CatalogueSeason selected;
  final AsyncValue<List<CatalogueEpisode>> episodes;
  final ContinueWatchingItem? progress;
  final bool showMyList;
  final bool isRefreshing;
  final bool refreshFailed;
  final VoidCallback onRetryAll;
  final ValueChanged<CatalogueSeason> onSelectSeason;
  final void Function(
    CatalogueEpisode episode, {
    ContinueWatchingItem? progress,
  })
  onOpenEpisode;
  final VoidCallback onRetryEpisodes;

  @override
  Widget build(BuildContext context) {
    final values = episodes.value ?? const <CatalogueEpisode>[];
    final resumeProgress = progress != null && !progress!.completed
        ? progress
        : null;
    final resumedEpisode = resumeProgress?.episode;
    final playableResumeEpisode =
        resumedEpisode != null &&
            resumedEpisode.isAvailable &&
            resumedEpisode.playbackAvailable
        ? resumedEpisode
        : null;
    final initialEpisode = values
        .where((episode) => episode.isAvailable && episode.playbackAvailable)
        .firstOrNull;
    return CatalogueDetailLayout(
      title: title,
      cinematicSeries: true,
      actionSemanticLabel: 'Series actions',
      action: _SeriesHeroActions(
        title: title,
        episode: playableResumeEpisode ?? initialEpisode,
        progress: playableResumeEpisode == null ? null : resumeProgress,
        checkingEpisodes: episodes.isLoading,
        showMyList: showMyList,
        onOpenEpisode: onOpenEpisode,
      ),
      children: [
        if (isRefreshing)
          _DetailRefreshStatus(failed: refreshFailed, onRetry: onRetryAll),
        const SizedBox(height: AppSpacing.extraLarge),
        _SeasonEpisodeHeader(
          season: selected,
          seasons: seasons,
          onSelect: onSelectSeason,
        ),
        const SizedBox(height: AppSpacing.medium),
        AnimatedSwitcher(
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : const Duration(milliseconds: 180),
          child: KeyedSubtree(
            key: ValueKey('season-${selected.seasonNumber}-episodes'),
            child: episodes.when(
              skipError: true,
              loading: () => const _EpisodeListLoading(),
              error: (_, _) => SizedBox(
                height: 300,
                child: CatalogueErrorState(
                  compact: true,
                  onRetry: onRetryEpisodes,
                ),
              ),
              data: (items) => CatalogueArtworkRefreshScope(
                onRetry: onRetryEpisodes,
                child: EpisodeList(
                  episodes: items,
                  currentProgress: progress,
                  fallbackArtworkRef: title.backdropRef ?? title.posterRef,
                  fallbackArtworkExpiresAt:
                      title.backdropArtworkExpiresAt ??
                      title.posterArtworkExpiresAt,
                  onSelected: (episode) => onOpenEpisode(
                    episode,
                    progress: progress?.episode?.id == episode.id
                        ? progress
                        : null,
                  ),
                ),
              ),
            ),
          ),
        ),
        if (episodes.isRefreshing || episodes.hasError)
          _DetailRefreshStatus(
            failed: episodes.hasError,
            onRetry: onRetryEpisodes,
          ),
      ],
    );
  }
}

class _SeriesHeroActions extends StatelessWidget {
  const _SeriesHeroActions({
    required this.title,
    required this.episode,
    required this.progress,
    required this.checkingEpisodes,
    required this.showMyList,
    required this.onOpenEpisode,
  });

  final CatalogueTitle title;
  final CatalogueEpisode? episode;
  final ContinueWatchingItem? progress;
  final bool checkingEpisodes;
  final bool showMyList;
  final void Function(
    CatalogueEpisode episode, {
    ContinueWatchingItem? progress,
  })
  onOpenEpisode;

  @override
  Widget build(BuildContext context) {
    final resume = progress != null && !progress!.completed;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (resume && episode != null) ...[
          Text(
            'CONTINUE WATCHING',
            key: const ValueKey('series-resume-label'),
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: Theme.of(context).colorScheme.primary,
              fontWeight: FontWeight.w800,
              letterSpacing: 1.1,
            ),
          ),
          const SizedBox(height: AppSpacing.extraSmall),
          Text(
            'S${episode!.seasonNumber} E${episode!.episodeNumber} · ${episode!.title}',
            key: const ValueKey('series-resume-episode'),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: AppSpacing.compact),
        ],
        SizedBox(
          width: 280,
          child: TobyPrimaryButton(
            key: const ValueKey('series-details-play'),
            label: episode == null
                ? checkingEpisodes
                      ? 'Checking episodes…'
                      : 'No playable episodes'
                : resume
                ? 'Resume'
                : 'Play',
            fullWidth: true,
            onPressed: episode == null
                ? null
                : () => onOpenEpisode(
                    episode!,
                    progress: resume ? progress : null,
                  ),
          ),
        ),
        if (showMyList) ...[
          const SizedBox(height: AppSpacing.small),
          SizedBox(width: 190, child: MyListActionButton(title: title)),
        ],
      ],
    );
  }
}

class _SeasonEpisodeHeader extends StatelessWidget {
  const _SeasonEpisodeHeader({
    required this.season,
    required this.seasons,
    required this.onSelect,
  });

  final CatalogueSeason season;
  final List<CatalogueSeason> seasons;
  final ValueChanged<CatalogueSeason> onSelect;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final wide = constraints.maxWidth >= 600;
      final selector = OutlinedButton.icon(
        key: const ValueKey('season-selector'),
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(44, 46),
          alignment: Alignment.centerLeft,
        ),
        onPressed: () async {
          final result = await showSeasonSelector(
            context,
            seasons: seasons,
            selected: season,
          );
          if (result != null) onSelect(result);
        },
        icon: const Icon(Icons.keyboard_arrow_down_rounded),
        label: Text(
          'Season ${season.seasonNumber}',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      );
      final heading = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Episodes',
            style: Theme.of(
              context,
            ).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
          ),
          Text(
            '${season.episodeCount} ${season.episodeCount == 1 ? 'episode' : 'episodes'}',
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: context.tobyColors.secondaryText,
            ),
          ),
        ],
      );
      if (!wide) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            heading,
            const SizedBox(height: AppSpacing.compact),
            selector,
          ],
        );
      }
      return Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(child: heading),
          SizedBox(width: 170, child: selector),
        ],
      );
    },
  );
}

class _EpisodeListLoading extends StatelessWidget {
  const _EpisodeListLoading();

  @override
  Widget build(BuildContext context) => Column(
    children: List.generate(
      3,
      (_) => Padding(
        padding: const EdgeInsets.only(bottom: AppSpacing.small),
        child: Row(
          children: [
            Container(
              width: 140,
              height: 80,
              decoration: BoxDecoration(
                color: context.tobyColors.elevatedSurface,
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            const SizedBox(width: AppSpacing.medium),
            const Expanded(child: LinearProgressIndicator()),
          ],
        ),
      ),
    ),
  );
}

class _DetailRefreshStatus extends StatelessWidget {
  const _DetailRefreshStatus({required this.failed, required this.onRetry});

  final bool failed;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: AppSpacing.small),
    child: Row(
      key: const ValueKey('series-details-refresh-status'),
      children: [
        if (failed)
          const Icon(Icons.cloud_off_rounded, size: 18)
        else
          const SizedBox.square(
            dimension: 16,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        const SizedBox(width: AppSpacing.small),
        Expanded(
          child: Text(
            failed
                ? 'Some current details could not be refreshed.'
                : 'Refreshing details…',
          ),
        ),
        if (failed) TextButton(onPressed: onRetry, child: const Text('Retry')),
      ],
    ),
  );
}
