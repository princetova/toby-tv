import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_theme.dart';
import '../../../design_system/tokens/app_spacing.dart';
import '../application/catalogue_controller.dart';
import 'episode_information_screen.dart';
import 'episode_list.dart';
import 'season_selector_sheet.dart';
import 'widgets/catalogue_detail_layout.dart';
import 'widgets/catalogue_states.dart';

class SeriesDetailsScreen extends ConsumerStatefulWidget {
  const SeriesDetailsScreen({required this.slug, super.key});
  final String slug;

  @override
  ConsumerState<SeriesDetailsScreen> createState() =>
      _SeriesDetailsScreenState();
}

class _SeriesDetailsScreenState extends ConsumerState<SeriesDetailsScreen> {
  int? _selectedSeasonNumber;

  @override
  Widget build(BuildContext context) {
    final series = ref.watch(seriesDetailsProvider(widget.slug));
    return Scaffold(
      backgroundColor: context.tobyColors.pageBackground,
      body: series.when(
        loading: () => const CatalogueLoadingState(detail: true),
        error: (_, _) => CatalogueErrorState(onRetry: _retryAll),
        data: (title) {
          final seasons = ref.watch(seriesSeasonsProvider(widget.slug));
          return seasons.when(
            loading: () => const CatalogueLoadingState(detail: true),
            error: (_, _) => CatalogueErrorState(onRetry: _retryAll),
            data: (items) {
              if (items.isEmpty) {
                return CatalogueDetailLayout(
                  title: title,
                  action: const _NoSeasonAction(),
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
                (season) => season.seasonNumber == _selectedSeasonNumber,
                orElse: () => items.first,
              );
              final request = (
                slug: widget.slug,
                seasonNumber: selected.seasonNumber,
              );
              final episodes = ref.watch(seasonEpisodesProvider(request));
              return CatalogueDetailLayout(
                title: title,
                action: OutlinedButton.icon(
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
                      setState(
                        () => _selectedSeasonNumber = result.seasonNumber,
                      );
                    }
                  },
                  icon: const Icon(Icons.keyboard_arrow_down_rounded),
                  label: Text(
                    'Season ${selected.seasonNumber}: ${selected.title}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                children: [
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
                    data: (values) => EpisodeList(
                      episodes: values,
                      onSelected: (episode) => Navigator.of(context).push<void>(
                        MaterialPageRoute(
                          builder: (_) => EpisodeInformationScreen(
                            seriesSlug: widget.slug,
                            seasonNumber: episode.seasonNumber,
                            episodeNumber: episode.episodeNumber,
                          ),
                        ),
                      ),
                    ),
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
