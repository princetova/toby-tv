import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_theme.dart';
import '../../auth/domain/auth_models.dart';
import '../../catalogue/presentation/widgets/catalogue_artwork.dart';
import '../application/admin_controller.dart';
import '../data/admin_artwork_upload.dart';
import '../domain/admin_models.dart';

class AdminArtworkPanel extends ConsumerStatefulWidget {
  const AdminArtworkPanel({
    required this.title,
    required this.editable,
    required this.onChanged,
    super.key,
  });

  final AdminTitleDetail title;
  final bool editable;
  final VoidCallback onChanged;

  @override
  ConsumerState<AdminArtworkPanel> createState() => _AdminArtworkPanelState();
}

class _AdminArtworkPanelState extends ConsumerState<AdminArtworkPanel> {
  final Map<AdminArtworkType, PickedAdminArtwork?> _selected = {};
  // The completion response is the server-verified public reference. Keep it
  // long enough to bridge the title-detail refetch below; otherwise this panel
  // would continue rendering the old immutable title snapshot after success.
  final Map<AdminArtworkType, AdminCatalogueArtwork> _completedArtwork = {};
  final Map<AdminArtworkType, double> _progress = {};
  final Map<AdminArtworkType, int> _retryAttempts = {};
  final Set<AdminArtworkType> _busy = {};
  final Set<AdminArtworkType> _removedArtwork = {};
  final Map<AdminArtworkType, String> _errors = {};

