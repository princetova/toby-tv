import 'package:flutter/material.dart';

import '../../../app/theme/app_theme.dart';
import '../../../design_system/tokens/app_radius.dart';
import '../../../design_system/tokens/app_spacing.dart';
import '../../discovery/domain/discovery_models.dart';
import '../domain/catalogue_models.dart';
import 'widgets/catalogue_artwork.dart';

class EpisodeList extends StatelessWidget {
  const EpisodeList({
    required this.episodes,
    required this.onSelected,
    this.currentProgress,
    this.fallbackArtworkRef,
    this.fallbackArtworkExpiresAt,
    super.key,
  });
  final List<CatalogueEpisode> episodes;
  final ValueChanged<CatalogueEpisode> onSelected;
  final ContinueWatchingItem? currentProgress;
  final String? fallbackArtworkRef;
  final DateTime? fallbackArtworkExpiresAt;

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
          _EpisodeTile(
            episode: episode,
            progress: currentProgress?.episode?.id == episode.id
                ? currentProgress
                : null,
            fallbackArtworkRef: fallbackArtworkRef,
            fallbackArtworkExpiresAt: fallbackArtworkExpiresAt,
            onTap: () => onSelected(episode),
          ),
      ],
    );
  }
}

class _EpisodeTile extends StatelessWidget {
  const _EpisodeTile({
    required this.episode,
    required this.onTap,
    this.progress,
    this.fallbackArtworkRef,
    this.fallbackArtworkExpiresAt,
  });
  final CatalogueEpisode episode;
  final VoidCallback onTap;
  final ContinueWatchingItem? progress;
  final String? fallbackArtworkRef;
  final DateTime? fallbackArtworkExpiresAt;

  bool get _isCurrent => progress != null && !progress!.completed;
  bool get _isCompleted => progress?.completed ?? false;

  @override
  Widget build(BuildContext context) => Semantics(
    button: episode.isAvailable,
    enabled: episode.isAvailable,
    label: _semanticLabel,
    child: Opacity(
      opacity: episode.isAvailable ? 1 : 0.58,
      child: Container(
        margin: const EdgeInsets.only(bottom: AppSpacing.small),
        decoration: BoxDecoration(
          color: _isCurrent
              ? Theme.of(context).colorScheme.primary.withValues(alpha: 0.12)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(AppRadius.medium),
          border: _isCurrent
              ? Border.all(
                  color: Theme.of(
                    context,
                  ).colorScheme.primary.withValues(alpha: 0.5),
                )
              : null,
        ),
        child: InkWell(
          key: ValueKey(
            'episode-${episode.seasonNumber}-${episode.episodeNumber}',
          ),
          borderRadius: BorderRadius.circular(AppRadius.medium),
          onTap: episode.isAvailable ? onTap : null,
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.small),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final compact = constraints.maxWidth < 340;
                final artworkWidth = compact ? 108.0 : 160.0;
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _EpisodeArtwork(
                      episode: episode,
                      width: artworkWidth,
                      fallbackArtworkRef: fallbackArtworkRef,
                      fallbackArtworkExpiresAt: fallbackArtworkExpiresAt,
                      completed: _isCompleted,
                    ),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.only(left: AppSpacing.medium),
                        child: _EpisodeDetails(
                          episode: episode,
                          progress: progress,
                          compact: compact,
                          current: _isCurrent,
                          completed: _isCompleted,
                        ),
                      ),
                    ),
                    if (episode.isAvailable)
                      const Padding(
                        padding: EdgeInsets.only(left: AppSpacing.extraSmall),
                        child: Icon(Icons.chevron_right_rounded),
                      ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    ),
  );

  String get _semanticLabel {
    final state = !episode.isAvailable
        ? ', unavailable'
        : _isCurrent
        ? ', continue watching at ${(progress!.fraction * 100).round()} percent'
        : _isCompleted
        ? ', completed'
        : '';
    return 'Episode ${episode.episodeNumber}, ${episode.title}, ${episode.runtimeMinutes} minutes$state';
  }
}

class _EpisodeArtwork extends StatelessWidget {
  const _EpisodeArtwork({
    required this.episode,
    required this.width,
    required this.completed,
    this.fallbackArtworkRef,
    this.fallbackArtworkExpiresAt,
  });

  final CatalogueEpisode episode;
  final double width;
  final bool completed;
  final String? fallbackArtworkRef;
  final DateTime? fallbackArtworkExpiresAt;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: width,
    height: width / CatalogueArtworkVariant.backdrop.aspectRatio,
    child: Stack(
      fit: StackFit.expand,
      children: [
        CatalogueArtwork(
          reference: episode.artworkRef ?? fallbackArtworkRef,
          variant: CatalogueArtworkVariant.backdrop,
          borderRadius: AppRadius.small,
          expiresAt: episode.artworkExpiresAt ?? fallbackArtworkExpiresAt,
        ),
        if (completed)
          Align(
            alignment: Alignment.topRight,
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.extraSmall),
              child: DecoratedBox(
                decoration: const BoxDecoration(
                  color: Color(0xE611261E),
                  shape: BoxShape.circle,
                ),
                child: const Padding(
                  padding: EdgeInsets.all(4),
                  child: Icon(
                    Icons.check_rounded,
                    size: 16,
                    color: Color(0xFF74D9A6),
                  ),
                ),
              ),
            ),
          ),
      ],
    ),
  );
}

class _EpisodeDetails extends StatelessWidget {
  const _EpisodeDetails({
    required this.episode,
    required this.compact,
    required this.current,
    required this.completed,
    this.progress,
  });

  final CatalogueEpisode episode;
  final ContinueWatchingItem? progress;
  final bool compact;
  final bool current;
  final bool completed;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      if (current)
        Text(
          'CONTINUE',
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
            color: Theme.of(context).colorScheme.primary,
            fontWeight: FontWeight.w800,
            letterSpacing: 1.1,
          ),
        ),
      Text(
        '${episode.episodeNumber}. ${episode.title}',
        maxLines: compact ? 2 : 1,
        overflow: TextOverflow.ellipsis,
        style: Theme.of(
          context,
        ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
      ),
      const SizedBox(height: AppSpacing.extraSmall),
      Text(
        episode.isAvailable ? '${episode.runtimeMinutes} min' : 'Unavailable',
        style: Theme.of(context).textTheme.labelMedium?.copyWith(
          color: episode.isAvailable
              ? context.tobyColors.secondaryText
              : context.tobyColors.error,
        ),
      ),
      const SizedBox(height: AppSpacing.extraSmall),
      Text(
        episode.synopsis,
        maxLines: compact ? 1 : 2,
        overflow: TextOverflow.ellipsis,
        style: Theme.of(context).textTheme.bodySmall?.copyWith(
          color: context.tobyColors.secondaryText,
          height: 1.3,
        ),
      ),
      if (current) ...[
        const SizedBox(height: AppSpacing.small),
        LinearProgressIndicator(
          key: ValueKey('episode-progress-${episode.id}'),
          value: progress!.fraction,
          minHeight: 3,
          borderRadius: BorderRadius.circular(4),
        ),
      ],
    ],
  );
}
