import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_theme.dart';
import '../application/admin_controller.dart';
import '../data/admin_caption_upload.dart';
import '../domain/admin_models.dart';

class AdminCaptionsPanel extends ConsumerStatefulWidget {
  const AdminCaptionsPanel({
    required this.titleId,
    required this.editable,
    required this.mediaReady,
    super.key,
  });

  final String titleId;
  final bool editable;
  final bool mediaReady;

  @override
  ConsumerState<AdminCaptionsPanel> createState() => _AdminCaptionsPanelState();
}

class _AdminCaptionsPanelState extends ConsumerState<AdminCaptionsPanel> {
  late Future<List<AdminCaptionTrack>> _tracks;
  AdminCaptionLanguage _language = AdminCaptionLanguage.english;
  PickedAdminCaption? _selected;
  bool _busy = false;
  double? _progress;
  String? _error;

  @override
  void initState() {
    super.initState();
    _tracks = _load();
  }

  Future<List<AdminCaptionTrack>> _load() =>
      ref.read(adminRepositoryProvider).captions(widget.titleId);

  void _reload() => setState(() => _tracks = _load());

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
        _tracks = _load();
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Subtitle attached. Mux is preparing the track.'),
        ),
      );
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
        Text(
          widget.mediaReady
              ? 'Attach a real SRT or WebVTT track to this title’s current ready Mux asset.'
              : 'Subtitles require READY movie media. Upload and wait for movie processing before attaching a track.',
          style: TextStyle(color: context.tobyColors.secondaryText),
        ),
        const SizedBox(height: 14),
        FutureBuilder<List<AdminCaptionTrack>>(
          future: _tracks,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const LinearProgressIndicator();
            }
            if (snapshot.hasError) {
              return Row(
                children: [
                  const Expanded(
                    child: Text('Subtitle status is unavailable.'),
                  ),
                  TextButton(onPressed: _reload, child: const Text('Retry')),
                ],
              );
            }
            final tracks = snapshot.data ?? const [];
            if (tracks.isEmpty) {
              return const Text('No subtitle tracks are attached.');
            }
            return Wrap(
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
                      label: Text(
                        '${track.displayLabel} · ${track.status.name}',
                      ),
                    ),
                  )
                  .toList(growable: false),
            );
          },
        ),
        if (widget.editable) ...[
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
                  initialValue: _language,
                  onChanged: _busy || !widget.mediaReady
                      ? null
                      : (value) {
                          if (value != null) setState(() => _language = value);
                        },
                  items: AdminCaptionLanguage.values
                      .map(
                        (language) => DropdownMenuItem(
                          value: language,
                          child: Text(language.label),
                        ),
                      )
                      .toList(growable: false),
                ),
              ),
              OutlinedButton.icon(
                key: const ValueKey('admin-caption-choose'),
                onPressed: _busy || !widget.mediaReady ? null : _choose,
                icon: const Icon(Icons.subtitles_outlined),
                label: Text(_selected?.name ?? 'Choose SRT/VTT'),
              ),
              FilledButton.icon(
                key: const ValueKey('admin-caption-upload'),
                onPressed: _busy || !widget.mediaReady || _selected == null
                    ? null
                    : _upload,
                icon: const Icon(Icons.cloud_upload_outlined),
                label: const Text('Attach subtitle'),
              ),
            ],
          ),
          if (_progress != null) ...[
            const SizedBox(height: 10),
            LinearProgressIndicator(value: _progress),
          ],
          if (_error != null) ...[
            const SizedBox(height: 10),
            Text(_error!, style: TextStyle(color: context.tobyColors.warning)),
          ],
        ],
      ],
    ),
  );
}
