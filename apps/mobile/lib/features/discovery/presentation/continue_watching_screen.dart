import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../design_system/tokens/app_spacing.dart';
import '../../../design_system/components/surfaces/toby_presentation.dart';
import '../../catalogue/presentation/widgets/catalogue_artwork.dart';
import '../application/discovery_controller.dart';
import '../domain/discovery_models.dart';
import 'discovery_navigation.dart';
import 'widgets/discovery_widgets.dart';

class ContinueWatchingScreen extends ConsumerWidget {
  const ContinueWatchingScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final progress = ref.watch(continueWatchingControllerProvider);
    return TobyPresentation(
      builder: (context) {
        return Scaffold(
          appBar: AppBar(
            title: const Text(
              'Continue Watching',
              style: TextStyle(fontWeight: FontWeight.w900),
            ),
          ),
          body: CatalogueArtworkRefreshScope(
            onRetry: () =>
                ref.read(continueWatchingControllerProvider.notifier).retry(),
            child: progress.when(
              loading: () =>
                  const DiscoveryLoadingState(label: 'Loading your progress'),
              error: (_, _) => DiscoveryMessageState(
                title: 'Progress is offline',
                message: 'Check your connection and try again.',
                icon: Icons.cloud_off_rounded,
                actionLabel: 'Retry',
                onAction: () => ref
                    .read(continueWatchingControllerProvider.notifier)
                    .retry(),
              ),
              data: (state) => _content(context, ref, state),
            ),
          ),
        );
      },
    );
  }

  Widget _content(
    BuildContext context,
    WidgetRef ref,
    PagedDiscoveryState<ContinueWatchingItem> state,
  ) {
    if (state.items.isEmpty) {
      return const DiscoveryMessageState(
        title: 'Nothing waiting to resume',
        message: 'Watch more than 30 seconds and your title will appear here.',
        icon: Icons.play_circle_outline_rounded,
      );
    }
    return ListView.separated(
      key: const ValueKey('continue-watching-list'),
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.screenHorizontal,
        AppSpacing.small,
        AppSpacing.screenHorizontal,
        AppSpacing.large,
      ),
      itemCount: state.items.length + (state.nextCursor == null ? 0 : 1),
      separatorBuilder: (_, _) => const SizedBox(height: 12),
      itemBuilder: (context, index) {
        if (index == state.items.length) {
          return Center(
            child: TextButton(
              onPressed: state.isLoadingMore
                  ? null
                  : () => ref
                        .read(continueWatchingControllerProvider.notifier)
                        .loadMore(),
              child: Text(state.isLoadingMore ? 'Loading…' : 'More progress'),
            ),
          );
        }
        final item = state.items[index];
        return SizedBox(
          height: 154,
          child: DiscoveryTitleTile(
            title: item.title,
            progress: item.fraction,
            detail: _detail(item),
            wide: true,
            onTap: () => playDiscoveryTitle(
              context,
              ref,
              item.title,
              initialProgress: item,
            ),
            onRemove: () => _confirmRemove(context, ref, item),
          ),
        );
      },
    );
  }

  String? _detail(ContinueWatchingItem item) {
    final episode = item.episode;
    if (episode == null) return null;
    return 'S${episode.seasonNumber} E${episode.episodeNumber} · ${episode.title}';
  }

  Future<void> _confirmRemove(
    BuildContext context,
    WidgetRef ref,
    ContinueWatchingItem item,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Remove viewing progress?'),
        content: Text('${item.title.title} will start from the beginning.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      try {
        await ref
            .read(continueWatchingControllerProvider.notifier)
            .remove(item.id);
      } catch (_) {
        if (!context.mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text("Couldn't remove this title. Try again."),
          ),
        );
      }
    }
  }
}
