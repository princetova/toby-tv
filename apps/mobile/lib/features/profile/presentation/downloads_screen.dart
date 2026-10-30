import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_theme.dart';
import '../../../design_system/components/surfaces/toby_presentation.dart';
import '../../../design_system/tokens/app_colors.dart';
import '../../../design_system/tokens/app_radius.dart';
import '../../../design_system/tokens/app_spacing.dart';
import '../../catalogue/presentation/widgets/catalogue_artwork.dart';
import '../../downloads/application/local_download_manager.dart';
import '../../downloads/application/smart_storage_controller.dart';
import '../../downloads/domain/local_download.dart';
import '../../downloads/domain/smart_storage.dart';
import '../../downloads/presentation/offline_movie_player_screen.dart';
import '../../downloads/presentation/offline_playback_driver.dart';
import '../../downloads/presentation/offline_playback_factory.dart';
import '../../downloads/presentation/smart_storage_screen.dart';

class DownloadsScreen extends ConsumerWidget {
  const DownloadsScreen({
    this.offlineDriverFactory = createOfflinePlaybackDriver,
    super.key,
  });

  final OfflinePlaybackDriverFactory offlineDriverFactory;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final downloads = ref.watch(localDownloadManagerProvider);
    final storage = ref.watch(smartStorageControllerProvider);
    final manager = ref.read(localDownloadManagerProvider.notifier);
    return TobyPresentation(
      builder: (context) {
        return ColoredBox(
          color: context.tobyColors.pageBackground,
          child: SafeArea(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.screenHorizontal,
                AppSpacing.large,
                AppSpacing.screenHorizontal,
                120,
              ),
              children: [
                Align(
                  alignment: Alignment.topCenter,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 860),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _DownloadsHero(
                          storage: storage,
                          downloadCount: downloads.records.length,
                          onOpenStorage: () => Navigator.of(context).push<void>(
                            MaterialPageRoute(
                              builder: (_) => const SmartStorageScreen(),
                            ),
                          ),
                        ),
                        const SizedBox(height: AppSpacing.large),
                        if (!downloads.supported) const _CapabilityNotice(),
                        if (downloads.loading)
                          const _DownloadsLoadingState()
                        else if (downloads.error != null)
                          _DownloadsError(
                            message: downloads.error!,
                            onRetry: manager.reload,
                          )
                        else if (downloads.records.isEmpty)
                          const _EmptyDownloads()
                        else ...[
                          _CollectionHeading(count: downloads.records.length),
                          const SizedBox(height: AppSpacing.compact),
                          for (final item in downloads.records)
                            _DownloadCard(
                              key: ValueKey(item.id),
                              item: item,
                              manager: manager,
                              offlineDriverFactory: offlineDriverFactory,
                              onRetry: () => manager.retry(item.id),
                              onCancel: () => manager.cancel(item.id),
                              onDelete: () =>
                                  _confirmDelete(context, manager, item),
                            ),
                        ],
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _confirmDelete(
    BuildContext context,
    LocalDownloadManager manager,
    LocalDownloadRecord item,
  ) async {
    final remove = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Remove download?'),
        content: Text('${item.title} will be removed from this device.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (remove == true) await manager.delete(item.id);
  }
}

class _DownloadsHero extends StatelessWidget {
  const _DownloadsHero({
    required this.storage,
    required this.downloadCount,
    required this.onOpenStorage,
  });

  final AsyncValue<SmartStorageSnapshot> storage;
  final int downloadCount;
  final VoidCallback onOpenStorage;

  @override
  Widget build(BuildContext context) {
    final snapshot = storage.value;
    final totalBytes = snapshot?.totalBytes ?? 0;
    final downloadBytes = snapshot?.downloadBytes ?? 0;
    final temporaryBytes = snapshot?.temporaryBytes ?? 0;
    return Container(
      key: const ValueKey('downloads-hero'),
      padding: const EdgeInsets.all(AppSpacing.large),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppRadius.hero),
        border: Border.all(color: const Color(0x553B9DFF)),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF10243F), Color(0xFF07111F), Color(0xFF05070B)],
          stops: [0, 0.58, 1],
        ),
        boxShadow: const [
          BoxShadow(
            color: Color(0x330A84E8),
            blurRadius: 34,
            offset: Offset(0, 16),
          ),
        ],
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final wide = constraints.maxWidth >= 620;
          final intro = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'OFFLINE LIBRARY',
                style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  color: AppColors.blueHighlight,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.4,
                ),
              ),
              const SizedBox(height: AppSpacing.small),
              Text(
                'Downloads',
                style: Theme.of(context).textTheme.headlineLarge?.copyWith(
                  color: Colors.white,
                  fontWeight: FontWeight.w900,
                  height: 1,
                ),
              ),
              const SizedBox(height: AppSpacing.small),
              Text(
                downloadCount == 0
                    ? 'Your saved stories will stay ready here.'
                    : '$downloadCount ${downloadCount == 1 ? 'title' : 'titles'} ready for travel, commutes and quiet moments.',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: const Color(0xFFC3CDDC),
                  height: 1.45,
                ),
              ),
            ],
          );
          final storagePanel = _StorageSnapshot(
            loading: storage.isLoading,
            failed: storage.hasError,
            totalBytes: totalBytes,
            downloadBytes: downloadBytes,
            temporaryBytes: temporaryBytes,
            onOpenStorage: onOpenStorage,
          );
          if (!wide) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                intro,
                const SizedBox(height: AppSpacing.large),
                storagePanel,
              ],
            );
          }
          return Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(child: intro),
              const SizedBox(width: AppSpacing.extraLarge),
              SizedBox(width: 300, child: storagePanel),
            ],
          );
        },
      ),
    );
  }
}

