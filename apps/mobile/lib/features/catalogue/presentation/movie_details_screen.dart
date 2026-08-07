import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../design_system/components/buttons/toby_primary_button.dart';
import '../application/catalogue_controller.dart';
import 'widgets/catalogue_detail_layout.dart';
import 'widgets/catalogue_states.dart';

class MovieDetailsScreen extends ConsumerWidget {
  const MovieDetailsScreen({required this.slug, super.key});
  final String slug;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final movie = ref.watch(movieDetailsProvider(slug));
    return Scaffold(
      backgroundColor: Colors.black,
      body: movie.when(
        loading: () => const CatalogueLoadingState(detail: true),
        error: (_, _) => CatalogueErrorState(
          onRetry: () => ref.invalidate(movieDetailsProvider(slug)),
        ),
        data: (value) => CatalogueDetailLayout(
          title: value,
          action: TobyPrimaryButton(
            label: 'Play',
            fullWidth: true,
            onPressed: () => ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('Playback is coming in a later milestone.'),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
