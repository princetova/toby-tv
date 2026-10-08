import 'package:flutter/material.dart';

import '../../../app/theme/app_theme.dart';
import '../../../design_system/tokens/app_spacing.dart';
import '../domain/catalogue_models.dart';
import 'widgets/catalogue_artwork.dart';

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
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.extraLarge),
        child: Center(
          child: Text(
            'No episodes are available in this season yet.',
            style: TextStyle(color: context.tobyColors.secondaryText),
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
            final artworkWidth = compact ? 102.0 : 132.0;
            final artwork = SizedBox(
              width: artworkWidth,
              height:
                  artworkWidth / CatalogueArtworkVariant.backdrop.aspectRatio,
              child: CatalogueArtwork(
                reference: episode.artworkRef,
                variant: CatalogueArtworkVariant.backdrop,
                borderRadius: 12,
                expiresAt: episode.artworkExpiresAt,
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
                            ? context.tobyColors.secondaryText
                            : context.tobyColors.error,
                        fontSize: 12,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      episode.synopsis,
                      maxLines: compact ? 1 : 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: context.tobyColors.secondaryText,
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
