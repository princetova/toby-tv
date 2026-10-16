import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_theme.dart';
import '../../auth/domain/auth_models.dart';
import '../application/admin_controller.dart';
import '../data/admin_caption_upload.dart';
import '../data/admin_repository.dart';
import '../domain/admin_models.dart';

class AdminCaptionsPanel extends ConsumerStatefulWidget {
  const AdminCaptionsPanel({
    required this.titleId,
    required this.editable,
    this.seasonId,
    this.episodeId,
    this.episodeLabel,
    super.key,
  });

  final String titleId;
  final bool editable;
  final String? seasonId;
  final String? episodeId;
  final String? episodeLabel;

  bool get isEpisode => seasonId != null && episodeId != null;

  @override
  ConsumerState<AdminCaptionsPanel> createState() => _AdminCaptionsPanelState();
}

class _AdminCaptionsPanelState extends ConsumerState<AdminCaptionsPanel> {
  late Future<_CaptionPanelData> _data;
  AdminCaptionLanguage _language = AdminCaptionLanguage.english;
  PickedAdminCaption? _selected;
  AdminCaptionTrack? _replacementTarget;
  bool _busy = false;
  double? _progress;
  String? _error;
  Timer? _statusRefresh;

  @override
  void initState() {
    super.initState();
    _data = _load();
  }

  Future<_CaptionPanelData> _load() async {
    final repository = ref.read(adminRepositoryProvider);
    final media = widget.isEpisode
        ? await (repository as AdminSeriesRepository)
              .currentEpisodeMediaIngestion(
                widget.titleId,
                widget.seasonId!,
                widget.episodeId!,
              )
        : await repository.currentMediaIngestion(widget.titleId);
    if (media?.state != AdminMediaIngestionState.ready) {
      _syncStatusRefresh(const []);
      return _CaptionPanelData(media: media, tracks: const []);
    }
    try {
      final data = _CaptionPanelData(
        media: media,
        tracks: await _captions(repository),
      );
      _syncStatusRefresh(data.tracks);
      return data;
    } catch (_) {
      _syncStatusRefresh(const []);
      throw const _CaptionStatusUnavailable(mediaReady: true);
    }
  }

  void _reload() => setState(() => _data = _load());

  void _syncStatusRefresh(List<AdminCaptionTrack> tracks) {
    final hasPendingTrack = tracks.any(
      (track) =>
          track.status == AdminCaptionStatus.uploading ||
          track.status == AdminCaptionStatus.preparing ||
          track.replacementStatus == AdminCaptionStatus.uploading ||
          track.replacementStatus == AdminCaptionStatus.preparing,
    );
    if (!hasPendingTrack) {
      _statusRefresh?.cancel();
      _statusRefresh = null;
      return;
    }
    _statusRefresh ??= Timer.periodic(const Duration(seconds: 4), (_) {
      if (!mounted || _busy) return;
      _reload();
    });
  }

  @override
  void dispose() {
    _statusRefresh?.cancel();
    super.dispose();
  }

