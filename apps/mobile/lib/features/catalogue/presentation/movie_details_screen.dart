import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../design_system/components/buttons/toby_primary_button.dart';
import '../application/catalogue_controller.dart';
import '../application/movie_ambient_resolver.dart';
import '../domain/catalogue_models.dart';
import '../domain/movie_ambient_palette.dart';
import '../../discovery/data/discovery_repository.dart';
import '../../discovery/presentation/widgets/my_list_action_button.dart';
import '../../comments/presentation/movie_comments_section.dart';
import '../../micro_reviews/presentation/movie_micro_review_section.dart';
import '../../downloads/application/local_download_manager.dart';
import '../../downloads/data/download_session_repository.dart';
import '../../downloads/domain/download_session.dart';
import '../../downloads/domain/local_download.dart';
import '../../playback/application/playback_session_controller.dart';
import '../../share_cards/application/movie_share_service.dart';
import '../../share_cards/domain/movie_share_card_models.dart';
import '../../share_cards/presentation/movie_share_button.dart';
import 'movie_player_screen.dart';
import 'widgets/catalogue_detail_layout.dart';
import 'widgets/catalogue_artwork.dart';
import 'widgets/catalogue_states.dart';
import 'widgets/movie_ambient_surface.dart';

class MovieDetailsScreen extends ConsumerWidget {
  const MovieDetailsScreen({
    required this.slug,
    this.initialTitle,
    this.driverFactory = createMoviePlaybackDriver,
    this.discoveryRepository,
    this.myListRepository,
    this.downloadRepository,
    this.shareAction = shareMovie,
    this.ambientResolver,
    super.key,
  });
  final String slug;
  final CatalogueTitle? initialTitle;
  final MoviePlaybackDriverFactory driverFactory;
  final DiscoveryRepository? discoveryRepository;
  final DiscoveryRepository? myListRepository;
  final DownloadSessionRepository? downloadRepository;
  final MovieShareAction shareAction;
  final MovieAmbientResolver? ambientResolver;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final movie = ref.watch(movieDetailsProvider(slug));
    final authoritativeTitle = movie.value;
    final preliminaryTitle =
        initialTitle != null &&
            initialTitle!.kind == CatalogueKind.movie &&
            initialTitle!.slug == slug
        ? initialTitle
        : null;
    final visibleTitle = authoritativeTitle ?? preliminaryTitle;
    return Scaffold(
      key: const ValueKey('movie-details-theme-surface'),
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: visibleTitle == null
          ? movie.when(
              loading: () => const CatalogueLoadingState(detail: true),
              error: (_, _) => CatalogueErrorState(
                onRetry: () => ref.invalidate(movieDetailsProvider(slug)),
              ),
              data: (_) => const SizedBox.shrink(),
            )
          : MovieAmbientSurface(
              backdropRef: visibleTitle.backdropRef,
              posterRef: visibleTitle.posterRef,
              resolver: ambientResolver,
              builder: (context, palette) => DecoratedBox(
                key: const ValueKey('movie-details-ambient-surface'),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      palette.surfaceTint,
                      palette.surfaceTint,
                      Theme.of(context).scaffoldBackgroundColor,
                    ],
                    stops: const [0, 0.48, 0.84],
                  ),
                ),
                child: DecoratedBox(
                  key: const ValueKey('movie-details-ambient-radial-field'),
                  decoration: BoxDecoration(
                    gradient: RadialGradient(
                      center: const Alignment(0.62, -0.82),
                      radius: 1.18,
                      colors: [
                        palette.softAccent.withValues(
                          alpha: Theme.of(context).brightness == Brightness.dark
                              ? 0.40
                              : 0.08,
                        ),
                        Colors.transparent,
                      ],
                    ),
                  ),
                  child: _buildDetails(
                    context,
                    ref,
                    visibleTitle,
                    ambientPalette: palette,
                    authoritative: authoritativeTitle != null,
                    refreshing: movie.isRefreshing,
                    refreshFailed: movie.hasError,
                  ),
                ),
              ),
            ),
    );
  }

  Widget _buildDetails(
    BuildContext context,
    WidgetRef ref,
    CatalogueTitle value, {
    required MovieAmbientPalette ambientPalette,
    required bool authoritative,
    required bool refreshing,
    required bool refreshFailed,
  }) {
    final playbackAvailable = authoritative && value.playbackAvailable;
    final playAction = _MoviePlayAction(
      authoritative: authoritative,
      playbackAvailable: playbackAvailable,
      onPlay: !playbackAvailable
          ? null
          : () => Navigator.of(context).push<void>(
              MaterialPageRoute(
                builder: (_) => MoviePlayerScreen(
                  title: value.title,
                  titleId: value.id,
                  loadPlaybackSession: () => ref
                      .read(playbackSessionRepositoryProvider)
                      .create(titleId: value.id),
                  loadPlaybackSessionForQuality: (quality) => ref
                      .read(playbackSessionRepositoryProvider)
                      .create(titleId: value.id, quality: quality),
                  loadPlaybackSessionForConfiguration:
                      (quality, subtitleTrackId) => ref
                          .read(playbackSessionRepositoryProvider)
                          .create(
                            titleId: value.id,
                            quality: quality,
                            subtitleTrackId: subtitleTrackId,
                          ),
                  shareTitle: value,
                  shareAction: shareAction,
                  ambientResolver: ambientResolver,
                  driverFactory: driverFactory,
                  loadProgress: discoveryRepository == null
                      ? null
                      : () => discoveryRepository!.progress(value.id),
                  saveProgress: discoveryRepository == null
                      ? null
                      : (position, duration) async {
                          final progress = await discoveryRepository!
                              .saveProgress(
                                value.id,
                                position: position,
                                duration: duration,
                              );
                          if (progress.completed || progress.fraction >= 0.9) {
                            await ref
                                .read(localDownloadManagerProvider.notifier)
                                .markTitleWatched(
                                  value.id,
                                  watchedAt: progress.lastWatchedAt,
                                );
                          }
                        },
                ),
              ),
            ),
    );
    final downloadAction = ContentDownloadAction(
      titleId: value.id,
      title: value.title,
      enabled: playbackAvailable,
      repository: downloadRepository,
      artworkRef: value.posterRef ?? value.backdropRef,
    );
    final myListEnabled =
        discoveryRepository != null || myListRepository != null;
    final shareButton = MovieShareButton(
      title: value,
      variant: MovieShareVariant.recommend,
      shareAction: shareAction,
    );
    return CatalogueArtworkRefreshScope(
      onRetry: () => ref.invalidate(movieDetailsProvider(slug)),
      child: CatalogueDetailLayout(
        title: value,
        ambientPalette: ambientPalette,
        cinematicMovie: true,
        action: _MovieActionCluster(
          playAction: playAction,
          downloadAction: downloadAction,
          shareAction: shareButton,
          myListAction: myListEnabled ? MyListActionButton(title: value) : null,
        ),
        children: [
          if (!authoritative || refreshing || refreshFailed)
            _DetailsRefreshStatus(
              failed: refreshFailed,
              onRetry: () => ref.invalidate(movieDetailsProvider(slug)),
            ),
          if (value.attributionText != null) _ContentInformation(title: value),
          if (authoritative) MovieMicroReviewSection(titleId: value.id),
          if (authoritative) MovieCommentsSection(titleId: value.id),
        ],
      ),
    );
  }
}

