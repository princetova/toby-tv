import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_theme.dart';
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
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'My List',
                      style: Theme.of(context).textTheme.headlineMedium
                          ?.copyWith(fontWeight: FontWeight.w900),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Your saved movies and series',
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: context.tobyColors.subduedText,
                      ),
                    ),
                  ],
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
    loading: () => const _MyListLoadingState(),
    error: (_, _) => DiscoveryMessageState(
      title: 'My List is offline',
      message: 'Your saved titles are safe. Check your connection and retry.',
      icon: Icons.cloud_off_rounded,
      actionLabel: 'Retry',
      onAction: () => ref.read(myListControllerProvider.notifier).retry(),
    ),
    data: (state) {
      if (state.items.isEmpty) {
        return _MyListEmptyState(onExplore: onExplore);
      }
      return LayoutBuilder(
        builder: (context, constraints) {
          final columns = switch (constraints.maxWidth) {
            >= 1180 => 6,
            >= 900 => 5,
            >= 620 => 4,
            _ => 3,
          };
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
                      state.isLoadingMore ? 'Loading…' : 'More titles',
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

class _MyListEmptyState extends StatelessWidget {
  const _MyListEmptyState({required this.onExplore});

  final VoidCallback onExplore;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(28, 18, 28, 112),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: constraints.maxHeight - 130),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 380),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(30),
                  gradient: RadialGradient(
                    center: const Alignment(0, -0.75),
                    radius: 1.25,
                    colors: [
                      Theme.of(context).colorScheme.primary.withValues(
                        alpha: dark ? 0.18 : 0.10,
                      ),
                      Colors.transparent,
                    ],
                  ),
                ),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(26, 42, 26, 38),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 82,
                        height: 82,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: context.tobyColors.layeredSurface.withValues(
                            alpha: 0.72,
                          ),
                          border: Border.all(
                            color: Theme.of(
                              context,
                            ).colorScheme.primary.withValues(alpha: 0.30),
                          ),
                        ),
                        child: Icon(
                          Icons.bookmark_add_outlined,
                          size: 38,
                          color: Theme.of(context).colorScheme.primary,
                        ),
                      ),
                      const SizedBox(height: 24),
                      Text(
                        'Your list is empty',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      const SizedBox(height: 9),
                      Text(
                        'Save movies and series to find them here.',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: context.tobyColors.subduedText,
                          height: 1.45,
                        ),
                      ),
                      const SizedBox(height: 24),
                      FilledButton.icon(
                        onPressed: onExplore,
                        icon: const Icon(Icons.explore_outlined),
                        label: const Text('Browse titles'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _MyListLoadingState extends StatelessWidget {
  const _MyListLoadingState();

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final columns = switch (constraints.maxWidth) {
        >= 1180 => 6,
        >= 900 => 5,
        >= 620 => 4,
        _ => 3,
      };
      return GridView.builder(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.screenHorizontal,
          0,
          AppSpacing.screenHorizontal,
          110,
        ),
        semanticChildCount: 0,
        itemCount: columns * 2,
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: columns,
          crossAxisSpacing: 9,
          mainAxisSpacing: 12,
          childAspectRatio: 0.56,
        ),
        itemBuilder: (_, _) => DecoratedBox(
          decoration: BoxDecoration(
            color: context.tobyColors.elevatedSurface,
            borderRadius: BorderRadius.circular(14),
          ),
        ),
      );
    },
  );
}
