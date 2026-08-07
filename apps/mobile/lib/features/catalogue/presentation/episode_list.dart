import 'package:flutter/material.dart';

import '../../../design_system/tokens/app_colors.dart';
import '../../../design_system/tokens/app_spacing.dart';
import '../domain/catalogue_models.dart';
import 'widgets/abstract_catalogue_artwork.dart';

class EpisodeList extends StatelessWidget {
  const EpisodeList({
    required this.episodes,
    required this.onSelected,
    super.key,
  });
  final List<CatalogueEpisode> episodes;
  final ValueChanged<CatalogueEpisode> onSelected;

  @override
  Widget build(BuildContext context) {
    if (episodes.isEmpty) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: AppSpacing.extraLarge),
        child: Center(
          child: Text(
            'No episodes are available in this season yet.',
            style: TextStyle(color: AppColors.muted),
            textAlign: TextAlign.center,
          ),
        ),
      );
    }
    return Column(
      children: [
        for (final episode in episodes)
          _EpisodeTile(episode: episode, onTap: () => onSelected(episode)),
      ],
    );
  }
}

class _EpisodeTile extends StatelessWidget {
  const _EpisodeTile({required this.episode, required this.onTap});
  final CatalogueEpisode episode;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Opacity(
    opacity: episode.isAvailable ? 1 : 0.58,
    child: InkWell(
      key: ValueKey('episode-${episode.seasonNumber}-${episode.episodeNumber}'),
      borderRadius: BorderRadius.circular(16),
      onTap: episode.isAvailable ? onTap : null,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.small),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final compact = constraints.maxWidth < 340;
            final artwork = SizedBox(
              width: compact ? 102 : 132,
              height: compact ? 68 : 82,
              child: AbstractCatalogueArtwork(
                seed: episode.artworkRef ?? episode.id,
                borderRadius: 12,
                icon: episode.isAvailable
                    ? Icons.play_arrow_rounded
                    : Icons.lock_outline_rounded,
              ),
            );
            final details = Expanded(
              child: Padding(
                padding: const EdgeInsets.only(left: AppSpacing.medium),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${episode.episodeNumber}. ${episode.title}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      episode.isAvailable
                          ? '${episode.runtimeMinutes} min'
                          : 'Unavailable',
                      style: TextStyle(
                        color: episode.isAvailable
                            ? AppColors.muted
                            : AppColors.error,
                        fontSize: 12,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      episode.synopsis,
                      maxLines: compact ? 1 : 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppColors.muted,
                        fontSize: 13,
                        height: 1.25,
                      ),
                    ),
                  ],
                ),
              ),
            );
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [artwork, details],
            );
          },
        ),
      ),
    ),
  );
}
