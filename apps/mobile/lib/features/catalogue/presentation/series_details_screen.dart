import 'package:toby_tv/features/catalogue/presentation/widgets/catalogue_artwork.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_theme.dart';
import '../../../design_system/tokens/app_spacing.dart';
import '../../discovery/data/discovery_repository.dart';
import '../../discovery/presentation/widgets/my_list_action_button.dart';
import '../application/catalogue_controller.dart';
import '../domain/catalogue_models.dart';
import 'episode_information_screen.dart';
import 'episode_list.dart';
import 'season_selector_sheet.dart';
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
  @override
  Widget build(BuildContext context) {
    final series = ref.watch(seriesDetailsProvider(widget.slug));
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
              if (items.isEmpty) {
                return CatalogueDetailLayout(
                  title: title,
                  action: _SeriesActions(
                    title: title,
                    primary: const _NoSeasonAction(),
                    showMyList: widget.myListRepository != null,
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
              return CatalogueDetailLayout(
                title: title,
                action: _SeriesActions(
                  title: title,
                  showMyList: widget.myListRepository != null,
                  primary: OutlinedButton.icon(
                    key: const ValueKey('season-selector'),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(52),
                      foregroundColor: context.tobyColors.primaryText,
                      side: BorderSide(color: context.tobyColors.outline),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    onPressed: () async {
                      final result = await showSeasonSelector(
                        context,
                        seasons: items,
                        selected: selected,
                      );
                      if (result != null && mounted) {
                        ref
                            .read(
                              seriesSelectedSeasonProvider(
                                widget.slug,
                              ).notifier,
                            )
                            .select(result.seasonNumber);
                      }
                    },
                    icon: const Icon(Icons.keyboard_arrow_down_rounded),
                    label: Text(
                      'Season ${selected.seasonNumber}: ${selected.title}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
                children: [
                  if (series.isRefreshing ||
                      seasons.isRefreshing ||
                      series.hasError ||
                      seasons.hasError)
                    _DetailRefreshStatus(
                      failed: series.hasError || seasons.hasError,
                      onRetry: _retryAll,
                    ),
                  const SizedBox(height: AppSpacing.extraLarge),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Episodes',
                          style: Theme.of(context).textTheme.headlineSmall
                              ?.copyWith(fontWeight: FontWeight.w800),
                        ),
                      ),
                      Text(
                        '${selected.episodeCount}',
                        style: TextStyle(
                          color: context.tobyColors.secondaryText,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.small),
                  episodes.when(
                    skipError: true,
                    loading: () => const SizedBox(
                      height: 220,
                      child: CatalogueLoadingState(),
                    ),
                    error: (_, _) => SizedBox(
                      height: 300,
                      child: CatalogueErrorState(
                        compact: true,
                        onRetry: () =>
                            ref.invalidate(seasonEpisodesProvider(request)),
                      ),
                    ),
                    data: (values) => CatalogueArtworkRefreshScope(
                      onRetry: () =>
                          ref.invalidate(seasonEpisodesProvider(request)),
                      child: EpisodeList(
                        episodes: values,
                        onSelected: (episode) =>
                            Navigator.of(context).push<void>(
                              MaterialPageRoute(
                                builder: (_) => EpisodeInformationScreen(
                                  seriesId: title.id,
                                  seriesSlug: widget.slug,
                                  seasonNumber: episode.seasonNumber,
                                  episodeNumber: episode.episodeNumber,
                                ),
                              ),
                            ),
                      ),
                    ),
                  ),
                  if (episodes.isRefreshing || episodes.hasError)
                    _DetailRefreshStatus(
                      failed: episodes.hasError,
                      onRetry: () =>
                          ref.invalidate(seasonEpisodesProvider(request)),
                    ),
                ],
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
}

class _SeriesActions extends StatelessWidget {
  const _SeriesActions({
    required this.title,
    required this.primary,
    required this.showMyList,
  });

  final CatalogueTitle title;
  final Widget primary;
  final bool showMyList;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      primary,
      if (showMyList) ...[
        const SizedBox(height: AppSpacing.small),
        MyListActionButton(title: title),
      ],
    ],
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

class _NoSeasonAction extends StatelessWidget {
  const _NoSeasonAction();

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: context.tobyColors.elevatedSurface,
      borderRadius: const BorderRadius.all(Radius.circular(14)),
    ),
    child: const Padding(
      padding: EdgeInsets.all(AppSpacing.medium),
      child: Text('No seasons available', textAlign: TextAlign.center),
    ),
  );
}
