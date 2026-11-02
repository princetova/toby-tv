import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_theme.dart';
import '../../../design_system/components/buttons/toby_primary_button.dart';
import '../../../design_system/tokens/app_radius.dart';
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
      appBar: AppBar(title: const Text('Episode')),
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
    final progress = initialProgress?.episode?.id == episode.id
        ? initialProgress
        : null;
    final artworkRef =
        episode.artworkRef ?? series?.backdropRef ?? series?.posterRef;
    final artworkExpiresAt =
        episode.artworkExpiresAt ??
        series?.backdropArtworkExpiresAt ??
        series?.posterArtworkExpiresAt;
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
            constraints: const BoxConstraints(maxWidth: 1040),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _EpisodeIdentity(seriesTitle: series?.title, episode: episode),
                const SizedBox(height: AppSpacing.medium),
                LayoutBuilder(
                  builder: (context, constraints) {
                    final wide = constraints.maxWidth >= 720;
                    final artwork = AspectRatio(
                      aspectRatio: 16 / 9,
                      child: CatalogueArtwork(
                        reference: artworkRef,
                        variant: CatalogueArtworkVariant.backdrop,
                        borderRadius: AppRadius.large,
                        expiresAt: artworkExpiresAt,
                        onRetry: onRefreshArtwork,
                      ),
                    );
                    final actions = _EpisodeActions(
                      episode: episode,
                      series: series,
                      seriesId: seriesId,
                      progress: progress,
                      shareAction: shareAction,
                      onPlay: () => _playEpisode(context, ref),
                    );
                    if (!wide) {
                      return Column(
                        children: [
                          artwork,
                          const SizedBox(height: AppSpacing.large),
                          actions,
                        ],
                      );
                    }
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(flex: 7, child: artwork),
                        const SizedBox(width: AppSpacing.large),
                        Expanded(flex: 4, child: actions),
                      ],
                    );
                  },
                ),
                const SizedBox(height: AppSpacing.large),
                _AvailabilityCard(episode: episode),
                if (progress != null && !progress.completed) ...[
                  const SizedBox(height: AppSpacing.medium),
                  _EpisodeProgress(progress: progress),
                ] else if (progress?.completed ?? false) ...[
                  const SizedBox(height: AppSpacing.medium),
                  const _EpisodeCompletion(),
                ],
                const SizedBox(height: AppSpacing.large),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 720),
                  child: Text(
                    episode.synopsis,
                    style: const TextStyle(fontSize: 16, height: 1.55),
                  ),
                ),
                const SizedBox(height: AppSpacing.extraLarge),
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
                const SizedBox(height: AppSpacing.extraLarge),
                Divider(color: context.tobyColors.outline),
                EpisodeMicroReviewSection(episodeId: episode.id),
                const SizedBox(height: AppSpacing.extraLarge),
                Divider(color: context.tobyColors.outline),
                EpisodeCommentsSection(episodeId: episode.id),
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
          seriesTitle: ref.read(seriesDetailsProvider(seriesSlug)).value?.title,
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

class _EpisodeIdentity extends StatelessWidget {
  const _EpisodeIdentity({required this.seriesTitle, required this.episode});
  final String? seriesTitle;
  final CatalogueEpisode episode;

  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    label:
        '${seriesTitle ?? 'Series'}, season ${episode.seasonNumber}, episode ${episode.episodeNumber}, ${episode.title}',
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (seriesTitle != null)
          Text(
            seriesTitle!,
            style: Theme.of(context).textTheme.labelLarge?.copyWith(
              color: Theme.of(context).colorScheme.primary,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.6,
            ),
          ),
        const SizedBox(height: AppSpacing.extraSmall),
        Text(
          'S${episode.seasonNumber} E${episode.episodeNumber}',
          style: Theme.of(context).textTheme.labelLarge?.copyWith(
            color: context.tobyColors.secondaryText,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: AppSpacing.extraSmall),
        Text(
          episode.title,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(
            context,
          ).textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w900),
        ),
        const SizedBox(height: AppSpacing.extraSmall),
        Text(
          '${episode.runtimeMinutes} min',
          style: TextStyle(
            color: context.tobyColors.secondaryText,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    ),
  );
}

