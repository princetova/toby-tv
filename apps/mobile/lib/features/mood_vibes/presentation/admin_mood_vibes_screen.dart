import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../design_system/components/surfaces/toby_presentation.dart';

import '../../auth/domain/auth_models.dart';
import '../application/mood_vibe_controller.dart';
import '../domain/mood_vibe_models.dart';

class AdminMoodVibesScreen extends ConsumerStatefulWidget {
  const AdminMoodVibesScreen({super.key});

  @override
  ConsumerState<AdminMoodVibesScreen> createState() =>
      _AdminMoodVibesScreenState();
}

class _AdminMoodVibesScreenState extends ConsumerState<AdminMoodVibesScreen> {
  late Future<List<MoodVibe>> _vibes;

  @override
  void initState() {
    super.initState();
    _vibes = _load();
  }

  Future<List<MoodVibe>> _load() =>
      ref.read(moodVibeRepositoryProvider).adminVocabulary();

  void _reload() => setState(() {
    _vibes = _load();
  });

  @override
  Widget build(BuildContext context) => TobyPresentation(
    builder: (context) => Scaffold(
      appBar: AppBar(
        title: const Text('Mood & Vibes'),
        actions: [
          IconButton(
            key: const ValueKey('admin-create-mood-vibe'),
            tooltip: 'Create vibe',
            onPressed: () => _edit(context),
            icon: const Icon(Icons.add),
          ),
        ],
      ),
      body: FutureBuilder<List<MoodVibe>>(
        future: _vibes,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('Mood & Vibes could not be loaded.'),
                  TextButton(onPressed: _reload, child: const Text('Retry')),
                ],
              ),
            );
          }
          final vibes = snapshot.data ?? const [];
          if (vibes.isEmpty) {
            return const Center(child: Text('No Mood & Vibe definitions yet.'));
          }
          return ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: vibes.length,
            separatorBuilder: (_, _) => const Divider(height: 1),
            itemBuilder: (context, index) {
              final vibe = vibes[index];
              return ListTile(
                key: ValueKey('admin-mood-vibe-${vibe.id}'),
                leading: Text(vibe.emoji, style: const TextStyle(fontSize: 26)),
                title: Text(vibe.label),
                subtitle: Text(
                  [
                    if (vibe.description?.isNotEmpty ?? false)
                      vibe.description!,
                    'Order ${vibe.displayOrder} • ${vibe.enabled ? 'Enabled' : 'Disabled'}',
                  ].join('\n'),
                ),
                isThreeLine: vibe.description?.isNotEmpty ?? false,
                trailing: const Icon(Icons.edit_outlined),
                onTap: () => _edit(context, vibe),
              );
            },
          );
        },
      ),
    ),
  );

  Future<void> _edit(BuildContext presentationContext, [MoodVibe? vibe]) async {
    final emoji = TextEditingController(text: vibe?.emoji);
    final label = TextEditingController(text: vibe?.label);
    final description = TextEditingController(text: vibe?.description);
    final order = TextEditingController(text: '${vibe?.displayOrder ?? 0}');
    var enabled = vibe?.enabled ?? true;
    var busy = false;
    var changed = false;
    String? error;
    await showDialog<void>(
      context: presentationContext,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(vibe == null ? 'Create vibe' : 'Edit vibe'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  key: const ValueKey('mood-vibe-emoji'),
                  controller: emoji,
                  decoration: const InputDecoration(labelText: 'Emoji'),
                ),
                TextField(
                  key: const ValueKey('mood-vibe-label'),
                  controller: label,
                  decoration: const InputDecoration(labelText: 'Label'),
                ),
                TextField(
                  key: const ValueKey('mood-vibe-description'),
                  controller: description,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'Short description (optional)',
                  ),
                ),
                TextField(
                  key: const ValueKey('mood-vibe-order'),
                  controller: order,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Display order'),
                ),
                if (vibe != null)
                  SwitchListTile(
                    key: const ValueKey('mood-vibe-enabled'),
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Enabled'),
                    subtitle: const Text(
                      'Disabled vibes stay attached historically but cannot be newly assigned.',
                    ),
                    value: enabled,
                    onChanged: busy
                        ? null
                        : (value) => setDialogState(() => enabled = value),
                  ),
                if (error != null)
                  Text(
                    error!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: busy ? null : () => Navigator.of(dialogContext).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton(
              key: const ValueKey('save-mood-vibe'),
              onPressed: busy
                  ? null
                  : () async {
                      final parsedOrder = int.tryParse(order.text.trim());
                      if (emoji.text.trim().isEmpty ||
                          label.text.trim().isEmpty ||
                          parsedOrder == null) {
                        setDialogState(
                          () => error = 'Complete the required fields.',
                        );
                        return;
                      }
                      setDialogState(() {
                        busy = true;
                        error = null;
                      });
                      try {
                        final repository = ref.read(moodVibeRepositoryProvider);
                        if (vibe == null) {
                          await repository.create(
                            emoji: emoji.text.trim(),
                            label: label.text.trim(),
                            description: description.text.trim(),
                            displayOrder: parsedOrder,
                          );
                        } else {
                          await repository.update(
                            vibe.id,
                            emoji: emoji.text.trim(),
                            label: label.text.trim(),
                            description: description.text.trim(),
                            enabled: enabled,
                            displayOrder: parsedOrder,
                          );
                        }
                        if (dialogContext.mounted) {
                          changed = true;
                          Navigator.of(dialogContext).pop();
                        }
                      } on AuthApiException catch (failure) {
                        setDialogState(() {
                          busy = false;
                          error = failure.message;
                        });
                      } catch (_) {
                        setDialogState(() {
                          busy = false;
                          error =
                              'The Mood & Vibe definition could not be saved.';
                        });
                      }
                    },
              child: Text(vibe == null ? 'Create' : 'Save'),
            ),
          ],
        ),
      ),
    );
    await WidgetsBinding.instance.endOfFrame;
    emoji.dispose();
    label.dispose();
    description.dispose();
    order.dispose();
    if (mounted && changed) _reload();
  }
}