class _MoviePlayAction extends StatefulWidget {
  const _MoviePlayAction({
    required this.authoritative,
    required this.playbackAvailable,
    required this.onPlay,
  });

  final bool authoritative;
  final bool playbackAvailable;
  final Future<void> Function()? onPlay;

  @override
  State<_MoviePlayAction> createState() => _MoviePlayActionState();
}

class _MoviePlayActionState extends State<_MoviePlayAction> {
  bool _opening = false;

  Future<void> _open() async {
    final onPlay = widget.onPlay;
    if (_opening || onPlay == null) return;
    setState(() => _opening = true);
    try {
      await onPlay();
    } finally {
      if (mounted) setState(() => _opening = false);
    }
  }

  @override
  Widget build(BuildContext context) => TobyPrimaryButton(
    key: const ValueKey('movie-details-play'),
    label: !widget.authoritative
        ? 'Checking availability…'
        : widget.playbackAvailable
        ? 'Play'
        : 'Playback unavailable',
    fullWidth: true,
    onPressed: widget.onPlay == null || _opening ? null : _open,
  );
}

class _MovieActionCluster extends StatelessWidget {
  const _MovieActionCluster({
    required this.playAction,
    required this.downloadAction,
    required this.shareAction,
    this.myListAction,
  });

  final Widget playAction;
  final Widget downloadAction;
  final Widget shareAction;
  final Widget? myListAction;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final wide = constraints.maxWidth >= 620;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(width: wide ? 280 : double.infinity, child: playAction),
          const SizedBox(height: 10),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SizedBox(width: wide ? 190 : 170, child: downloadAction),
              shareAction,
              if (myListAction != null)
                ConstrainedBox(
                  constraints: const BoxConstraints(minWidth: 148),
                  child: myListAction!,
                ),
            ],
          ),
        ],
      );
    },
  );
}

