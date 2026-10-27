import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_theme.dart';
import '../../../design_system/components/surfaces/toby_presentation.dart';
import '../../../design_system/tokens/app_spacing.dart';
import '../../downloads/application/local_download_manager.dart';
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
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                'Downloads',
                                style: Theme.of(
                                  context,
                                ).textTheme.headlineMedium,
                              ),
                            ),
                            TextButton.icon(
                              key: const ValueKey('downloads-open-storage'),
                              onPressed: () => Navigator.of(context).push<void>(
                                MaterialPageRoute(
                                  builder: (_) => const SmartStorageScreen(),
                                ),
                              ),
                              icon: const Icon(Icons.storage_rounded),
                              label: const Text('Storage'),
                            ),
                          ],
                        ),
                        const SizedBox(height: AppSpacing.small),
                        const TobySectionIntro(
                          eyebrow: 'Your offline collection',
                          title: 'Stories to take with you',
                          description:
                              'Ready on your device. Even when you’re offline.',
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
                        else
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
      child: Card(
        elevation: 0,
        color: context.tobyColors.layeredSurface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.medium),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 54,
                    height: 72,
                    decoration: BoxDecoration(
                      color: context.tobyColors.elevatedSurface,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Icon(
                      item.status == LocalDownloadStatus.complete
                          ? Icons.offline_pin_outlined
                          : Icons.movie_outlined,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(
                        item.title,
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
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
