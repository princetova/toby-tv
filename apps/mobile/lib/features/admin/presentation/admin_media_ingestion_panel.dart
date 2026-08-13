import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../design_system/tokens/app_colors.dart';
import '../../../design_system/tokens/app_spacing.dart';
import '../../auth/domain/auth_models.dart';
import '../application/admin_controller.dart';
import '../data/admin_media_upload.dart';
import '../domain/admin_models.dart';

class AdminMediaIngestionPanel extends ConsumerStatefulWidget {
  const AdminMediaIngestionPanel({super.key});

  @override
  ConsumerState<AdminMediaIngestionPanel> createState() =>
      _AdminMediaIngestionPanelState();
}

class _AdminMediaIngestionPanelState
    extends ConsumerState<AdminMediaIngestionPanel> {
  late Future<List<AdminCatalogueItem>> _drafts;
  AdminCatalogueItem? _selectedTitle;
  PickedAdminVideo? _video;
  AdminMediaIngestionJob? _job;
  AdminUploadCancellation? _cancellation;
  Timer? _pollTimer;
  double _progress = 0;
  bool _busy = false;
  String? _message;
  bool _messageIsError = false;

  @override
  void initState() {
    super.initState();
    _drafts = _loadDrafts();
  }

  Future<List<AdminCatalogueItem>> _loadDrafts() =>
      ref.read(adminRepositoryProvider).catalogue(state: 'DRAFT');

  @override
  void dispose() {
    _pollTimer?.cancel();
    _cancellation?.cancel();
    super.dispose();
  }

  Future<void> _reloadDrafts() async {
    setState(() {
      _drafts = _loadDrafts();
      _message = null;
    });
  }

  Future<void> _selectTitle(AdminCatalogueItem? title) async {
    _pollTimer?.cancel();
    setState(() {
      _selectedTitle = title;
      _job = null;
      _progress = 0;
      _message = null;
    });
    if (title == null) return;
    try {
      final job = await ref
          .read(adminRepositoryProvider)
          .currentMediaIngestion(title.id);
      if (!mounted || _selectedTitle?.id != title.id) return;
      setState(() => _job = job);
      if (job != null && !job.isTerminal) _startPolling(job.id);
    } on AuthApiException catch (error) {
      _show(error.message, error: true);
    } catch (_) {
      _show('Media status could not be loaded. Try again.', error: true);
    }
  }

  Future<void> _pickVideo() async {
    if (_busy) return;
    try {
      final video = await ref.read(adminVideoPickerProvider).pickVideo();
      if (!mounted || video == null) return;
      setState(() {
        _video = video;
        _progress = 0;
        _message = null;
      });
    } catch (_) {
      _show(
        'The video could not be selected. Try another local file.',
        error: true,
      );
    }
  }

  Future<void> _beginUpload() async {
    final title = _selectedTitle;
    final video = _video;
    if (title == null || video == null || _busy) return;
    final repository = ref.read(adminRepositoryProvider);
    setState(() {
      _busy = true;
      _progress = 0;
      _message = 'Creating a secure upload session…';
      _messageIsError = false;
    });

    AdminMediaUploadSession? session;
    try {
      final current = _job;
      session =
          current != null &&
              (current.state == AdminMediaIngestionState.failed ||
                  current.state == AdminMediaIngestionState.cancelled)
          ? await repository.retryMediaIngestion(current.id)
          : await repository.createMediaIngestion(title.id);
      if (!mounted) return;
      setState(() {
        _message = 'Uploading directly to secure media storage…';
      });

      final uploading = await repository.markMediaUploading(
        session.ingestionId,
      );
      if (!mounted) return;
      setState(() => _job = uploading);

      final cancellation = AdminUploadCancellation();
      _cancellation = cancellation;
      await ref
          .read(adminDirectUploadClientProvider)
          .upload(
            video: video,
            uploadUrl: session.uploadUrl,
            cancellation: cancellation,
            onProgress: (value) {
              if (!mounted) return;
              setState(() => _progress = value);
            },
          );
      if (!mounted) return;
      setState(() {
        _progress = 1;
        _message = 'Upload complete. Mux is processing the video…';
      });
      final refreshed = await _refreshJob(session.ingestionId);
      if (refreshed != null && !refreshed.isTerminal) {
        _startPolling(session.ingestionId);
      }
    } on AdminUploadCancelled {
      if (mounted) _show('Upload cancelled.', error: false);
    } on AuthApiException catch (error) {
      _show(error.message, error: true);
    } catch (_) {
      if (session != null) {
        try {
          final failed = await repository.reportMediaUploadFailed(
            session.ingestionId,
          );
          if (mounted) setState(() => _job = failed);
        } catch (_) {
          // A webhook may already have advanced the state; a later refresh
          // resolves the authoritative server status.
        }
      }
      _show(
        'The upload did not complete. Check your connection, then retry safely.',
        error: true,
      );
    } finally {
      _cancellation = null;
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _cancelUpload() async {
    final job = _job;
    if (job == null) return;
    _cancellation?.cancel();
    _pollTimer?.cancel();
    try {
      final cancelled = await ref
          .read(adminRepositoryProvider)
          .cancelMediaIngestion(job.id);
      if (!mounted) return;
      setState(() {
        _job = cancelled;
        _busy = false;
        _message = 'Upload cancelled safely. No media asset was deleted.';
        _messageIsError = false;
      });
    } on AuthApiException catch (error) {
      _show(error.message, error: true);
      await _refreshJob(job.id);
    } catch (_) {
      _show(
        'Cancellation could not be confirmed. Refresh the status.',
        error: true,
      );
      await _refreshJob(job.id);
    }
  }

  Future<AdminMediaIngestionJob?> _refreshJob(String ingestionId) async {
    try {
      final job = await ref
          .read(adminRepositoryProvider)
          .mediaIngestion(ingestionId);
      if (!mounted) return null;
      setState(() {
        _job = job;
        if (job.state == AdminMediaIngestionState.ready) {
          _message =
              'Media ready. Secure signed playback is attached to the draft.';
          _messageIsError = false;
        } else if (job.state == AdminMediaIngestionState.failed) {
          _message = job.lastErrorMessage ?? 'Media processing failed safely.';
          _messageIsError = true;
        } else if (job.state == AdminMediaIngestionState.cancelled) {
          _message = 'Media ingestion is cancelled.';
          _messageIsError = false;
        }
      });
      if (job.isTerminal) _pollTimer?.cancel();
      return job;
    } on AuthApiException catch (error) {
      if (mounted) _show(error.message, error: true);
      return null;
    } catch (_) {
      if (mounted) {
        _show(
          'Status refresh failed. Your upload state remains on the server.',
          error: true,
        );
      }
      return null;
    }
  }

  void _startPolling(String ingestionId) {
    _pollTimer?.cancel();
    _pollTimer = Timer.periodic(const Duration(seconds: 3), (_) {
      unawaited(_refreshJob(ingestionId));
    });
  }

  void _show(String message, {required bool error}) {
    if (!mounted) return;
    setState(() {
      _message = message;
      _messageIsError = error;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const ValueKey('admin-media-ingestion-panel'),
      padding: const EdgeInsets.all(AppSpacing.large),
      decoration: BoxDecoration(
        color: const Color(0xE6171A20),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFF32415F)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.cloud_upload_outlined,
                color: AppColors.brandBlue,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Secure media ingestion',
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Reload draft titles',
                onPressed: _busy ? null : _reloadDrafts,
                icon: const Icon(Icons.refresh_rounded),
              ),
            ],
          ),
          const SizedBox(height: 6),
          const Text(
            'Choose a draft, upload directly to Mux, then wait for verified processing. Viewer publication stays locked until rights and availability gates pass.',
            style: TextStyle(color: AppColors.muted, height: 1.4),
          ),
          const SizedBox(height: AppSpacing.large),
          FutureBuilder<List<AdminCatalogueItem>>(
            future: _drafts,
            builder: (context, snapshot) {
              if (snapshot.connectionState != ConnectionState.done) {
                return const LinearProgressIndicator();
              }
              if (snapshot.hasError) {
                return _InlineState(
                  icon: Icons.cloud_off_rounded,
                  message:
                      'Draft titles are unavailable. Check your connection.',
                  actionLabel: 'Retry',
                  onAction: _reloadDrafts,
                );
              }
              final drafts = snapshot.data ?? const [];
              if (drafts.isEmpty) {
                return const _InlineState(
                  icon: Icons.video_file_outlined,
                  message: 'No draft titles are available for media ingestion.',
                );
              }
              return LayoutBuilder(
                builder: (context, constraints) {
                  final controls = [
                    DropdownButtonFormField<AdminCatalogueItem>(
                      key: const ValueKey('media-ingestion-title'),
                      initialValue:
                          drafts.any((item) => item.id == _selectedTitle?.id)
                          ? _selectedTitle
                          : null,
                      isExpanded: true,
                      dropdownColor: const Color(0xFF20242C),
                      decoration: const InputDecoration(
                        labelText: 'Draft title',
                      ),
                      items: drafts
                          .map(
                            (title) => DropdownMenuItem(
                              value: title,
                              child: Text(
                                '${title.title} • ${title.releaseYear}',
                              ),
                            ),
                          )
                          .toList(),
                      onChanged: _busy ? null : _selectTitle,
                    ),
                    OutlinedButton.icon(
                      key: const ValueKey('media-ingestion-pick-video'),
                      onPressed: _busy ? null : _pickVideo,
                      icon: const Icon(Icons.video_file_outlined),
                      label: Text(
                        _video == null ? 'Choose local video' : _video!.name,
                      ),
                    ),
                  ];
                  if (constraints.maxWidth >= 760) {
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: controls[0]),
                        const SizedBox(width: 12),
                        Expanded(child: controls[1]),
                      ],
                    );
                  }
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      controls[0],
                      const SizedBox(height: 12),
                      controls[1],
                    ],
                  );
                },
              );
            },
          ),
          if (_video != null) ...[
            const SizedBox(height: 10),
            Text(
              '${_video!.name} • ${_formatBytes(_video!.size)}',
              style: const TextStyle(color: AppColors.muted),
            ),
          ],
          if (_job != null) ...[
            const SizedBox(height: AppSpacing.medium),
            _StatusCard(
              job: _job!,
              progress: _progress,
              uploadingLocally: _busy,
            ),
          ],
          if (_message != null) ...[
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  _messageIsError
                      ? Icons.error_outline_rounded
                      : Icons.info_outline_rounded,
                  size: 18,
                  color: _messageIsError
                      ? Colors.orangeAccent
                      : AppColors.brandBlue,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _message!,
                    style: TextStyle(
                      color: _messageIsError
                          ? Colors.orangeAccent
                          : AppColors.muted,
                    ),
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: AppSpacing.medium),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              FilledButton.icon(
                key: const ValueKey('media-ingestion-upload'),
                onPressed: _canUpload ? _beginUpload : null,
                icon: const Icon(Icons.upload_rounded),
                label: Text(
                  _retryable ? 'Retry secure upload' : 'Start secure upload',
                ),
              ),
              if (_job != null &&
                  (_job!.state == AdminMediaIngestionState.created ||
                      _job!.state == AdminMediaIngestionState.uploading))
                OutlinedButton.icon(
                  key: const ValueKey('media-ingestion-cancel'),
                  onPressed: _cancelUpload,
                  icon: const Icon(Icons.cancel_outlined),
                  label: const Text('Cancel'),
                ),
              if (_job != null)
                TextButton.icon(
                  onPressed: () => _refreshJob(_job!.id),
                  icon: const Icon(Icons.sync_rounded),
                  label: const Text('Refresh status'),
                ),
            ],
          ),
        ],
      ),
    );
  }

  bool get _retryable =>
      _job != null &&
      (_job!.state == AdminMediaIngestionState.failed ||
          _job!.state == AdminMediaIngestionState.cancelled);

  bool get _canUpload {
    if (_busy || _selectedTitle == null || _video == null) return false;
    final job = _job;
    return job == null || _retryable;
  }

  String _formatBytes(int bytes) {
    if (bytes >= 1024 * 1024 * 1024) {
      return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(1)} GB';
    }
    if (bytes >= 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    }
    if (bytes >= 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '$bytes B';
  }
}