class _DetailsRefreshStatus extends StatelessWidget {
  const _DetailsRefreshStatus({required this.failed, required this.onRetry});

  final bool failed;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 16),
    child: Row(
      key: const ValueKey('movie-details-refresh-status'),
      children: [
        if (failed)
          const Icon(Icons.cloud_off_rounded, size: 20)
        else
          const SizedBox.square(
            dimension: 18,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            failed
                ? 'Current availability could not be checked.'
                : 'Checking current availability…',
          ),
        ),
        if (failed)
          TextButton(
            key: const ValueKey('movie-details-refresh-retry'),
            onPressed: onRetry,
            child: const Text('Retry'),
          ),
      ],
    ),
  );
}

class ContentDownloadAction extends ConsumerStatefulWidget {
  const ContentDownloadAction({
    required this.titleId,
    required this.title,
    required this.enabled,
    this.repository,
    this.episodeId,
    this.seriesTitle,
    this.seasonNumber,
    this.episodeNumber,
    this.runtimeMinutes,
    this.artworkRef,
    this.keyPrefix = 'movie',
    super.key,
  });

  final String titleId;
  final String title;
  final bool enabled;
  final DownloadSessionRepository? repository;
  final String? episodeId;
  final String? seriesTitle;
  final int? seasonNumber;
  final int? episodeNumber;
  final int? runtimeMinutes;
  final String? artworkRef;
  final String keyPrefix;

  @override
  ConsumerState<ContentDownloadAction> createState() =>
      _ContentDownloadActionState();
}

class _ContentDownloadActionState extends ConsumerState<ContentDownloadAction> {
  DownloadQuality? _selectedQuality;

