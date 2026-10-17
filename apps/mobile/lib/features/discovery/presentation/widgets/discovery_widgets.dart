import 'package:flutter/material.dart';

import '../../../../app/theme/app_theme.dart';
import '../../../../design_system/tokens/app_spacing.dart';
import '../../../catalogue/domain/catalogue_models.dart';
import '../../../catalogue/presentation/widgets/catalogue_artwork.dart';
import '../../domain/discovery_models.dart';

class DiscoveryTitleTile extends StatelessWidget {
  const DiscoveryTitleTile({
    required this.title,
    required this.onTap,
    this.onRemove,
    this.progress,
    this.detail,
    this.wide = false,
    super.key,
  });

  final CatalogueTitle title;
  final VoidCallback onTap;
  final VoidCallback? onRemove;
  final double? progress;
  final String? detail;
  final bool wide;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: '${title.title}, ${title.kind.label}',
    child: Material(
      color: context.tobyColors.layeredSurface,
      borderRadius: BorderRadius.circular(9),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: ValueKey('discovery-title-${title.slug}'),
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  CatalogueArtwork(
                    reference: wide ? title.backdropRef : title.posterRef,
                    expiresAt: wide
                        ? title.backdropArtworkExpiresAt
                        : title.posterArtworkExpiresAt,
                    variant: wide
                        ? CatalogueArtworkVariant.backdrop
                        : CatalogueArtworkVariant.poster,
                  ),
                  if (onRemove != null)
                    Positioned(
                      right: 4,
                      top: 4,
                      child: IconButton.filledTonal(
                        key: ValueKey('remove-${title.id}'),
                        tooltip: 'Remove ${title.title}',
                        onPressed: onRemove,
                        icon: const Icon(Icons.close_rounded, size: 18),
                        style: IconButton.styleFrom(
                          backgroundColor: const Color(0xCC09090B),
                          foregroundColor: Colors.white,
                          minimumSize: const Size(38, 38),
                        ),
                      ),
                    ),
                  if (progress != null)
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      child: LinearProgressIndicator(
                        value: progress!.clamp(0, 1),
                        minHeight: 4,
                        color: Theme.of(context).colorScheme.primary,
                        backgroundColor: Colors.white30,
                      ),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 7, 8, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onSurface,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    detail ?? '${title.releaseYear}  •  ${title.kind.label}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: context.tobyColors.subduedText,
                      fontSize: 11,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class ContinueWatchingRail extends StatelessWidget {
  const ContinueWatchingRail({
    required this.items,
    required this.onSelected,
    required this.onSeeAll,
    super.key,
  });

  final List<ContinueWatchingItem> items;
  final ValueChanged<ContinueWatchingItem> onSelected;
  final VoidCallback onSeeAll;

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final cardWidth = ((width - 44) / 2.25).clamp(145.0, 210.0);
    return Column(
      key: const ValueKey('continue-watching-rail'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        DiscoverySectionHeader(title: 'Continue Watching', onSeeAll: onSeeAll),
        const SizedBox(height: 8),
        SizedBox(
          height: cardWidth * 0.8,
          child: ListView.separated(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.screenHorizontal,
            ),
            scrollDirection: Axis.horizontal,
            itemCount: items.length,
            separatorBuilder: (_, _) => const SizedBox(width: 9),
            itemBuilder: (context, index) => SizedBox(
              width: cardWidth,
              child: DiscoveryTitleTile(
                title: items[index].title,
                progress: items[index].fraction,
                detail: _continueWatchingDetail(items[index]),
                wide: true,
                onTap: () => onSelected(items[index]),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

String? _continueWatchingDetail(ContinueWatchingItem item) {
  final episode = item.episode;
  if (episode == null) return null;
  return 'S${episode.seasonNumber} E${episode.episodeNumber} · ${episode.title}';
}

class DiscoverySectionHeader extends StatelessWidget {
  const DiscoverySectionHeader({required this.title, this.onSeeAll, super.key});

  final String title;
  final VoidCallback? onSeeAll;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(
      horizontal: AppSpacing.screenHorizontal,
    ),
    child: Row(
      children: [
        Expanded(
          child: Text(
            title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: context.tobyColors.primaryText,
              fontSize: 17,
              fontWeight: FontWeight.w900,
            ),
          ),
        ),
        if (onSeeAll != null)
          TextButton(
            onPressed: onSeeAll,
            child: Text(
              'See All',
              style: TextStyle(
                color: context.tobyColors.primaryText,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
      ],
    ),
  );
}

class DiscoveryLoadingState extends StatelessWidget {
  const DiscoveryLoadingState({this.label = 'Loading TOBY TV', super.key});

  final String label;

  @override
  Widget build(BuildContext context) => SafeArea(
    child: ListView(
      padding: const EdgeInsets.all(AppSpacing.screenHorizontal),
      children: [
        Text(label, style: const TextStyle(fontWeight: FontWeight.w800)),
        const SizedBox(height: 24),
        for (var index = 0; index < 3; index++) ...[
          Container(
            height: index == 0 ? 320 : 130,
            decoration: BoxDecoration(
              color: context.tobyColors.elevatedSurface,
              borderRadius: BorderRadius.circular(12),
            ),
          ),
          const SizedBox(height: 18),
        ],
        LinearProgressIndicator(
          color: Theme.of(context).colorScheme.primary,
          backgroundColor: context.tobyColors.subtleBorder,
        ),
      ],
    ),
  );
}

class DiscoveryMessageState extends StatelessWidget {
  const DiscoveryMessageState({
    required this.title,
    required this.message,
    required this.icon,
    this.actionLabel,
    this.onAction,
    super.key,
  });

  final String title;
  final String message;
  final IconData icon;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) => Center(
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpacing.large),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 390),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: Theme.of(context).colorScheme.primary, size: 56),
            const SizedBox(height: AppSpacing.medium),
            Text(
              title,
              style: Theme.of(
                context,
              ).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w900),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: AppSpacing.small),
            Text(
              message,
              style: TextStyle(color: context.tobyColors.subduedText),
              textAlign: TextAlign.center,
            ),
            if (onAction != null && actionLabel != null) ...[
              const SizedBox(height: AppSpacing.large),
              FilledButton(onPressed: onAction, child: Text(actionLabel!)),
            ],
          ],
        ),
      ),
    ),
  );
}