  Future<void> _choose() async {
    try {
      final value = await ref.read(adminCaptionPickerProvider).pickCaption();
      if (value == null || !mounted) return;
      setState(() {
        _selected = value;
        _error = null;
      });
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Choose a valid SRT or WebVTT file.');
      }
    }
  }

  Future<void> _upload() async {
    final selected = _selected;
    if (_busy || selected == null) return;
    final replacement = _replacementTarget;
    setState(() {
      _busy = true;
      _progress = 0;
      _error = null;
    });
    try {
      final repository = ref.read(adminRepositoryProvider);
      final session = replacement == null
          ? await _createUploadSession(repository, selected)
          : await _createReplacementUploadSession(
              repository,
              replacement,
              selected,
            );
      await ref
          .read(adminCaptionUploadClientProvider)
          .upload(
            caption: selected,
            uploadUrl: session.uploadUrl,
            headers: session.requiredHeaders,
            onProgress: (value) {
              if (mounted) setState(() => _progress = value);
            },
          );
      if (replacement == null) {
        await _completeUpload(repository, session.captionTrack.id);
      } else {
        await _completeReplacement(repository, replacement.id);
      }
      if (!mounted) return;
      setState(() {
        _selected = null;
        _replacementTarget = null;
        _progress = null;
        _data = _load();
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Subtitle submitted. Mux is preparing the track.'),
        ),
      );
    } on AuthApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (_) {
      if (mounted) {
        setState(() {
          _error = replacement == null
              ? 'The subtitle could not be attached. Check the file, media status, and language.'
              : 'The subtitle could not be replaced. The existing track is unchanged.';
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _replace(AdminCaptionTrack track) async {
    if (_busy) return;
    setState(() {
      _replacementTarget = track;
      _selected = null;
      _language = AdminCaptionLanguage.values.firstWhere(
        (item) => item.code == track.languageCode,
        orElse: () => AdminCaptionLanguage.english,
      );
      _error = null;
    });
    await _choose();
  }

  Future<void> _remove(AdminCaptionTrack track) async {
    if (_busy) return;
    final approved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('Remove ${track.displayLabel} subtitles?'),
        content: const Text(
          'This removes only this subtitle track. The video media will not change.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (approved != true || !mounted) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await _removeCaption(ref.read(adminRepositoryProvider), track.id);
      if (!mounted) return;
      setState(() => _data = _load());
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Subtitle removed. Video media is unchanged.'),
        ),
      );
    } on AuthApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (_) {
      if (mounted) {
        setState(
          () => _error = 'The subtitle could not be removed. Try again.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  AdminEpisodeCaptionRepository _episodeRepository(
    AdminRepository repository,
  ) => repository as AdminEpisodeCaptionRepository;

  Future<List<AdminCaptionTrack>> _captions(AdminRepository repository) =>
      widget.isEpisode
      ? _episodeRepository(
          repository,
        ).episodeCaptions(widget.titleId, widget.seasonId!, widget.episodeId!)
      : repository.captions(widget.titleId);

  Future<AdminCaptionUploadSession> _createUploadSession(
    AdminRepository repository,
    PickedAdminCaption selected,
  ) => widget.isEpisode
      ? _episodeRepository(repository).createEpisodeCaptionUploadSession(
          widget.titleId,
          widget.seasonId!,
          widget.episodeId!,
          _language,
          selected.name,
          selected.mimeType,
          selected.size,
        )
      : repository.createCaptionUploadSession(
          widget.titleId,
          _language,
          selected.name,
          selected.mimeType,
          selected.size,
        );

  Future<AdminCaptionUploadSession> _createReplacementUploadSession(
    AdminRepository repository,
    AdminCaptionTrack replacement,
    PickedAdminCaption selected,
  ) => widget.isEpisode
      ? _episodeRepository(
          repository,
        ).createEpisodeCaptionReplacementUploadSession(
          widget.titleId,
          widget.seasonId!,
          widget.episodeId!,
          replacement.id,
          _language,
          selected.name,
          selected.mimeType,
          selected.size,
        )
      : repository.createCaptionReplacementUploadSession(
          widget.titleId,
          replacement.id,
          _language,
          selected.name,
          selected.mimeType,
          selected.size,
        );

  Future<void> _completeUpload(
    AdminRepository repository,
    String captionTrackId,
  ) => widget.isEpisode
      ? _episodeRepository(repository).completeEpisodeCaptionUpload(
          widget.titleId,
          widget.seasonId!,
          widget.episodeId!,
          captionTrackId,
        )
      : repository.completeCaptionUpload(widget.titleId, captionTrackId);

  Future<void> _completeReplacement(
    AdminRepository repository,
    String captionTrackId,
  ) => widget.isEpisode
      ? _episodeRepository(repository).completeEpisodeCaptionReplacement(
          widget.titleId,
          widget.seasonId!,
          widget.episodeId!,
          captionTrackId,
        )
      : repository.completeCaptionReplacement(widget.titleId, captionTrackId);

  Future<void> _removeCaption(
    AdminRepository repository,
    String captionTrackId,
  ) => widget.isEpisode
      ? _episodeRepository(repository).removeEpisodeCaption(
          widget.titleId,
          widget.seasonId!,
          widget.episodeId!,
          captionTrackId,
        )
      : repository.removeCaption(widget.titleId, captionTrackId);

  @override
  Widget build(BuildContext context) => Container(
    key: widget.isEpisode
        ? ValueKey('admin-episode-captions-panel-${widget.episodeId}')
        : const ValueKey('admin-captions-panel'),
    padding: const EdgeInsets.all(18),
    decoration: BoxDecoration(
      color: context.tobyColors.layeredSurface,
      border: Border.all(color: context.tobyColors.outline),
      borderRadius: BorderRadius.circular(18),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                widget.isEpisode ? 'Episode subtitles' : 'Subtitles',
                style: Theme.of(
                  context,
                ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
              ),
            ),
            IconButton(
              key: const ValueKey('admin-captions-refresh'),
              tooltip: 'Refresh subtitle status',
              onPressed: _busy ? null : _reload,
              icon: const Icon(Icons.refresh_rounded),
            ),
          ],
        ),
        const SizedBox(height: 6),
        if (widget.isEpisode && widget.episodeLabel != null) ...[
          Text(
            widget.episodeLabel!,
            style: TextStyle(color: context.tobyColors.secondaryText),
          ),
          const SizedBox(height: 6),
        ],
        FutureBuilder<_CaptionPanelData>(
          future: _data,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const Padding(
                padding: EdgeInsets.only(top: 14),
                child: LinearProgressIndicator(),
              );
            }
            if (snapshot.hasError) {
              final error = snapshot.error;
              final ready =
                  error is _CaptionStatusUnavailable && error.mediaReady;
              return _CaptionPanelContent(
                statusMessage: ready
                    ? '${widget.isEpisode ? 'Episode' : 'Movie'} media is ready, but subtitle status is unavailable.'
                    : 'Subtitle status is unavailable.',
                tracks: const [],
                editable: widget.editable,
                mediaReady: false,
                busy: _busy,
                language: _language,
                selected: _selected,
                progress: _progress,
                error: _error,
                replacementTarget: _replacementTarget,
                onRetry: _reload,
                onLanguageChanged: _changeLanguage,
                onChoose: _choose,
                onUpload: _upload,
                onReplace: _replace,
                onRemove: _remove,
              );
            }
            final data = snapshot.data!;
            return _CaptionPanelContent(
              statusMessage: _statusMessage(data.media),
              tracks: data.tracks,
              editable: widget.editable,
              mediaReady: data.media?.state == AdminMediaIngestionState.ready,
              busy: _busy,
              language: _language,
              selected: _selected,
              progress: _progress,
              error: _error,
              replacementTarget: _replacementTarget,
              onRetry: _reload,
              onLanguageChanged: _changeLanguage,
              onChoose: _choose,
              onUpload: _upload,
              onReplace: _replace,
              onRemove: _remove,
            );
          },
        ),
      ],
    ),
  );

  void _changeLanguage(AdminCaptionLanguage? value) {
    if (value != null) setState(() => _language = value);
  }

  String _statusMessage(AdminMediaIngestionJob? media) {
    final subject = widget.isEpisode ? 'Episode media' : 'Movie media';
    switch (media?.state) {
      case AdminMediaIngestionState.ready:
        return 'Attach a real SRT or WebVTT track to this ${widget.isEpisode ? 'episode' : 'title'}’s current ready Mux asset.';
      case AdminMediaIngestionState.processing:
        return '$subject is processing in Mux. Subtitle controls unlock when it is ready.';
      case AdminMediaIngestionState.uploading:
      case AdminMediaIngestionState.created:
        return '$subject is still uploading. Subtitle controls unlock when processing finishes.';
      case AdminMediaIngestionState.failed:
        return '$subject failed processing. Retry or replace it before attaching subtitles.';
      case AdminMediaIngestionState.cancelled:
        return '${widget.isEpisode ? 'Episode' : 'Movie'} media ingestion was cancelled. Upload video before attaching subtitles.';
      case null:
        return 'Subtitles require READY ${widget.isEpisode ? 'episode' : 'movie'} media. Upload and wait for processing before attaching a track.';
    }
  }
}