class _StorageSnapshot extends StatelessWidget {
  const _StorageSnapshot({
    required this.loading,
    required this.failed,
    required this.totalBytes,
    required this.downloadBytes,
    required this.temporaryBytes,
    required this.onOpenStorage,
  });

  final bool loading;
  final bool failed;
  final int totalBytes;
  final int downloadBytes;
  final int temporaryBytes;
  final VoidCallback onOpenStorage;

  @override
  Widget build(BuildContext context) => Material(
    color: const Color(0xB30B1727),
    borderRadius: BorderRadius.circular(AppRadius.large),
    child: InkWell(
      key: const ValueKey('downloads-open-storage'),
      borderRadius: BorderRadius.circular(AppRadius.large),
      onTap: onOpenStorage,
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.medium),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.storage_rounded,
                  color: AppColors.blueHighlight,
                ),
                const SizedBox(width: AppSpacing.small),
                const Expanded(
                  child: Text(
                    'Device storage',
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                const Icon(Icons.arrow_forward_rounded, color: Colors.white70),
              ],
            ),
            const SizedBox(height: AppSpacing.medium),
            Text(
              loading
                  ? 'Calculating…'
                  : failed
                  ? 'Tap to review storage'
                  : formatStorageBytes(totalBytes),
              key: const ValueKey('downloads-storage-total'),
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                color: Colors.white,
                fontWeight: FontWeight.w900,
              ),
            ),
            const SizedBox(height: AppSpacing.small),
            ClipRRect(
              borderRadius: BorderRadius.circular(99),
              child: LinearProgressIndicator(
                minHeight: 5,
                value: loading || totalBytes <= 0
                    ? 0
                    : downloadBytes / totalBytes,
                backgroundColor: Colors.white12,
                color: AppColors.brandBlue,
              ),
            ),
            const SizedBox(height: AppSpacing.small),
            Text(
              failed
                  ? 'Storage details are temporarily unavailable.'
                  : 'Downloads ${formatStorageBytes(downloadBytes)}  •  Temporary ${formatStorageBytes(temporaryBytes)}',
              style: Theme.of(
                context,
              ).textTheme.labelSmall?.copyWith(color: const Color(0xFFB4C1D2)),
            ),
          ],
        ),
      ),
    ),
  );
}

