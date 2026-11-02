import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/domain/auth_models.dart';
import '../application/mood_vibe_controller.dart';
import '../domain/mood_vibe_models.dart';

class AdminTitleMoodVibesPanel extends ConsumerStatefulWidget {
  const AdminTitleMoodVibesPanel({
    required this.titleId,
    this.onChanged,
    super.key,
  });

  final String titleId;
  final VoidCallback? onChanged;

  @override
  ConsumerState<AdminTitleMoodVibesPanel> createState() =>
      _AdminTitleMoodVibesPanelState();
}

class _AdminTitleMoodVibesPanelState
    extends ConsumerState<AdminTitleMoodVibesPanel> {
  late Future<AdminTitleMoodVibes> _data;
  Set<String>? _selection;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _data = _load();
  }

  @override
  void didUpdateWidget(covariant AdminTitleMoodVibesPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.titleId != widget.titleId) {
      _selection = null;
      _data = _load();
    }
  }

  Future<AdminTitleMoodVibes> _load() =>
      ref.read(moodVibeRepositoryProvider).title(widget.titleId);

  void _reload() => setState(() {
    _selection = null;
    _data = _load();
  });

  @override
  Widget build(BuildContext context) => Card(
    key: const ValueKey('admin-title-mood-vibes-panel'),
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: FutureBuilder<AdminTitleMoodVibes>(
        future: _data,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError || snapshot.data == null) {
            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Mood & Vibe assignments could not be loaded.'),
                TextButton(onPressed: _reload, child: const Text('Retry')),
              ],
            );
          }
          final value = snapshot.data!;
          final selected = _selection ??= {...value.selectedVibeIds};
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Mood & Vibes',
                style: Theme.of(
                  context,
                ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 4),
              const Text(
                'Select from the global discovery vocabulary. Genres and ambient color are unchanged.',
              ),
              const SizedBox(height: 12),
              if (value.vocabulary.isEmpty)
                const Text(
                  'Create a Mood & Vibe definition before assigning one.',
                )
              else
                ...value.vocabulary.map((vibe) {
                  final checked = selected.contains(vibe.id);
                  final canToggle = vibe.enabled || checked;
                  return CheckboxListTile(
                    key: ValueKey('title-mood-vibe-${vibe.id}'),
                    contentPadding: EdgeInsets.zero,
                    value: checked,
                    onChanged: _saving || !canToggle
                        ? null
                        : (enabled) => setState(() {
                            if (enabled ?? false) {
                              selected.add(vibe.id);
                            } else {
                              selected.remove(vibe.id);
                            }
                          }),
                    title: Text('${vibe.emoji} ${vibe.label}'),
                    subtitle: Text(
                      [
                        if (vibe.description?.isNotEmpty ?? false)
                          vibe.description!,
                        if (!vibe.enabled)
                          checked
                              ? 'Disabled • retained historical assignment'
                              : 'Disabled',
                      ].join('\n'),
                    ),
                  );
                }),
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerRight,
                child: FilledButton.icon(
                  key: const ValueKey('save-title-mood-vibes'),
                  onPressed: _saving ? null : () => _save(value, selected),
                  icon: _saving
                      ? const SizedBox.square(
                          dimension: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.save_outlined),
                  label: const Text('Save vibes'),
                ),
              ),
            ],
          );
        },
      ),
    ),
  );

  Future<void> _save(AdminTitleMoodVibes current, Set<String> selected) async {
    if (_saving || setEquals(current.selectedVibeIds, selected)) return;
    setState(() => _saving = true);
    try {
      final next = await ref.read(moodVibeRepositoryProvider).replaceTitle(
        widget.titleId,
        {...selected},
      );
      if (!mounted) return;
      setState(() {
        _selection = {...next.selectedVibeIds};
        _data = Future.value(next);
      });
      widget.onChanged?.call();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Mood & Vibe assignments saved.')),
      );
    } on AuthApiException catch (failure) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(failure.message)));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Mood & Vibe assignments could not be saved.'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }
}