class _CaptionPanelData {
  const _CaptionPanelData({required this.media, required this.tracks});

  final AdminMediaIngestionJob? media;
  final List<AdminCaptionTrack> tracks;
}

class _CaptionStatusUnavailable implements Exception {
  const _CaptionStatusUnavailable({required this.mediaReady});

  final bool mediaReady;
}

class _CaptionPanelContent extends StatelessWidget {
  const _CaptionPanelContent({
    required this.statusMessage,
    required this.tracks,
    required this.editable,
    required this.mediaReady,
    required this.busy,
    required this.language,
    required this.selected,
    required this.progress,
    required this.error,
    required this.replacementTarget,
    required this.onRetry,
    required this.onLanguageChanged,
    required this.onChoose,
    required this.onUpload,
    required this.onReplace,
    required this.onRemove,
  });

  final String statusMessage;
  final List<AdminCaptionTrack> tracks;
  final bool editable;
  final bool mediaReady;
  final bool busy;
  final AdminCaptionLanguage language;
  final PickedAdminCaption? selected;
  final double? progress;
  final String? error;
  final AdminCaptionTrack? replacementTarget;
  final VoidCallback onRetry;
  final ValueChanged<AdminCaptionLanguage?> onLanguageChanged;
  final VoidCallback onChoose;
  final VoidCallback onUpload;
  final ValueChanged<AdminCaptionTrack> onReplace;
  final ValueChanged<AdminCaptionTrack> onRemove;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        statusMessage,
        style: TextStyle(color: context.tobyColors.secondaryText),
      ),
      const SizedBox(height: 14),
      if (tracks.isEmpty)
        const Text('No subtitle tracks are attached.')
      else
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: tracks
              .map(
                (track) => Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Chip(
                        key: ValueKey('admin-caption-${track.id}'),
                        avatar: Icon(
                          track.displayedStatus == AdminCaptionStatus.ready
                              ? Icons.check_circle_rounded
                              : track.displayedStatus ==
                                    AdminCaptionStatus.errored
                              ? Icons.error_outline_rounded
                              : Icons.schedule_rounded,
                          size: 18,
                        ),
                        label: Text(
                          '${track.displayLabel} · ${track.displayedStatus.name}',
                        ),
                      ),
                      if (editable) ...[
                        OutlinedButton(
                          key: ValueKey('admin-caption-replace-${track.id}'),
                          onPressed:
                              busy ||
                                  (track.replacementStatus != null &&
                                      track.replacementStatus !=
                                          AdminCaptionStatus.errored)
                              ? null
                              : () => onReplace(track),
                          child: const Text('Replace subtitle'),
                        ),
                        TextButton(
                          key: ValueKey('admin-caption-remove-${track.id}'),
                          onPressed: busy ? null : () => onRemove(track),
                          child: const Text('Remove'),
                        ),
                      ],
                    ],
                  ),
                ),
              )
              .toList(growable: false),
        ),
      if (!mediaReady) ...[
        const SizedBox(height: 6),
        TextButton(
          onPressed: busy ? null : onRetry,
          child: const Text('Refresh status'),
        ),
      ],
      if (editable) ...[
        const SizedBox(height: 18),
        Wrap(
          spacing: 12,
          runSpacing: 10,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            SizedBox(
              width: 190,
              child: DropdownButtonFormField<AdminCaptionLanguage>(
                key: const ValueKey('admin-caption-language'),
                isExpanded: true,
                initialValue: language,
                onChanged: busy || !mediaReady || replacementTarget != null
                    ? null
                    : onLanguageChanged,
                items: AdminCaptionLanguage.values
                    .map(
                      (item) => DropdownMenuItem(
                        value: item,
                        child: Text(item.label),
                      ),
                    )
                    .toList(growable: false),
              ),
            ),
            OutlinedButton.icon(
              key: const ValueKey('admin-caption-choose'),
              onPressed: busy || !mediaReady ? null : onChoose,
              icon: const Icon(Icons.subtitles_outlined),
              label: Text(selected?.name ?? 'Choose SRT/VTT'),
            ),
            FilledButton.icon(
              key: const ValueKey('admin-caption-upload'),
              onPressed: busy || !mediaReady || selected == null
                  ? null
                  : onUpload,
              icon: const Icon(Icons.cloud_upload_outlined),
              label: Text(
                replacementTarget == null
                    ? 'Attach subtitle'
                    : 'Replace subtitle',
              ),
            ),
          ],
        ),
        if (replacementTarget != null) ...[
          const SizedBox(height: 8),
          Text(
            'Replacing ${replacementTarget!.displayLabel}. The current ready track remains active until Mux prepares the replacement.',
            style: TextStyle(color: context.tobyColors.secondaryText),
          ),
        ],
        if (progress != null) ...[
          const SizedBox(height: 10),
          LinearProgressIndicator(value: progress),
        ],
        if (error != null) ...[
          const SizedBox(height: 10),
          Text(error!, style: TextStyle(color: context.tobyColors.warning)),
        ],
      ],
    ],
  );
}
