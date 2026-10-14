import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_theme.dart';
import '../../auth/domain/auth_models.dart';
import '../application/admin_controller.dart';
import '../data/admin_caption_upload.dart';
import '../domain/admin_models.dart';

class AdminCaptionsPanel extends ConsumerStatefulWidget {
  const AdminCaptionsPanel({
    required this.titleId,
    required this.editable,
    super.key,
  });

  final String titleId;
  final bool editable;

  @override
  ConsumerState<AdminCaptionsPanel> createState() => _AdminCaptionsPanelState();
}

class _AdminCaptionsPanelState extends ConsumerState<AdminCaptionsPanel> {
  late Future<_CaptionPanelData> _data;
  AdminCaptionLanguage _language = AdminCaptionLanguage.english;
  PickedAdminCaption? _selected;
  bool _busy = false;
  double? _progress;
  String? _error;

  @override
  void initState() {
    super.initState();
    _data = _load();
  }

  Future<_CaptionPanelData> _load() async {
    final repository = ref.read(adminRepositoryProvider);
    final media = await repository.currentMediaIngestion(widget.titleId);
    if (media?.state != AdminMediaIngestionState.ready) {
      return _CaptionPanelData(media: media, tracks: const []);
    }
    try {
      return _CaptionPanelData(
        media: media,
        tracks: await repository.captions(widget.titleId),
      );
    } catch (_) {
      throw const _CaptionStatusUnavailable(mediaReady: true);
    }
  }

  void _reload() => setState(() => _data = _load());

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
    setState(() {
      _busy = true;
      _progress = 0;
      _error = null;
    });
    try {
      final repository = ref.read(adminRepositoryProvider);
      final session = await repository.createCaptionUploadSession(
        widget.titleId,
        _language,
        selected.name,
        selected.mimeType,
        selected.size,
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
      await repository.completeCaptionUpload(
        widget.titleId,
        session.captionTrack.id,
      );
      if (!mounted) return;
      setState(() {
        _selected = null;
        _progress = null;
        _data = _load();
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Subtitle attached. Mux is preparing the track.'),
        ),
      );
    } on AuthApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (_) {
      if (mounted) {
        setState(() {
          _error =
              'The subtitle could not be attached. Check the file, media status, and language.';
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Container(
    key: const ValueKey('admin-captions-panel'),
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
                'Subtitles',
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
              final ready = error is _CaptionStatusUnavailable && error.mediaReady;
              return _CaptionPanelContent(
                statusMessage: ready
                    ? 'Movie media is ready, but subtitle status is unavailable.'
                    : 'Subtitle status is unavailable.',
                tracks: const [],
                editable: widget.editable,
                mediaReady: false,
                busy: _busy,
                language: _language,
                selected: _selected,
                progress: _progress,
                error: _error,
                onRetry: _reload,
                onLanguageChanged: _changeLanguage,
                onChoose: _choose,
                onUpload: _upload,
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
              onRetry: _reload,
              onLanguageChanged: _changeLanguage,
              onChoose: _choose,
              onUpload: _upload,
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
    switch (media?.state) {
      case AdminMediaIngestionState.ready:
        return 'Attach a real SRT or WebVTT track to this title’s current ready Mux asset.';
      case AdminMediaIngestionState.processing:
        return 'Movie media is processing in Mux. Subtitle controls unlock when it is ready.';
      case AdminMediaIngestionState.uploading:
      case AdminMediaIngestionState.created:
        return 'Movie media is still uploading. Subtitle controls unlock when processing finishes.';
      case AdminMediaIngestionState.failed:
        return 'Movie media failed processing. Retry or replace it before attaching subtitles.';
      case AdminMediaIngestionState.cancelled:
        return 'Movie media ingestion was cancelled. Upload a movie before attaching subtitles.';
      case null:
        return 'Subtitles require READY movie media. Upload and wait for movie processing before attaching a track.';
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
    required this.onRetry,
    required this.onLanguageChanged,
    required this.onChoose,
    required this.onUpload,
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
  final VoidCallback onRetry;
  final ValueChanged<AdminCaptionLanguage?> onLanguageChanged;
  final VoidCallback onChoose;
  final VoidCallback onUpload;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(statusMessage, style: TextStyle(color: context.tobyColors.secondaryText)),
      const SizedBox(height: 14),
      if (tracks.isEmpty)
        const Text('No subtitle tracks are attached.')
      else
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: tracks
              .map(
                (track) => Chip(
                  key: ValueKey('admin-caption-${track.id}'),
                  avatar: Icon(
                    track.status == AdminCaptionStatus.ready
                        ? Icons.check_circle_rounded
                        : track.status == AdminCaptionStatus.errored
                        ? Icons.error_outline_rounded
                        : Icons.schedule_rounded,
                    size: 18,
                  ),
                  label: Text('${track.displayLabel} · ${track.status.name}'),
                ),
              )
              .toList(growable: false),
        ),
      if (!mediaReady) ...[
        const SizedBox(height: 6),
        TextButton(onPressed: busy ? null : onRetry, child: const Text('Refresh status')),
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
                onChanged: busy || !mediaReady ? null : onLanguageChanged,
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
              label: const Text('Attach subtitle'),
            ),
          ],
        ),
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
