import 'dart:async';

import '../../../app/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../design_system/tokens/app_colors.dart';
import '../../../design_system/tokens/app_spacing.dart';
import '../../auth/domain/auth_models.dart';
import '../application/admin_controller.dart';
import '../data/admin_media_upload.dart';
import '../domain/admin_models.dart';

class AdminEpisodeIngestionTarget {
  const AdminEpisodeIngestionTarget({
    required this.title,
    required this.seasonId,
    required this.episodeId,
  });

  final AdminCatalogueItem title;
  final String seasonId;
  final String episodeId;
}

class AdminMediaIngestionPanel extends ConsumerStatefulWidget {
  const AdminMediaIngestionPanel({
    this.titleTarget,
    this.episodeTarget,
    this.editable = true,
    super.key,
  }) : assert(titleTarget == null || episodeTarget == null);

  /// A fixed movie target used from Title Operations.  The dashboard keeps
  /// using the unbound picker mode, while series episodes use [episodeTarget].
  final AdminCatalogueItem? titleTarget;
  final AdminEpisodeIngestionTarget? episodeTarget;
  final bool editable;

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
    final target = widget.episodeTarget?.title ?? widget.titleTarget;
    _drafts = target == null ? _loadDrafts() : Future.value([target]);
    if (target != null) {
      _selectedTitle = target;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_loadCurrentTarget());
      });
    }
  }

  Future<List<AdminCatalogueItem>> _loadDrafts() async {
    final repository = ref.read(adminRepositoryProvider);

    final results = await Future.wait([
      repository.catalogue(state: 'DRAFT'),
      repository.catalogue(state: 'APPROVED'),
    ]);

    return [
      ...results[0],
      ...results[1],
    ].where((title) => title.kind == 'MOVIE').toList(growable: false);
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    _cancellation?.cancel();
    super.dispose();
  }

  Future<void> _reloadDrafts() async {
    if (_isFixedTarget) {
      await _loadCurrentTarget();
      return;
    }
    setState(() {
      _drafts = _loadDrafts();
      _message = null;
    });
  }

  Future<void> _loadCurrentTarget() async {
    final episodeTarget = widget.episodeTarget;
    final title = episodeTarget?.title ?? widget.titleTarget;
    if (title == null) return;
    try {
      final job = episodeTarget == null
          ? await ref
                .read(adminRepositoryProvider)
                .currentMediaIngestion(title.id)
          : await ref
                .read(adminSeriesRepositoryProvider)
                .currentEpisodeMediaIngestion(
                  title.id,
                  episodeTarget.seasonId,
                  episodeTarget.episodeId,
                );
      if (!mounted || _selectedTitle?.id != title.id) {
        return;
      }
      setState(() {
        _job = job;
        if (job != null) _applyJobPresentation(job);
      });
      if (job != null && !job.isTerminal) _startPolling(job.id);
    } on AuthApiException catch (error) {
      _show(error.message, error: true);
    } catch (_) {
      _show('Media status could not be loaded. Try again.', error: true);
    }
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
      setState(() {
        _job = job;
        if (job != null) _applyJobPresentation(job);
      });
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
    } catch (error, stackTrace) {
      debugPrint('Admin video picker failed (${error.runtimeType}).');
      debugPrintStack(stackTrace: stackTrace);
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
          : widget.episodeTarget == null
          ? await repository.createMediaIngestion(title.id)
          : await ref
                .read(adminSeriesRepositoryProvider)
                .createEpisodeMediaIngestion(
                  title.id,
                  widget.episodeTarget!.seasonId,
                  widget.episodeTarget!.episodeId,
                );
      if (!mounted) return;
      setState(() {
        _message =
            'Uploading directly to Mux in resumable chunks. Failed chunks retry automatically…';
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
      if (mounted) {
        setState(() {
          _video = null;
          _progress = 0;
        });
        _show('Upload stopped. Select the video again to retry.', error: false);
      }
    } on AuthApiException catch (error) {
      _show(error.message, error: true);
    } catch (_) {
      if (session != null) {
        try {
          final failed = await repository.reportMediaUploadFailed(
            session.ingestionId,
          );
          if (mounted) {
            setState(() {
              _job = failed;
              _video = null;
              _progress = 0;
            });
          }
        } catch (_) {
          // A webhook may already have advanced the state; a later refresh
          // resolves the authoritative server status.
        }
      }
      _show(
        'Upload interrupted. Check your connection, select the video again, then retry safely.',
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
        _video = null;
        _progress = 0;
        _message = cancelled.lastErrorCode == 'REMOTE_CANCEL_UNCONFIRMED'
            ? 'Upload stopped locally. Remote cancellation was not confirmed, but this draft is safe to retry. No media asset was deleted.'
            : 'Upload cancelled safely. No media asset was deleted.';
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
        _applyJobPresentation(job);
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
    _pollTimer = Timer.periodic(const Duration(seconds: 5), (_) {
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

  void _applyJobPresentation(AdminMediaIngestionJob job) {
    _message = null;
    _messageIsError = false;
    switch (job.state) {
      case AdminMediaIngestionState.created:
        if (_cancellation == null) {
          _message =
              'This secure upload session is not available after a browser restart. Cancel it, then select the video again.';
        }
      case AdminMediaIngestionState.uploading:
        if (_cancellation == null) {
          _message =
              'Upload interrupted in this browser. Refresh checks Mux; if it cannot recover, cancel and select the file again.';
        }
      case AdminMediaIngestionState.processing:
        _message = 'Upload accepted. Mux is processing the video.';
      case AdminMediaIngestionState.ready:
        _message = _isTitleTarget
            ? 'Movie media ready. Secure signed playback is attached.'
            : 'Media ready. Secure signed playback is attached to the draft.';
      case AdminMediaIngestionState.failed:
        _video = null;
        _progress = 0;
        _message = job.lastErrorMessage ?? 'Media processing failed safely.';
        _messageIsError = true;
      case AdminMediaIngestionState.cancelled:
        _video = null;
        _progress = 0;
        _message = job.lastErrorCode == 'REMOTE_CANCEL_UNCONFIRMED'
            ? 'Upload interrupted and cancelled locally. Select the video again to retry.'
            : 'Media ingestion is cancelled. Select the video again to retry.';
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const ValueKey('admin-media-ingestion-panel'),
      padding: const EdgeInsets.all(AppSpacing.large),
      decoration: BoxDecoration(
        color: context.tobyColors.layeredSurface,
        borderRadius: BorderRadius.circular(14),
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
                  _panelTitle,
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    color: context.tobyColors.primaryText,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              IconButton(
                tooltip: _isDashboardPicker
                    ? 'Reload eligible titles'
                    : 'Refresh media status',
                onPressed: _busy ? null : _reloadDrafts,
                icon: const Icon(Icons.refresh_rounded),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            _panelDescription,
            style: TextStyle(
              color: context.tobyColors.secondaryText,
              height: 1.4,
            ),
          ),
          const SizedBox(height: AppSpacing.large),
          Text(
            _isDashboardPicker
                ? '01  TITLE  /  02  SOURCE VIDEO  /  03  PROCESSING'
                : widget.episodeTarget != null
                ? '01  EPISODE  /  02  SOURCE VIDEO  /  03  PROCESSING'
                : '01  MOVIE  /  02  SOURCE VIDEO  /  03  PROCESSING',
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: context.tobyColors.secondaryText,
              letterSpacing: 1.1,
            ),
          ),
          const SizedBox(height: 14),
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
                  message:
                      'No eligible movies are available for media ingestion. Series media is uploaded from its individual episodes.',
                );
              }
              return LayoutBuilder(
                builder: (context, constraints) {
                  final controls = [
                    _isDashboardPicker
                        ? DropdownButtonFormField<AdminCatalogueItem>(
                            key: const ValueKey('media-ingestion-title'),
                            initialValue:
                                drafts.any(
                                  (item) => item.id == _selectedTitle?.id,
                                )
                                ? _selectedTitle
                                : null,
                            isExpanded: true,
                            dropdownColor: context.tobyColors.layeredSurface,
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
                          )
                        : _FixedTargetCard(
                            title: _selectedTitle!,
                            state: _fixedTargetStateMessage,
                          ),
                    Container(
                      padding: const EdgeInsets.all(24),
                      decoration: BoxDecoration(
                        color: context.tobyColors.elevatedSurface,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.video_file_outlined,
                            size: 36,
                            color: AppColors.brandBlue,
                          ),
                          const SizedBox(height: 12),
                          Text(
                            _video == null
                                ? 'Choose your source video'
                                : 'Source video selected',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          const SizedBox(height: 6),
                          const Text(
                            'MP4 • MOV • WebM',
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 16),
                          OutlinedButton.icon(
                            key: const ValueKey('media-ingestion-pick-video'),
                            onPressed: _canChooseVideo ? _pickVideo : null,
                            icon: const Icon(Icons.video_file_outlined),
                            label: Text(
                              _video == null
                                  ? 'Choose local video'
                                  : 'Change video',
                            ),
                          ),
                        ],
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
              style: TextStyle(color: context.tobyColors.secondaryText),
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
          if (_job == null && _isTitleTarget) ...[
            const SizedBox(height: AppSpacing.medium),
            const _NoMovieMediaState(),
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
                      ? context.tobyColors.warning
                      : AppColors.brandBlue,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _message!,
                    style: TextStyle(
                      color: _messageIsError
                          ? context.tobyColors.warning
                          : context.tobyColors.secondaryText,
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
                label: Text(_uploadLabel),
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

  bool get _isDashboardPicker =>
      widget.titleTarget == null && widget.episodeTarget == null;

  bool get _isTitleTarget => widget.titleTarget != null;

  bool get _isFixedTarget => !_isDashboardPicker;

  String get _panelTitle => _isDashboardPicker
      ? 'Secure media ingestion'
      : widget.episodeTarget != null
      ? 'Episode media'
      : 'Movie media';

  String get _panelDescription => _isDashboardPicker
      ? 'Choose a draft, upload directly to Mux, then wait for verified processing. Viewer publication stays locked until rights and availability gates pass.'
      : widget.episodeTarget != null
      ? 'Upload this episode directly to Mux, then wait for verified protected playback before publishing it.'
      : 'Review this movie’s secure Mux media status. Upload, processing, ready, and failed states stay visible here.';

  String? get _fixedTargetStateMessage {
    if (!_isTitleTarget) return null;
    final state = widget.titleTarget!.state;
    if (!widget.editable) {
      return 'You can view movie media status, but your role cannot upload media.';
    }
    if (state == 'PUBLISHED') {
      return 'Movie media cannot currently be replaced while this title is published.';
    }
    if (state != 'DRAFT' && state != 'APPROVED') {
      return 'Movie media cannot currently be uploaded while this title is ${state.toLowerCase()}.';
    }
    return null;
  }

  bool get _canChooseVideo =>
      !_busy && _selectedTitle != null && _fixedTargetStateMessage == null;

  String get _uploadLabel {
    if (_retryable) {
      return _isTitleTarget ? 'Retry movie upload' : 'Retry secure upload';
    }
    if (_isTitleTarget) {
      return _job?.state == AdminMediaIngestionState.ready
          ? 'Replace movie'
          : 'Upload movie';
    }
    return 'Start secure upload';
  }

  bool get _canUpload {
    if (_busy ||
        _selectedTitle == null ||
        _video == null ||
        _fixedTargetStateMessage != null) {
      return false;
    }
    final job = _job;
    return job == null ||
        _retryable ||
        (_isTitleTarget && job.state == AdminMediaIngestionState.ready);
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

class _FixedTargetCard extends StatelessWidget {
  const _FixedTargetCard({required this.title, required this.state});

  final AdminCatalogueItem title;
  final String? state;

  @override
  Widget build(BuildContext context) => Container(
    key: const ValueKey('media-ingestion-fixed-target'),
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: context.tobyColors.elevatedSurface,
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: context.tobyColors.outline),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title.title,
          style: Theme.of(
            context,
          ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 4),
        Text(
          '${title.releaseYear} • ${title.state}',
          style: TextStyle(color: context.tobyColors.secondaryText),
        ),
        if (state != null) ...[
          const SizedBox(height: 10),
          Text(
            state!,
            style: TextStyle(color: context.tobyColors.secondaryText),
          ),
        ],
      ],
    ),
  );
}

class _NoMovieMediaState extends StatelessWidget {
  const _NoMovieMediaState();

  @override
  Widget build(BuildContext context) => Container(
    key: const ValueKey('movie-media-empty-state'),
    width: double.infinity,
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: context.tobyColors.elevatedSurface,
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: context.tobyColors.outline),
    ),
    child: const Text('No movie media has been uploaded yet.'),
  );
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
      AdminMediaIngestionState.uploading =>
        uploadingLocally ? 'Uploading' : 'Upload interrupted',
      AdminMediaIngestionState.processing => 'Processing',
      AdminMediaIngestionState.ready => 'Ready',
      AdminMediaIngestionState.failed => 'Failed safely',
      AdminMediaIngestionState.cancelled => 'Cancelled',
    };
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: context.tobyColors.elevatedSurface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: context.tobyColors.outline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(_icon(job.state), color: _color(context, job.state)),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(
                    color: context.tobyColors.primaryText,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          if (uploadingLocally) ...[
            const SizedBox(height: 12),
            LinearProgressIndicator(value: progress > 0 ? progress : null),
            if (progress > 0) ...[
              const SizedBox(height: 6),
              Text(
                '${(progress * 100).round()}%',
                style: TextStyle(color: context.tobyColors.secondaryText),
              ),
            ],
          ],
          const SizedBox(height: 6),
          Text(
            _description,
            style: TextStyle(
              color: context.tobyColors.secondaryText,
              height: 1.35,
            ),
          ),
        ],
      ),
    );
  }

  String get _description => switch (job.state) {
    AdminMediaIngestionState.created =>
      'A secure upload session is ready. Choose the source video to continue.',
    AdminMediaIngestionState.uploading =>
      uploadingLocally
          ? 'Uploading directly to secure media storage.'
          : 'The upload needs attention. Refresh status or select the video again.',
    AdminMediaIngestionState.processing =>
      'Mux is preparing this asset. Refresh status when processing completes.',
    AdminMediaIngestionState.ready =>
      'Verified protected playback is ready for the applicable publication workflow.',
    AdminMediaIngestionState.failed =>
      'Processing did not complete. Use the safe retry action to try again.',
    AdminMediaIngestionState.cancelled =>
      'This ingestion was cancelled. Select a source video to start another secure upload.',
  };

  IconData _icon(AdminMediaIngestionState state) => switch (state) {
    AdminMediaIngestionState.created => Icons.lock_clock_outlined,
    AdminMediaIngestionState.uploading => Icons.cloud_upload_outlined,
    AdminMediaIngestionState.processing => Icons.settings_suggest_outlined,
    AdminMediaIngestionState.ready => Icons.verified_rounded,
    AdminMediaIngestionState.failed => Icons.error_outline_rounded,
    AdminMediaIngestionState.cancelled => Icons.cancel_outlined,
  };

  Color _color(BuildContext context, AdminMediaIngestionState state) =>
      switch (state) {
        AdminMediaIngestionState.ready => context.tobyColors.success,
        AdminMediaIngestionState.failed => context.tobyColors.warning,
        AdminMediaIngestionState.cancelled => context.tobyColors.secondaryText,
        _ => Theme.of(context).colorScheme.primary,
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
      color: context.tobyColors.elevatedSurface,
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: context.tobyColors.outline),
    ),
    child: Column(
      children: [
        Icon(icon, color: context.tobyColors.secondaryText),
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
