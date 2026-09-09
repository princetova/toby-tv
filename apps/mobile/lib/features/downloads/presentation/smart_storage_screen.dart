import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_theme.dart';
import '../../../design_system/tokens/app_spacing.dart';
import '../application/smart_storage_controller.dart';
import '../domain/smart_storage.dart';

class SmartStorageScreen extends ConsumerStatefulWidget {
  const SmartStorageScreen({super.key});

  @override
  ConsumerState<SmartStorageScreen> createState() => _SmartStorageScreenState();
}

class _SmartStorageScreenState extends ConsumerState<SmartStorageScreen> {
  final _selected = <String>{};

  @override
  Widget build(BuildContext context) {
    final storage = ref.watch(smartStorageControllerProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Storage'),
        actions: [
          IconButton(
            key: const ValueKey('storage-refresh'),
            tooltip: 'Refresh storage',
            onPressed: storage.value?.refreshing == true
                ? null
                : () => ref
                      .read(smartStorageControllerProvider.notifier)
                      .refresh(),
            icon: storage.value?.refreshing == true
                ? const SizedBox.square(
                    dimension: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: storage.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, _) => _StorageError(
          onRetry: () => ref.invalidate(smartStorageControllerProvider),
        ),
        data: _buildStorage,
      ),
    );
  }

  Widget _buildStorage(SmartStorageSnapshot storage) {
    final availableIds = storage.downloads
        .map((item) => item.record.id)
        .toSet();
    _selected.removeWhere((id) => !availableIds.contains(id));
    return ListView(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.screenHorizontal,
        AppSpacing.medium,
        AppSpacing.screenHorizontal,
        48,
      ),
      children: [
        Text('TOBY TV Storage', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: AppSpacing.small),
        Text(
          formatStorageBytes(storage.totalBytes),
          key: const ValueKey('storage-total'),
          style: Theme.of(context).textTheme.displaySmall,
        ),
        Text(
          'Used by TOBY TV offline media',
          style: TextStyle(color: context.tobyColors.subduedText),
        ),
        const SizedBox(height: AppSpacing.large),
        _MetricRow(
          label: 'Downloads',
          bytes: storage.downloadBytes,
          key: const ValueKey('storage-download-bytes'),
        ),
        _MetricRow(
          label: 'Temporary files',
          bytes: storage.temporaryBytes,
          key: const ValueKey('storage-temporary-bytes'),
        ),
        const Divider(height: 40),
        Text(
          'Largest downloads',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: AppSpacing.small),
        if (storage.largestDownloads.isEmpty)
          Text(
            'No completed download files were found.',
            style: TextStyle(color: context.tobyColors.subduedText),
          )
        else
          for (final item in storage.largestDownloads)
            CheckboxListTile(
              key: ValueKey('storage-download-${item.record.id}'),
              contentPadding: EdgeInsets.zero,
              value: _selected.contains(item.record.id),
              onChanged: (selected) => setState(() {
                if (selected == true) {
                  _selected.add(item.record.id);
                } else {
                  _selected.remove(item.record.id);
                }
              }),
              title: Text(item.record.title),
              subtitle: Text(
                '${item.record.quality.label} • ${formatStorageBytes(item.actualBytes)}',
              ),
              controlAffinity: ListTileControlAffinity.trailing,
            ),
        if (_selected.isNotEmpty)
          Align(
            alignment: Alignment.centerRight,
            child: FilledButton.tonalIcon(
              key: const ValueKey('storage-delete-selected'),
              onPressed: () => _confirmSelected(storage),
              icon: const Icon(Icons.delete_outline_rounded),
              label: Text('Delete selected (${_selected.length})'),
            ),
          ),
        const Divider(height: 40),
        Text('Cleanup', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: AppSpacing.small),
        _CleanupRow(
          title: 'Watched downloads',
          detail:
              '${storage.watchedDownloads.length} movie${storage.watchedDownloads.length == 1 ? '' : 's'} • ${formatStorageBytes(storage.watchedBytes)}',
          action: 'Remove',
          actionKey: const ValueKey('storage-remove-watched'),
          enabled: storage.watchedDownloads.isNotEmpty,
          onPressed: () => _confirmWatched(storage),
        ),
        _CleanupRow(
          title: 'Temporary files',
          detail: formatStorageBytes(storage.clearableTemporaryBytes),
          action: 'Clear',
          actionKey: const ValueKey('storage-clear-temporary'),
          enabled: storage.clearableTemporaryBytes > 0,
          onPressed: () => _confirmTemporary(storage),
        ),
        const Divider(height: 40),
        Text(
          'Automatic cleanup',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: AppSpacing.extraSmall),
        Text(
          'Completed downloads are never removed automatically unless you select a policy here.',
          style: TextStyle(color: context.tobyColors.subduedText),
        ),
        const SizedBox(height: AppSpacing.small),
        for (final policy in AutomaticCleanupPolicy.values)
          _PolicyOption(
            policy: policy,
            selected: storage.policy == policy,
            onSelected: () => ref
                .read(smartStorageControllerProvider.notifier)
                .setPolicy(policy),
          ),
        if (storage.message != null) ...[
          const SizedBox(height: AppSpacing.medium),
          Text(
            storage.message!,
            key: const ValueKey('storage-operation-message'),
            style: TextStyle(color: context.tobyColors.subduedText),
          ),
        ],
      ],
    );
  }