  Future<void> _chooseQuality() async {
    final quality = await showModalBottomSheet<DownloadQuality>(
      context: context,
      builder: (sheetContext) => SafeArea(
        child: Column(
          key: const ValueKey('download-quality-sheet'),
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 22, 24, 8),
              child: Text(
                'Download quality',
                style: Theme.of(
                  sheetContext,
                ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
              ),
            ),
            for (final option in DownloadQuality.values)
              ListTile(
                key: ValueKey('download-quality-${option.name}'),
                minTileHeight: 56,
                title: Text(option.label),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => Navigator.pop(sheetContext, option),
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (!mounted || quality == null) return;
    setState(() => _selectedQuality = quality);
    unawaited(
      ref
          .read(localDownloadManagerProvider.notifier)
          .start(
            titleId: widget.titleId,
            title: widget.title,
            quality: quality,
            repository: widget.repository,
            episodeId: widget.episodeId,
            seriesTitle: widget.seriesTitle,
            seasonNumber: widget.seasonNumber,
            episodeNumber: widget.episodeNumber,
            runtimeMinutes: widget.runtimeMinutes,
            artworkRef: widget.artworkRef,
          ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final localState = _selectedQuality == null
        ? null
        : ref.watch(localDownloadManagerProvider);
    final localRecord = _selectedQuality == null
        ? null
        : localState!.records
              .where(
                (record) =>
                    record.titleId == widget.titleId &&
                    record.episodeId == widget.episodeId &&
                    record.quality == _selectedQuality,
              )
              .firstOrNull;
    final recordId = localRecord?.id;
    final transferActive =
        localRecord?.status == LocalDownloadStatus.queued ||
        localRecord?.status == LocalDownloadStatus.downloading;
    final statusMessage = switch (localRecord?.status) {
      LocalDownloadStatus.queued => 'Preparing download…',
      LocalDownloadStatus.checkAgain =>
        localRecord?.failureMessage ??
            'Your download is still being prepared. Check again.',
      LocalDownloadStatus.unavailable =>
        localRecord?.failureMessage ?? 'This download is unavailable.',
      LocalDownloadStatus.downloading =>
        'Downloading… ${((localRecord?.progress ?? 0) * 100).round()}%',
      LocalDownloadStatus.failed =>
        localRecord?.failureMessage ?? 'Download interrupted. Try again.',
      LocalDownloadStatus.complete => 'Downloaded',
      null => null,
    };
    return Semantics(
      container: true,
      label: 'Offline download preparation',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              key: ValueKey('${widget.keyPrefix}-download-action'),
              onPressed: !widget.enabled || transferActive
                  ? null
                  : _chooseQuality,
              icon: const Icon(Icons.download_rounded),
              label: const Text('Download'),
            ),
          ),
          if (localRecord != null) ...[
            const SizedBox(height: 10),
            if (transferActive)
              LinearProgressIndicator(
                value:
                    localRecord.status == LocalDownloadStatus.downloading &&
                        localRecord.totalBytes != null
                    ? localRecord.progress
                    : null,
              ),
            if (transferActive) const SizedBox(height: 8),
            Text(
              statusMessage ?? '',
              key: ValueKey('${widget.keyPrefix}-download-status'),
              textAlign: TextAlign.center,
              style: TextStyle(
                color: localRecord.status == LocalDownloadStatus.failed
                    ? Theme.of(context).colorScheme.error
                    : Theme.of(context).colorScheme.onSurfaceVariant,
                fontWeight: FontWeight.w600,
              ),
            ),
            if (kDebugMode && localRecord.failureCode != null) ...[
              const SizedBox(height: 4),
              Text(
                'Debug: ${localRecord.failureCode!.wireValue}',
                key: ValueKey('${widget.keyPrefix}-download-debug'),
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.labelSmall,
              ),
              if (localRecord.failureDetail != null)
                Text(
                  localRecord.failureDetail!,
                  key: ValueKey('${widget.keyPrefix}-download-debug-detail'),
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.labelSmall,
                ),
            ],
            if (transferActive && recordId != null)
              Align(
                alignment: Alignment.center,
                child: TextButton(
                  key: ValueKey('${widget.keyPrefix}-download-cancel'),
                  onPressed: () => ref
                      .read(localDownloadManagerProvider.notifier)
                      .cancel(recordId),
                  child: const Text('Cancel'),
                ),
              )
            else if ((localRecord.status == LocalDownloadStatus.failed ||
                    localRecord.status == LocalDownloadStatus.checkAgain) &&
                recordId != null)
              Align(
                alignment: Alignment.center,
                child: TextButton(
                  key: ValueKey('${widget.keyPrefix}-local-download-retry'),
                  onPressed: () => ref
                      .read(localDownloadManagerProvider.notifier)
                      .retry(recordId),
                  child: Text(
                    localRecord.status == LocalDownloadStatus.checkAgain
                        ? 'Check again'
                        : 'Retry',
                  ),
                ),
              ),
          ],
        ],
      ),
    );
  }
}

class _ContentInformation extends StatelessWidget {
  const _ContentInformation({required this.title});

  final CatalogueTitle title;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    label: 'Content information and attribution',
    child: Padding(
      padding: const EdgeInsets.only(top: 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Content information',
            style: Theme.of(
              context,
            ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 10),
          if (title.licenceName != null)
            Text(
              title.licenceName!,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          const SizedBox(height: 6),
          Text(title.attributionText!),
          if (title.rightsSourceUrl != null) ...[
            const SizedBox(height: 6),
            SelectableText(
              title.rightsSourceUrl!,
              style: TextStyle(color: Theme.of(context).colorScheme.primary),
            ),
          ],
        ],
      ),
    ),
  );
}