class _EpisodeActions extends StatelessWidget {
  const _EpisodeActions({
    required this.episode,
    required this.series,
    required this.seriesId,
    required this.progress,
    required this.shareAction,
    required this.onPlay,
  });
  final CatalogueEpisode episode;
  final CatalogueTitle? series;
  final String seriesId;
  final ContinueWatchingItem? progress;
  final EpisodeShareAction shareAction;
  final Future<void> Function() onPlay;

  @override
  Widget build(BuildContext context) {
    final resume = progress != null && !progress!.completed;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (resume) ...[
          Text(
            'CONTINUE WATCHING',
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: Theme.of(context).colorScheme.primary,
              fontWeight: FontWeight.w800,
              letterSpacing: 1.1,
            ),
          ),
          const SizedBox(height: AppSpacing.extraSmall),
          Text(
            'S${episode.seasonNumber} E${episode.episodeNumber} · ${episode.title}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.titleSmall,
          ),
          const SizedBox(height: AppSpacing.compact),
        ],
        if (episode.playbackAvailable)
          _EpisodePlayAction(resume: resume, onPlay: onPlay)
        else if (episode.isAvailable)
          Text(
            'This episode is still processing.',
            style: TextStyle(color: context.tobyColors.secondaryText),
          ),
        const SizedBox(height: AppSpacing.medium),
        LayoutBuilder(
          builder: (context, constraints) {
            final download = ContentDownloadAction(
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
            );
            final share = series == null
                ? const SizedBox.shrink()
                : EpisodeShareButton(
                    target: EpisodeShareTarget(
                      series: series!,
                      episode: episode,
                    ),
                    shareAction: shareAction,
                  );
            if (constraints.maxWidth < 340 || series == null) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  download,
                  if (series != null) ...[
                    const SizedBox(height: AppSpacing.small),
                    share,
                  ],
                ],
              );
            }
            return Row(
              children: [
                Expanded(child: download),
                const SizedBox(width: AppSpacing.small),
                Expanded(child: share),
              ],
            );
          },
        ),
      ],
    );
  }
}

class _EpisodePlayAction extends StatefulWidget {
  const _EpisodePlayAction({required this.resume, required this.onPlay});

  final bool resume;
  final Future<void> Function() onPlay;

  @override
  State<_EpisodePlayAction> createState() => _EpisodePlayActionState();
}

class _EpisodePlayActionState extends State<_EpisodePlayAction> {
  bool _opening = false;

  Future<void> _open() async {
    if (_opening) return;
    setState(() => _opening = true);
    try {
      await widget.onPlay();
    } finally {
      if (mounted) setState(() => _opening = false);
    }
  }

  @override
  Widget build(BuildContext context) => TobyPrimaryButton(
    key: const ValueKey('episode-details-play'),
    label: widget.resume ? 'Resume' : 'Play',
    fullWidth: true,
    onPressed: _opening ? null : _open,
  );
}

class _EpisodeProgress extends StatelessWidget {
  const _EpisodeProgress({required this.progress});
  final ContinueWatchingItem progress;
  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Watch progress ${(progress.fraction * 100).round()} percent',
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '${(progress.fraction * 100).round()}% watched',
          style: Theme.of(context).textTheme.labelMedium?.copyWith(
            color: context.tobyColors.secondaryText,
          ),
        ),
        const SizedBox(height: AppSpacing.extraSmall),
        LinearProgressIndicator(
          value: progress.fraction,
          minHeight: 3,
          borderRadius: BorderRadius.circular(4),
        ),
      ],
    ),
  );
}