class _CollectionHeading extends StatelessWidget {
  const _CollectionHeading({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: Text(
          'On this device',
          style: Theme.of(
            context,
          ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900),
        ),
      ),
      Text(
        '$count ${count == 1 ? 'download' : 'downloads'}',
        style: TextStyle(color: context.tobyColors.secondaryText),
      ),
    ],
  );
}

class _CapabilityNotice extends StatelessWidget {
  const _CapabilityNotice();

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(bottom: AppSpacing.large),
    padding: const EdgeInsets.all(AppSpacing.medium),
    decoration: BoxDecoration(
      color: context.tobyColors.layeredSurface,
      borderRadius: BorderRadius.circular(12),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(
          Icons.info_outline_rounded,
          color: Theme.of(context).colorScheme.primary,
        ),
        const SizedBox(width: AppSpacing.medium),
        const Expanded(
          child: Text(
            'Offline saving is available in the Android and iOS mobile apps. This browser will not fetch or store the video file.',
          ),
        ),
      ],
    ),
  );
}

class _EmptyDownloads extends StatelessWidget {
  const _EmptyDownloads();
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 56),
    child: Column(
      children: [
        Icon(
          Icons.download_done_rounded,
          size: 52,
          color: Theme.of(context).colorScheme.primary,
        ),
        const SizedBox(height: AppSpacing.medium),
        Text(
          'No downloaded titles',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: AppSpacing.small),
        Text(
          'Save an available movie or episode from its details page.\nYour offline collection starts there.',
          style: TextStyle(color: context.tobyColors.subduedText),
          textAlign: TextAlign.center,
        ),
      ],
    ),
  );
}

class _DownloadCard extends StatefulWidget {
  const _DownloadCard({
    required this.item,
    required this.manager,
    required this.offlineDriverFactory,
    required this.onRetry,
    required this.onCancel,
    required this.onDelete,
    super.key,
  });
  final LocalDownloadRecord item;
  final LocalDownloadManager manager;
  final OfflinePlaybackDriverFactory offlineDriverFactory;
  final Future<void> Function() onRetry;
  final Future<void> Function() onCancel;
  final Future<void> Function() onDelete;

  @override
  State<_DownloadCard> createState() => _DownloadCardState();
}

class _DownloadCardState extends State<_DownloadCard> {
  late Future<int?> _actualBytes;
  late Future<bool> _isPlayable;
  var _openingPlayback = false;

  @override
  void initState() {
    super.initState();
    _refreshFileState();
  }

  @override
  void didUpdateWidget(covariant _DownloadCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    final oldItem = oldWidget.item;
    final item = widget.item;
    if (oldWidget.manager != widget.manager ||
        oldItem.id != item.id ||
        oldItem.status != item.status ||
        oldItem.bytesReceived != item.bytesReceived ||
        oldItem.localFilePath != item.localFilePath) {
      _refreshFileState();
    }
  }

