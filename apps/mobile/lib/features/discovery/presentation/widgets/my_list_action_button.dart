import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../catalogue/domain/catalogue_models.dart';
import '../../application/discovery_controller.dart';

class MyListActionButton extends ConsumerWidget {
  const MyListActionButton({required this.title, super.key});

  final CatalogueTitle title;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final membership = ref.watch(myListMembershipProvider(title.id));
    final saved = membership.value;
    final loading = membership.isLoading;
    final failed = membership.hasError && saved == null;

    return OutlinedButton.icon(
      key: ValueKey('details-my-list-${title.id}'),
      style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(52)),
      onPressed: loading
          ? null
          : failed
          ? () => ref.invalidate(myListMembershipProvider(title.id))
          : () => _toggle(context, ref),
      icon: loading && saved == null
          ? const SizedBox.square(
              dimension: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : Icon(
              failed
                  ? Icons.refresh_rounded
                  : saved == true
                  ? Icons.bookmark_rounded
                  : Icons.bookmark_add_outlined,
            ),
      label: Text(
        failed
            ? 'Retry My List'
            : saved == true
            ? 'In My List'
            : loading
            ? 'Checking My List…'
            : 'Add to My List',
      ),
    );
  }

  Future<void> _toggle(BuildContext context, WidgetRef ref) async {
    try {
      await ref.read(myListMembershipProvider(title.id).notifier).toggle(title);
    } catch (_) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Couldn’t update My List. Try again.')),
      );
    }
  }
}