  Future<void> _confirmSelected(SmartStorageSnapshot storage) async {
    final selected = storage.downloads
        .where((item) => _selected.contains(item.record.id))
        .toList(growable: false);
    final bytes = selected.fold(0, (total, item) => total + item.actualBytes);
    final confirmed = await _confirm(
      'Delete ${selected.length} selected download${selected.length == 1 ? '' : 's'}?',
      'This will free approximately ${formatStorageBytes(bytes)}.',
    );
    if (!confirmed || !mounted) return;
    final result = await ref
        .read(smartStorageControllerProvider.notifier)
        .deleteSelected(_selected);
    if (!mounted) return;
    setState(_selected.clear);
    _showResult(result);
  }

  Future<void> _confirmWatched(SmartStorageSnapshot storage) async {
    final count = storage.watchedDownloads.length;
    final confirmed = await _confirm(
      'Remove $count watched download${count == 1 ? '' : 's'}?',
      'This will free approximately ${formatStorageBytes(storage.watchedBytes)}.',
    );
    if (!confirmed || !mounted) return;
    final result = await ref
        .read(smartStorageControllerProvider.notifier)
        .removeWatched();
    if (mounted) _showResult(result);
  }

  Future<void> _confirmTemporary(SmartStorageSnapshot storage) async {
    final confirmed = await _confirm(
      'Clear temporary files?',
      'This will remove ${formatStorageBytes(storage.clearableTemporaryBytes)} of inactive partial downloads. Active downloads are never included.',
    );
    if (!confirmed || !mounted) return;
    final result = await ref
        .read(smartStorageControllerProvider.notifier)
        .clearTemporaryFiles();
    if (mounted) _showResult(result);
  }

  Future<bool> _confirm(String title, String detail) async =>
      await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(title),
          content: Text(detail),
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
      ) ??
      false;

  void _showResult(StorageCleanupResult result) {
    final text = result.failedCount > 0
        ? '${result.removedCount} removed; ${result.failedCount} could not be removed.'
        : '${formatStorageBytes(result.freedBytes)} freed.';
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }
}

class _MetricRow extends StatelessWidget {
  const _MetricRow({required this.label, required this.bytes, super.key});

  final String label;
  final int bytes;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: AppSpacing.small),
    child: Row(
      children: [
        Expanded(child: Text(label)),
        Text(
          formatStorageBytes(bytes),
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
      ],
    ),
  );
}

class _CleanupRow extends StatelessWidget {
  const _CleanupRow({
    required this.title,
    required this.detail,
    required this.action,
    required this.actionKey,
    required this.enabled,
    required this.onPressed,
  });

  final String title;
  final String detail;
  final String action;
  final Key actionKey;
  final bool enabled;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => ListTile(
    contentPadding: EdgeInsets.zero,
    title: Text(title),
    subtitle: Text(detail),
    trailing: TextButton(
      key: actionKey,
      onPressed: enabled ? onPressed : null,
      child: Text(action),
    ),
  );
}

class _PolicyOption extends StatelessWidget {
  const _PolicyOption({
    required this.policy,
    required this.selected,
    required this.onSelected,
  });

  final AutomaticCleanupPolicy policy;
  final bool selected;
  final VoidCallback onSelected;

  @override
  Widget build(BuildContext context) => ListTile(
    key: ValueKey('storage-policy-${policy.name}'),
    contentPadding: EdgeInsets.zero,
    onTap: onSelected,
    title: Text(policy.label),
    trailing: Icon(
      selected ? Icons.check_circle_rounded : Icons.circle_outlined,
      color: selected
          ? Theme.of(context).colorScheme.primary
          : context.tobyColors.subduedText,
    ),
  );
}

class _StorageError extends StatelessWidget {
  const _StorageError({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(AppSpacing.large),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.error_outline_rounded, size: 48),
          const SizedBox(height: AppSpacing.small),
          const Text('Storage information could not be loaded.'),
          TextButton(onPressed: onRetry, child: const Text('Retry')),
        ],
      ),
    ),
  );
}