  @override
  void didUpdateWidget(covariant AdminArtworkPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.title.id != widget.title.id) {
      _selected.clear();
      _completedArtwork.clear();
      _progress.clear();
      _retryAttempts.clear();
      _busy.clear();
      _removedArtwork.clear();
      _errors.clear();
      return;
    }
    for (final type in AdminArtworkType.values) {
      final serverArtwork = widget.title.artworkFor(type);
      final completed = _completedArtwork[type];
      if (completed != null &&
          serverArtwork?.id == completed.id &&
          serverArtwork?.version == completed.version) {
        _completedArtwork.remove(type);
      }
      if (_removedArtwork.contains(type) && serverArtwork == null) {
        _removedArtwork.remove(type);
      }
    }
  }

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(18),
    decoration: BoxDecoration(
      color: context.tobyColors.layeredSurface,
      borderRadius: BorderRadius.circular(12),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Artwork',
          style: Theme.of(
            context,
          ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 6),
        Text(
          'Custom artwork takes priority over the protected Mux thumbnail. Removing it restores the generated or branded fallback.',
          style: TextStyle(color: context.tobyColors.secondaryText),
        ),
        const SizedBox(height: 18),
        LayoutBuilder(
          builder: (context, constraints) {
            final cards = AdminArtworkType.values
                .map(
                  (type) => SizedBox(
                    width: constraints.maxWidth >= 760
                        ? (constraints.maxWidth - 16) / 2
                        : constraints.maxWidth,
                    child: _artworkCard(type),
                  ),
                )
                .toList(growable: false);
            return Wrap(spacing: 16, runSpacing: 16, children: cards);
          },
        ),
      ],
    ),
  );

  Widget _artworkCard(AdminArtworkType type) {
    final existing = _removedArtwork.contains(type)
        ? null
        : _completedArtwork[type] ?? widget.title.artworkFor(type);
    final selected = _selected[type];
    final busy = _busy.contains(type);
    final progress = _progress[type];
    final error = _errors[type];
    final description = type == AdminArtworkType.poster
        ? 'Used on cards, categories, Search and My List.'
        : 'Used on Home hero, details and featured surfaces.';
    final recommendation = type == AdminArtworkType.poster
        ? 'Recommended: 2:3, around 1000×1500.'
        : 'Recommended: 16:9, around 1920×1080.';

    return Semantics(
      container: true,
      label: '${type.label} artwork management',
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: context.tobyColors.elevatedSurface,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                type.label.toUpperCase(),
                style: Theme.of(
                  context,
                ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 12),
              Center(
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: type == AdminArtworkType.poster ? 180 : 430,
                  ),
                  child: AspectRatio(
                    aspectRatio: type.aspectRatio,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: _preview(type, selected?.bytes, existing),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Text(description),
              const SizedBox(height: 4),
              Text(
                recommendation,
                style: TextStyle(color: context.tobyColors.secondaryText),
              ),
              if (selected != null) ...[
                const SizedBox(height: 8),
                Text(
                  '${selected.name} • ${_fileSize(selected.size)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ] else if (existing != null) ...[
                const SizedBox(height: 8),
                Text(
                  '${existing.width}×${existing.height} • ${_fileSize(existing.fileSizeBytes)}',
                ),
              ],
              if (progress != null) ...[
                const SizedBox(height: 10),
                LinearProgressIndicator(value: progress),
                const SizedBox(height: 4),
                Text('Uploading ${(progress * 100).round()}%'),
              ],
              if (_retryAttempts[type] case final retryAttempt?) ...[
                const SizedBox(height: 4),
                Text(
                  'Upload interrupted. Retrying (attempt $retryAttempt of $artworkUploadMaxAttempts)…',
                  key: ValueKey('artwork-retrying-${type.name}'),
                  style: TextStyle(color: context.tobyColors.secondaryText),
                ),
              ],
              if (error != null) ...[
                const SizedBox(height: 10),
                Text(
                  error,
                  key: ValueKey('artwork-error-${type.name}'),
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ],
              if (widget.editable) ...[
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    OutlinedButton.icon(
                      key: ValueKey('choose-${type.name}'),
                      onPressed: busy ? null : () => _choose(type),
                      icon: const Icon(Icons.image_outlined),
                      label: Text(
                        existing == null && selected == null
                            ? 'Choose ${type.name}'
                            : 'Replace ${type.name}',
                      ),
                    ),
                    if (selected != null)
                      FilledButton.icon(
                        key: ValueKey('upload-${type.name}'),
                        onPressed: busy ? null : () => _upload(type, selected),
                        icon: const Icon(Icons.cloud_upload_outlined),
                        label: Text(error == null ? 'Upload' : 'Retry upload'),
                      ),
                    if (existing != null && selected == null)
                      TextButton.icon(
                        key: ValueKey('remove-${type.name}'),
                        onPressed: busy ? null : () => _remove(type),
                        icon: const Icon(Icons.delete_outline),
                        label: const Text('Remove custom'),
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _preview(
    AdminArtworkType type,
    Uint8List? bytes,
    AdminCatalogueArtwork? existing,
  ) {
    if (bytes != null) {
      return Image.memory(
        bytes,
        key: ValueKey('local-preview-${type.name}'),
        fit: BoxFit.cover,
        cacheWidth: type == AdminArtworkType.poster ? 720 : 1280,
        cacheHeight: type == AdminArtworkType.poster ? 1080 : 720,
        errorBuilder: (_, _, _) => _fallback(type),
      );
    }
    return CatalogueArtwork(
      reference: existing?.publicRef,
      variant: type == AdminArtworkType.poster
          ? CatalogueArtworkVariant.poster
          : CatalogueArtworkVariant.backdrop,
      fallback: _fallback(type),
    );
  }

  Widget _fallback(AdminArtworkType type) => ColoredBox(
    color: context.tobyColors.layeredSurface,
    child: Center(
      child: Icon(
        type == AdminArtworkType.poster
            ? Icons.movie_outlined
            : Icons.landscape_outlined,
        size: 42,
        color: context.tobyColors.secondaryText,
      ),
    ),
  );

  Future<void> _choose(AdminArtworkType type) async {
    PickedAdminArtwork? picked;
    try {
      picked = await ref.read(adminArtworkPickerProvider).pickArtwork();
    } on AdminArtworkUploadFailure catch (error, stackTrace) {
      _reportUploadFailure(error.diagnosticCode, stackTrace);
      if (mounted) {
        setState(() {
          _errors[type] = _uploadFailureMessage(error.diagnosticCode);
        });
      }
      return;
    }
    if (picked == null || !mounted) return;
    setState(() {
      _selected[type] = picked;
      _errors.remove(type);
      _progress.remove(type);
      _retryAttempts.remove(type);
    });
  }

  Future<void> _upload(
    AdminArtworkType type,
    PickedAdminArtwork artwork,
  ) async {
    if (_busy.contains(type)) return;
    setState(() {
      _busy.add(type);
      _errors.remove(type);
      _progress[type] = 0;
    });

    try {
      final repository = ref.read(adminRepositoryProvider);

      final session = await uploadArtworkWithRetry(
        artwork: artwork,
        createSession: () => repository.createArtworkUploadSession(
          widget.title.id,
          type,
          artwork.mimeType,
          artwork.size,
        ),
        uploadClient: ref.read(adminArtworkUploadClientProvider),
        onProgress: (value) {
          if (mounted) setState(() => _progress[type] = value);
        },
        onRetry: (attempt) {
          if (kDebugMode) {
            debugPrint(
              'Admin artwork upload retry [${type.name}] attempt $attempt',
            );
          }
          if (mounted) {
            setState(() {
              _retryAttempts[type] = attempt;
              _progress[type] = 0;
            });
          }
        },
      );

      final completedArtwork = await repository.completeArtworkUpload(
        widget.title.id,
        type,
        session.storageKey,
      );

      // Do not make visible artwork depend solely on a second request. The
      // response was generated after the object was inspected and persisted,
      // so its versioned publicRef is safe to render immediately.
      if (mounted) {
        setState(() {
          _removedArtwork.remove(type);
          _completedArtwork[type] = completedArtwork;
        });
      }
    } on AdminArtworkUploadFailure catch (error, stackTrace) {
      _reportUploadFailure(error.diagnosticCode, stackTrace);
      if (mounted) {
        setState(() {
          _errors[type] = _uploadFailureMessage(error.diagnosticCode);
          _progress.remove(type);
          _retryAttempts.remove(type);
        });
      }
      return;
    } on AuthApiException catch (error, stackTrace) {
      _reportUploadFailure(
        'api-${error.code}${error.statusCode == null ? '' : '-${error.statusCode}'}',
        stackTrace,
      );
      if (mounted) {
        setState(() {
          _errors[type] = _apiFailureMessage(error.code);
          _progress.remove(type);
          _retryAttempts.remove(type);
        });
      }
      return;
    } catch (_, stackTrace) {
      _reportUploadFailure('unexpected', stackTrace);
      if (mounted) {
        setState(() {
          _errors[type] =
              'The artwork could not be uploaded. Check the file and try again.';
          _progress.remove(type);
          _retryAttempts.remove(type);
        });
      }
      return;
    } finally {
      if (mounted) {
        setState(() => _busy.remove(type));
      }
    }

    if (!mounted) return;

    setState(() {
      _selected.remove(type);
      _progress.remove(type);
      _retryAttempts.remove(type);
      _errors.remove(type);
    });

    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text('${type.label} artwork is ready.')));

    widget.onChanged();
  }

  void _reportUploadFailure(String code, StackTrace stackTrace) {
    if (!kDebugMode) return;
    // Keep diagnostics useful without ever emitting an upload URL, storage
    // key, headers, file bytes, or provider response text.
    debugPrint('Admin artwork upload failed [$code]');
    debugPrintStack(stackTrace: stackTrace, maxFrames: 4);
  }

  String _uploadFailureMessage(String code) => switch (code) {
    'network-or-cors' =>
      'Artwork upload was interrupted by the network. Try again.',
    'timed-out' => 'Artwork upload timed out. Try the upload again.',
    'file-too-large' => 'Choose an image smaller than 10 MB.',
    'invalid-file' => 'Choose a valid JPG, PNG, or WebP image.',
    _ when code.startsWith('storage-http-') =>
      'Artwork storage rejected the upload. Check the file and try again.',
    _ => 'The artwork could not be uploaded. Check the file and try again.',
  };

  String _apiFailureMessage(String code) => switch (code) {
    'ARTWORK_STORAGE_UNAVAILABLE' =>
      'Artwork storage is not configured yet. Contact an administrator.',
    'ARTWORK_UPLOAD_NOT_FOUND' =>
      'Artwork storage could not confirm the upload. Try again.',
    'ARTWORK_UPLOAD_EXPIRED' =>
      'This artwork upload expired. Choose the image and try again.',
    'ARTWORK_UPLOAD_SUPERSEDED' =>
      'A newer artwork selection replaced this upload. Choose the latest image and try again.',
    'INVALID_ARTWORK_FILE' =>
      'The uploaded file is not a supported image. Choose a JPG, PNG, or WebP file.',
    _ => 'The artwork could not be uploaded. Check the file and try again.',
  };

  Future<void> _remove(AdminArtworkType type) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('Remove custom ${type.name}?'),
        content: const Text(
          'TOBY TV will return to the protected generated artwork or branded fallback. The remote object is retained for safe cleanup later.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _busy.add(type));
    try {
      await ref
          .read(adminRepositoryProvider)
          .removeArtwork(widget.title.id, type);
      if (mounted) {
        setState(() {
          _completedArtwork.remove(type);
          _removedArtwork.add(type);
          _errors.remove(type);
        });
      }
      widget.onChanged();
    } catch (_) {
      if (mounted) {
        setState(() {
          _errors[type] = 'The custom artwork could not be removed.';
        });
      }
    } finally {
      if (mounted) setState(() => _busy.remove(type));
    }
  }

  String _fileSize(int bytes) {
    if (bytes >= 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    }
    return '${(bytes / 1024).toStringAsFixed(0)} KB';
  }
}
