import 'package:flutter/material.dart';

import '../../../design_system/tokens/app_colors.dart';
import '../../../design_system/tokens/app_radius.dart';
import '../../../design_system/tokens/app_spacing.dart';

enum DownloadStatus { downloading, paused, failed, complete }

class DownloadViewItem {
  const DownloadViewItem({
    required this.title,
    required this.progress,
    required this.status,
  });
  final String title;
  final double progress;
  final DownloadStatus status;
}

class DownloadsScreen extends StatefulWidget {
  const DownloadsScreen({
    this.items = const [],
    this.offlineDownloadSupported = false,
    super.key,
  });
  final List<DownloadViewItem> items;
  final bool offlineDownloadSupported;

  @override
  State<DownloadsScreen> createState() => _DownloadsScreenState();
}

class _DownloadsScreenState extends State<DownloadsScreen> {
  late final List<DownloadViewItem> _items = [...widget.items];

  @override
  Widget build(BuildContext context) => SafeArea(
    child: ListView(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.screenHorizontal,
        AppSpacing.large,
        AppSpacing.screenHorizontal,
        120,
      ),
      children: [
        Text('Downloads', style: Theme.of(context).textTheme.headlineMedium),
        const SizedBox(height: AppSpacing.small),
        const Text(
          'Watch saved titles when an offline download is available.',
          style: TextStyle(color: AppColors.muted),
        ),
        const SizedBox(height: AppSpacing.large),
        if (!widget.offlineDownloadSupported) _CapabilityNotice(),
        if (_items.isEmpty)
          const _EmptyDownloads()
        else
          for (var index = 0; index < _items.length; index++)
            _DownloadCard(
              item: _items[index],
              onRetry: () => setState(
                () => _items[index] = DownloadViewItem(
                  title: _items[index].title,
                  progress: 0,
                  status: DownloadStatus.downloading,
                ),
              ),
              onDelete: () => _confirmDelete(index),
            ),
      ],
    ),
  );

  Future<void> _confirmDelete(int index) async {
    final remove = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Remove download?'),
        content: Text(
          '${_items[index].title} will be removed from this device.',
        ),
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
    if (remove == true && mounted) setState(() => _items.removeAt(index));
  }
}

class _CapabilityNotice extends StatelessWidget {
  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(bottom: AppSpacing.large),
    padding: const EdgeInsets.all(AppSpacing.medium),
    decoration: BoxDecoration(
      color: const Color(0xFF0D2440),
      borderRadius: BorderRadius.circular(AppRadius.large),
    ),
    child: const Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(Icons.info_outline_rounded, color: AppColors.secondary),
        SizedBox(width: AppSpacing.medium),
        Expanded(
          child: Text(
            'Offline video download is not enabled in this development build. TOBY TV will not claim a title is available offline until secure storage and licence controls are implemented.',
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
        const Icon(
          Icons.download_done_rounded,
          size: 64,
          color: AppColors.muted,
        ),
        const SizedBox(height: AppSpacing.medium),
        Text(
          'No downloaded titles',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: AppSpacing.small),
        const Text(
          'Downloaded movies and episodes will appear here when offline viewing is supported.',
          style: TextStyle(color: AppColors.muted),
          textAlign: TextAlign.center,
        ),
      ],
    ),
  );
}

class _DownloadCard extends StatelessWidget {
  const _DownloadCard({
    required this.item,
    required this.onRetry,
    required this.onDelete,
  });
  final DownloadViewItem item;
  final VoidCallback onRetry;
  final VoidCallback onDelete;
  @override
  Widget build(BuildContext context) => Card(
    color: AppColors.surface,
    child: Padding(
      padding: const EdgeInsets.all(AppSpacing.medium),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(item.title, style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: AppSpacing.small),
          LinearProgressIndicator(value: item.progress.clamp(0, 1)),
          const SizedBox(height: AppSpacing.small),
          Text(switch (item.status) {
            DownloadStatus.downloading =>
              'Downloading ${(item.progress * 100).round()}%',
            DownloadStatus.paused => 'Paused',
            DownloadStatus.failed => 'Download failed',
            DownloadStatus.complete => 'Available offline',
          }, style: const TextStyle(color: AppColors.muted)),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              if (item.status == DownloadStatus.failed)
                TextButton(onPressed: onRetry, child: const Text('Retry')),
              TextButton(onPressed: onDelete, child: const Text('Delete')),
            ],
          ),
        ],
      ),
    ),
  );
}