class _EpisodeCompletion extends StatelessWidget {
  const _EpisodeCompletion();
  @override
  Widget build(BuildContext context) => Row(
    children: [
      Icon(
        Icons.check_circle_outline_rounded,
        size: 18,
        color: context.tobyColors.success,
      ),
      const SizedBox(width: AppSpacing.small),
      const Text('Completed'),
    ],
  );
}

class _EpisodeNavigation extends StatefulWidget {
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
  State<_EpisodeNavigation> createState() => _EpisodeNavigationState();
}

class _EpisodeNavigationState extends State<_EpisodeNavigation> {
  late Future<EpisodePlaybackNeighbors> _neighbors;

  @override
  void initState() {
    super.initState();
    _neighbors = widget.navigator.neighborsFor(widget.target);
  }

  @override
  void didUpdateWidget(covariant _EpisodeNavigation oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.target.seriesId != widget.target.seriesId ||
        oldWidget.target.seriesSlug != widget.target.seriesSlug ||
        oldWidget.target.episode.id != widget.target.episode.id) {
      _neighbors = widget.navigator.neighborsFor(widget.target);
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<EpisodePlaybackNeighbors>(
    future: _neighbors,
    builder: (context, snapshot) {
      final neighbors = snapshot.data;
      if (neighbors == null ||
          (neighbors.previous == null && neighbors.next == null)) {
        return const SizedBox.shrink();
      }
      return LayoutBuilder(
        builder: (context, constraints) {
          final previous = _EpisodeNeighborButton(
            key: const ValueKey('episode-previous'),
            target: neighbors.previous,
            previous: true,
            onOpen: _open,
          );
          final next = _EpisodeNeighborButton(
            key: const ValueKey('episode-next'),
            target: neighbors.next,
            previous: false,
            onOpen: _open,
          );
          if (constraints.maxWidth < 480) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                previous,
                const SizedBox(height: AppSpacing.small),
                next,
              ],
            );
          }
          return Row(
            children: [
              Expanded(child: previous),
              const SizedBox(width: AppSpacing.medium),
              Expanded(child: next),
            ],
          );
        },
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
          driverFactory: widget.driverFactory,
          shareAction: widget.shareAction,
        ),
      ),
    );
  }
}

class _EpisodeNeighborButton extends StatelessWidget {
  const _EpisodeNeighborButton({
    required super.key,
    required this.target,
    required this.previous,
    required this.onOpen,
  });
  final EpisodePlaybackTarget? target;
  final bool previous;
  final void Function(BuildContext, EpisodePlaybackTarget) onOpen;

  @override
  Widget build(BuildContext context) {
    final episode = target?.episode;
    final label = episode == null
        ? previous
              ? 'No previous episode'
              : 'No next episode'
        : 'S${episode.seasonNumber} E${episode.episodeNumber} · ${episode.title}';
    return Semantics(
      button: episode != null,
      label: '${previous ? 'Previous' : 'Next'} episode: $label',
      child: OutlinedButton(
        onPressed: episode == null ? null : () => onOpen(context, target!),
        style: OutlinedButton.styleFrom(
          alignment: previous ? Alignment.centerLeft : Alignment.centerRight,
          padding: const EdgeInsets.all(AppSpacing.medium),
        ),
        child: Row(
          children: [
            if (previous) const Icon(Icons.arrow_back_rounded),
            if (previous) const SizedBox(width: AppSpacing.small),
            Expanded(
              child: Column(
                crossAxisAlignment: previous
                    ? CrossAxisAlignment.start
                    : CrossAxisAlignment.end,
                children: [
                  Text(
                    previous ? 'PREVIOUS EPISODE' : 'NEXT EPISODE',
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.7,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
                ],
              ),
            ),
            if (!previous) const SizedBox(width: AppSpacing.small),
            if (!previous) const Icon(Icons.arrow_forward_rounded),
          ],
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