  void _refreshFileState() {
    final item = widget.item;
    _actualBytes = widget.manager.actualBytes(item);
    _isPlayable =
        item.status == LocalDownloadStatus.complete &&
            item.localFilePath != null
        ? widget.manager.isPlayable(item)
        : Future<bool>.value(false);
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final manager = widget.manager;
    final offlineDriverFactory = widget.offlineDriverFactory;
    final onRetry = widget.onRetry;
    final onCancel = widget.onCancel;
    final onDelete = widget.onDelete;
    return Semantics(
      container: true,
      label: _semanticsLabel(item),
      child: Container(
        margin: const EdgeInsets.only(bottom: AppSpacing.compact),
        decoration: BoxDecoration(
          color: context.tobyColors.layeredSurface,
          borderRadius: BorderRadius.circular(AppRadius.large),
          border: Border.all(color: context.tobyColors.outline),
          boxShadow: const [
            BoxShadow(
              color: Color(0x22000000),
              blurRadius: 20,
              offset: Offset(0, 10),
            ),
          ],
        ),
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.medium),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(AppRadius.medium),
                    child: SizedBox(
                      key: ValueKey('download-artwork-${item.id}'),
                      width: 118,
                      height: 72,
                      child: CatalogueArtwork(
                        reference: item.artworkRef,
                        variant: CatalogueArtworkVariant.backdrop,
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _DownloadStatusBadge(status: item.status),
                        const SizedBox(height: AppSpacing.small),
                        Text(
                          item.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.titleMedium
                              ?.copyWith(fontWeight: FontWeight.w900),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              if (item.episodeId != null)
                Text(
                  '${item.seriesTitle ?? 'Series'} • S${item.seasonNumber ?? '?'} E${item.episodeNumber ?? '?'}',
                  key: ValueKey('download-episode-context-${item.id}'),
                  style: TextStyle(color: context.tobyColors.subduedText),
                ),
              if (item.episodeId != null) const SizedBox(height: 4),
              FutureBuilder<int?>(
                future: _actualBytes,
                builder: (context, snapshot) {
                  final knownBytes = snapshot.data ?? item.totalBytes;
                  return Text(
                    knownBytes == null || knownBytes <= 0
                        ? '${item.quality.label} • Preparing download'
                        : '${item.quality.label} • ${formatStorageBytes(knownBytes)}',
                    style: TextStyle(color: context.tobyColors.subduedText),
                  );
                },
              ),
              const SizedBox(height: AppSpacing.small),
              if (item.status == LocalDownloadStatus.queued ||
                  item.status == LocalDownloadStatus.downloading)
                Semantics(
                  label: 'Download progress ${(item.progress * 100).round()}%',
                  value: '${(item.progress * 100).round()}%',
                  child: LinearProgressIndicator(
                    value: item.totalBytes == null ? null : item.progress,
                  ),
                ),
              const SizedBox(height: AppSpacing.small),
              if (item.status == LocalDownloadStatus.complete)
                FutureBuilder<bool>(
                  future: _isPlayable,
                  builder: (context, snapshot) => Text(
                    snapshot.connectionState != ConnectionState.done
                        ? 'Checking offline file…'
                        : snapshot.data == true
                        ? 'Available offline'
                        : 'Offline file missing',
                    style: TextStyle(color: context.tobyColors.subduedText),
                  ),
                )
              else
                Text(switch (item.status) {
                  LocalDownloadStatus.queued => 'Preparing download…',
                  LocalDownloadStatus.checkAgain =>
                    item.failureMessage ??
                        'Your download is still being prepared. Check again.',
                  LocalDownloadStatus.unavailable =>
                    item.failureMessage ?? 'This download is unavailable.',
                  LocalDownloadStatus.downloading =>
                    'Downloading ${(item.progress * 100).round()}%',
                  LocalDownloadStatus.failed =>
                    item.failureMessage ?? 'Download interrupted',
                  LocalDownloadStatus.complete => 'Checking offline file…',
                }, style: TextStyle(color: context.tobyColors.subduedText)),
              if (kDebugMode && item.failureCode != null) ...[
                const SizedBox(height: 4),
                Text(
                  'Debug: ${item.failureCode!.wireValue}',
                  key: ValueKey('download-debug-${item.id}'),
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: context.tobyColors.subduedText,
                  ),
                ),
                if (item.failureDetail != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    'Detail: ${item.failureDetail}',
                    key: ValueKey('download-debug-detail-${item.id}'),
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: context.tobyColors.subduedText,
                    ),
                  ),
                ],
              ],
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  if (item.status == LocalDownloadStatus.queued ||
                      item.status == LocalDownloadStatus.downloading)
                    TextButton(
                      onPressed: onCancel,
                      child: const Text('Cancel'),
                    ),
                  if (item.status == LocalDownloadStatus.failed ||
                      item.status == LocalDownloadStatus.checkAgain)
                    TextButton(
                      onPressed: onRetry,
                      child: Text(
                        item.status == LocalDownloadStatus.checkAgain
                            ? 'Check again'
                            : 'Retry',
                      ),
                    ),
                  if (item.status == LocalDownloadStatus.complete &&
                      item.localFilePath != null)
                    FutureBuilder<bool>(
                      future: _isPlayable,
                      builder: (context, snapshot) => TextButton(
                        onPressed: snapshot.data == true && !_openingPlayback
                            ? () => _openPlayback(
                                item,
                                manager,
                                offlineDriverFactory,
                              )
                            : null,
                        child: const Text('Play'),
                      ),
                    ),
                  TextButton(onPressed: onDelete, child: const Text('Delete')),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _semanticsLabel(LocalDownloadRecord item) => switch (item.status) {
    LocalDownloadStatus.complete => '${item.title}, available offline',
    LocalDownloadStatus.downloading =>
      '${item.title}, downloading ${(item.progress * 100).round()} percent',
    LocalDownloadStatus.failed => '${item.title}, download failed',
    LocalDownloadStatus.queued => '${item.title}, preparing download',
    LocalDownloadStatus.checkAgain => '${item.title}, download needs checking',
    LocalDownloadStatus.unavailable => '${item.title}, download unavailable',
  };

  Future<void> _openPlayback(
    LocalDownloadRecord item,
    LocalDownloadManager manager,
    OfflinePlaybackDriverFactory offlineDriverFactory,
  ) async {
    if (_openingPlayback || !mounted) return;
    setState(() => _openingPlayback = true);
    try {
      await Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder: (_) => OfflineMoviePlayerScreen(
            title: item.title,
            localPath: item.localFilePath!,
            mediaAssetId: item.id,
            fileExists: () => manager.isPlayable(item),
            onWatched: () => manager.markWatched(item.id),
            driverFactory: offlineDriverFactory,
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _openingPlayback = false);
    }
  }
}

class _DownloadStatusBadge extends StatelessWidget {
  const _DownloadStatusBadge({required this.status});

  final LocalDownloadStatus status;

  @override
  Widget build(BuildContext context) {
    final (label, icon, color) = switch (status) {
      LocalDownloadStatus.complete => (
        'READY OFFLINE',
        Icons.offline_pin_rounded,
        const Color(0xFF63D9A6),
      ),
      LocalDownloadStatus.downloading => (
        'DOWNLOADING',
        Icons.downloading_rounded,
        AppColors.blueHighlight,
      ),
      LocalDownloadStatus.queued => (
        'QUEUED',
        Icons.schedule_rounded,
        AppColors.blueHighlight,
      ),
      LocalDownloadStatus.failed => (
        'NEEDS ATTENTION',
        Icons.error_outline_rounded,
        Theme.of(context).colorScheme.error,
      ),
      LocalDownloadStatus.checkAgain => (
        'CHECK STATUS',
        Icons.sync_rounded,
        const Color(0xFFFFCC80),
      ),
      LocalDownloadStatus.unavailable => (
        'UNAVAILABLE',
        Icons.block_rounded,
        context.tobyColors.secondaryText,
      ),
    };
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: color),
        const SizedBox(width: 5),
        Flexible(
          child: Text(
            label,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: color,
              fontWeight: FontWeight.w900,
              letterSpacing: 0.8,
            ),
          ),
        ),
      ],
    );
  }
}

class _DownloadsLoadingState extends StatelessWidget {
  const _DownloadsLoadingState();

  @override
  Widget build(BuildContext context) => Column(
    children: List.generate(
      3,
      (index) => Container(
        height: 116,
        margin: EdgeInsets.only(bottom: index == 2 ? 0 : AppSpacing.medium),
        decoration: BoxDecoration(
          color: context.tobyColors.layeredSurface,
          borderRadius: BorderRadius.circular(14),
        ),
      ),
    ),
  );
}

class _DownloadsError extends StatelessWidget {
  const _DownloadsError({required this.message, required this.onRetry});

  final String message;
  final Future<void> Function() onRetry;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 48),
    child: Column(
      children: [
        const Icon(Icons.error_outline_rounded, size: 48),
        const SizedBox(height: AppSpacing.small),
        Text(message, textAlign: TextAlign.center),
        TextButton(onPressed: onRetry, child: const Text('Retry')),
      ],
    ),
  );
}