class _StatusCard extends StatelessWidget {
  const _StatusCard({
    required this.job,
    required this.progress,
    required this.uploadingLocally,
  });

  final AdminMediaIngestionJob job;
  final double progress;
  final bool uploadingLocally;

  @override
  Widget build(BuildContext context) {
    final label = switch (job.state) {
      AdminMediaIngestionState.created => 'Secure session created',
      AdminMediaIngestionState.uploading => 'Uploading',
      AdminMediaIngestionState.processing => 'Processing',
      AdminMediaIngestionState.ready => 'Ready',
      AdminMediaIngestionState.failed => 'Failed safely',
      AdminMediaIngestionState.cancelled => 'Cancelled',
    };
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.28),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(_icon(job.state), color: _color(job.state)),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  label,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          if (uploadingLocally ||
              job.state == AdminMediaIngestionState.uploading) ...[
            const SizedBox(height: 12),
            LinearProgressIndicator(value: progress > 0 ? progress : null),
            if (progress > 0) ...[
              const SizedBox(height: 6),
              Text(
                '${(progress * 100).round()}%',
                style: const TextStyle(color: AppColors.muted),
              ),
            ],
          ],
        ],
      ),
    );
  }

  IconData _icon(AdminMediaIngestionState state) => switch (state) {
    AdminMediaIngestionState.created => Icons.lock_clock_outlined,
    AdminMediaIngestionState.uploading => Icons.cloud_upload_outlined,
    AdminMediaIngestionState.processing => Icons.settings_suggest_outlined,
    AdminMediaIngestionState.ready => Icons.verified_rounded,
    AdminMediaIngestionState.failed => Icons.error_outline_rounded,
    AdminMediaIngestionState.cancelled => Icons.cancel_outlined,
  };

  Color _color(AdminMediaIngestionState state) => switch (state) {
    AdminMediaIngestionState.ready => Colors.greenAccent,
    AdminMediaIngestionState.failed => Colors.orangeAccent,
    AdminMediaIngestionState.cancelled => AppColors.muted,
    _ => AppColors.brandBlue,
  };
}

class _InlineState extends StatelessWidget {
  const _InlineState({
    required this.icon,
    required this.message,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(20),
    decoration: BoxDecoration(
      color: Colors.black.withValues(alpha: 0.24),
      borderRadius: BorderRadius.circular(14),
    ),
    child: Column(
      children: [
        Icon(icon, color: AppColors.muted),
        const SizedBox(height: 8),
        Text(message, textAlign: TextAlign.center),
        if (actionLabel != null && onAction != null) ...[
          const SizedBox(height: 10),
          TextButton(onPressed: onAction, child: Text(actionLabel!)),
        ],
      ],
    ),
  );
}
