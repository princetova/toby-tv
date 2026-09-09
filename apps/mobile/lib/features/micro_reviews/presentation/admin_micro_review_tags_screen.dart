import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/domain/auth_models.dart';
import '../application/micro_review_controller.dart';
import '../domain/micro_review_models.dart';

class AdminMicroReviewTagsScreen extends ConsumerStatefulWidget {
  const AdminMicroReviewTagsScreen({super.key});

  @override
  ConsumerState<AdminMicroReviewTagsScreen> createState() =>
      _AdminMicroReviewTagsScreenState();
}

class _AdminMicroReviewTagsScreenState
    extends ConsumerState<AdminMicroReviewTagsScreen> {
  late Future<List<MicroReviewTag>> _tags;

  @override
  void initState() {
    super.initState();
    _tags = ref.read(microReviewRepositoryProvider).adminTags();
  }

  void _reload() => setState(() {
    _tags = ref.read(microReviewRepositoryProvider).adminTags();
  });

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Micro-Review Tags'),
      actions: [
        IconButton(
          tooltip: 'Create tag',
          onPressed: () => _edit(),
          icon: const Icon(Icons.add),
        ),
      ],
    ),
    body: FutureBuilder<List<MicroReviewTag>>(
      future: _tags,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('Micro-review tags could not be loaded.'),
                TextButton(onPressed: _reload, child: const Text('Retry')),
              ],
            ),
          );
        }
        final tags = snapshot.data ?? const [];
        return ListView.separated(
          padding: const EdgeInsets.all(16),
          itemCount: tags.length,
          separatorBuilder: (_, _) => const Divider(height: 1),
          itemBuilder: (context, index) {
            final tag = tags[index];
            return ListTile(
              key: ValueKey('admin-micro-review-tag-${tag.id}'),
              leading: Text(tag.emoji, style: const TextStyle(fontSize: 26)),
              title: Text(tag.label),
              subtitle: Text(
                'Order ${tag.displayOrder} • ${tag.enabled ? 'Enabled' : 'Disabled'}',
              ),
              trailing: const Icon(Icons.edit_outlined),
              onTap: () => _edit(tag),
            );
          },
        );
      },
    ),
  );

  Future<void> _edit([MicroReviewTag? tag]) async {
    final emoji = TextEditingController(text: tag?.emoji);
    final label = TextEditingController(text: tag?.label);
    final order = TextEditingController(text: '${tag?.displayOrder ?? 0}');
    var enabled = tag?.enabled ?? true;
    var busy = false;
    String? error;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(tag == null ? 'Create tag' : 'Edit tag'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: emoji,
                  decoration: const InputDecoration(labelText: 'Emoji'),
                ),
                TextField(
                  controller: label,
                  decoration: const InputDecoration(labelText: 'Label'),
                ),
                TextField(
                  controller: order,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Display order'),
                ),
                if (tag != null)
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Enabled'),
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
              onPressed: busy
                  ? null
                  : () async {
                      final parsedOrder = int.tryParse(order.text.trim());
                      if (emoji.text.trim().isEmpty ||
                          label.text.trim().isEmpty ||
                          parsedOrder == null) {
                        setDialogState(() => error = 'Complete all fields.');
                        return;
                      }
                      setDialogState(() {
                        busy = true;
                        error = null;
                      });
                      try {
                        final repository = ref.read(
                          microReviewRepositoryProvider,
                        );
                        if (tag == null) {
                          await repository.createTag(
                            emoji: emoji.text.trim(),
                            label: label.text.trim(),
                            displayOrder: parsedOrder,
                          );
                        } else {
                          await repository.updateTag(
                            tag.id,
                            emoji: emoji.text.trim(),
                            label: label.text.trim(),
                            displayOrder: parsedOrder,
                            enabled: enabled,
                          );
                        }
                        if (!dialogContext.mounted) return;
                        Navigator.of(dialogContext).pop();
                        _reload();
                      } catch (caught) {
                        if (!dialogContext.mounted) return;
                        setDialogState(() {
                          busy = false;
                          error = caught is AuthApiException
                              ? caught.message
                              : 'The tag could not be saved.';
                        });
                      }
                    },
              child: busy
                  ? const SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Save'),
            ),
          ],
        ),
      ),
    );
    emoji.dispose();
    label.dispose();
    order.dispose();
  }
}
