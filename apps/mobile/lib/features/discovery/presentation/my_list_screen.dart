import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../design_system/tokens/app_spacing.dart';
import '../../catalogue/presentation/widgets/catalogue_artwork.dart';
import '../application/discovery_controller.dart';
import '../domain/discovery_models.dart';
import 'discovery_navigation.dart';
import 'widgets/discovery_widgets.dart';

class MyListScreen extends ConsumerWidget {
  const MyListScreen({required this.onExplore, super.key});

  final VoidCallback onExplore;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final list = ref.watch(myListControllerProvider);
    return Material(
      key: const ValueKey('my-list-theme-surface'),
      color: Theme.of(context).scaffoldBackgroundColor,
      child: CatalogueArtworkRefreshScope(
        onRetry: () => ref.read(myListControllerProvider.notifier).retry(),
        child: SafeArea(
          bottom: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.screenHorizontal,
                  AppSpacing.large,
                  AppSpacing.screenHorizontal,
                  AppSpacing.medium,
                ),
                child: Text(
                  'My List',
                  style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
              Expanded(child: _body(context, ref, list)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _body(
    BuildContext context,
    WidgetRef ref,
    AsyncValue<PagedDiscoveryState<MyListItem>> list,
  ) => list.when(
    loading: () => const DiscoveryLoadingState(label: 'Loading My List'),
    error: (_, _) => DiscoveryMessageState(
      title: 'My List is offline',
      message: 'Your saved titles are safe. Check your connection and retry.',
      icon: Icons.cloud_off_rounded,
      actionLabel: 'Retry',
      onAction: () => ref.read(myListControllerProvider.notifier).retry(),
    ),
    data: (state) {
      if (state.items.isEmpty) {
        return DiscoveryMessageState(
          title: 'Save something for later',
          message: 'Add movies or series from Home and theyâ€™ll stay here.',
          icon: Icons.bookmark_add_outlined,
          actionLabel: 'Explore TOBY TV',
          onAction: onExplore,
        );
      }
      return LayoutBuilder(
        builder: (context, constraints) {
          final columns = constraints.maxWidth >= 700 ? 5 : 3;
          return GridView.builder(
            key: const ValueKey('my-list-grid'),
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.screenHorizontal,
              0,
              AppSpacing.screenHorizontal,
              110,
            ),
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: columns,
              crossAxisSpacing: 9,
              mainAxisSpacing: 12,
              childAspectRatio: 0.56,
            ),
            itemCount: state.items.length + (state.nextCursor == null ? 0 : 1),
            itemBuilder: (context, index) {
              if (index == state.items.length) {
                return Center(
                  child: TextButton(
                    onPressed: state.isLoadingMore
                        ? null
                        : () => ref
                              .read(myListControllerProvider.notifier)
                              .loadMore(),
                    child: Text(
                      state.isLoadingMore ? 'Loadingâ€¦' : 'More titles',
                    ),
                  ),
                );
              }
              final item = state.items[index];
              return DiscoveryTitleTile(
                title: item.title,
                onTap: () => openDiscoveryTitle(
                  context,
                  ref,
                  item.title,
                  showInitialMetadata: true,
                ),
                onRemove: () => _remove(context, ref, item),
              );
            },
          );
        },
      );
    },
  );

  Future<void> _remove(
    BuildContext context,
    WidgetRef ref,
    MyListItem item,
  ) async {
    try {
      await ref.read(myListControllerProvider.notifier).remove(item.title);
    } catch (_) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Couldn’t update My List. Try again.')),
      );
    }
  }
}
