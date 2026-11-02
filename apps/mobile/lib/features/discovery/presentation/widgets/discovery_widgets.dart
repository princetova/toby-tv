import 'package:flutter/material.dart';

import '../../../../app/theme/app_theme.dart';
import '../../../../design_system/tokens/app_radius.dart';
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
      borderRadius: BorderRadius.circular(AppRadius.medium),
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
              padding: const EdgeInsets.fromLTRB(10, 9, 10, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onSurface,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    detail ?? '${title.releaseYear}  •  ${title.kind.label}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: context.tobyColors.subduedText,
                      fontSize: 12,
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
    final cardWidth = width >= 960
        ? ((width - AppSpacing.desktopHorizontal * 2 - AppSpacing.compact * 3) /
                  4)
              .clamp(210.0, 280.0)
        : ((width - AppSpacing.screenHorizontal * 2 - AppSpacing.small) / 2)
              .clamp(164.0, 224.0);
    final horizontalPadding = width >= 960
        ? AppSpacing.desktopHorizontal
        : AppSpacing.screenHorizontal;
    return Column(
      key: const ValueKey('continue-watching-rail'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        DiscoverySectionHeader(title: 'Continue Watching', onSeeAll: onSeeAll),
        const SizedBox(height: AppSpacing.small),
        SizedBox(
          height: cardWidth * 0.8,
          child: ListView.separated(
            padding: EdgeInsets.symmetric(horizontal: horizontalPadding),
            scrollDirection: Axis.horizontal,
            itemCount: items.length,
            separatorBuilder: (_, _) =>
                const SizedBox(width: AppSpacing.compact),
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
            style: Theme.of(context).textTheme.titleLarge?.copyWith(
              color: context.tobyColors.primaryText,
            ),
          ),
        ),
        if (onSeeAll != null)
          TextButton(
            onPressed: onSeeAll,
            child: Text(
              'See All',
              style: TextStyle(
                color: Theme.of(context).colorScheme.primary,
                fontWeight: FontWeight.w700,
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
    child: LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth >= 680;
        final heroHeight = isWide ? 390.0 : 420.0;
        final railCardWidth = isWide ? 160.0 : 112.0;
        return ListView(
          padding: EdgeInsets.fromLTRB(
            isWide ? AppSpacing.desktopHorizontal : AppSpacing.screenHorizontal,
            AppSpacing.medium,
            isWide ? AppSpacing.desktopHorizontal : AppSpacing.screenHorizontal,
            AppSpacing.xxxLarge,
          ),
          children: [
            Text(label, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: AppSpacing.large),
            _DiscoverySkeleton(height: heroHeight, radius: AppRadius.hero),
            const SizedBox(height: AppSpacing.extraLarge),
            _DiscoverySkeleton(height: 20, radius: AppRadius.small, width: 148),
            const SizedBox(height: AppSpacing.compact),
            SizedBox(
              height: railCardWidth * 1.5,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: isWide ? 6 : 3,
                separatorBuilder: (_, _) =>
                    const SizedBox(width: AppSpacing.compact),
                itemBuilder: (_, _) => _DiscoverySkeleton(
                  width: railCardWidth,
                  height: railCardWidth * 1.5,
                  radius: AppRadius.medium,
                ),
              ),
            ),
          ],
        );
      },
    ),
  );
}

class _DiscoverySkeleton extends StatelessWidget {
  const _DiscoverySkeleton({
    required this.height,
    required this.radius,
    this.width,
  });

  final double height;
  final double radius;
  final double? width;

  @override
  Widget build(BuildContext context) => Container(
    width: width,
    height: height,
    decoration: BoxDecoration(
      color: context.tobyColors.elevatedSurface,
      borderRadius: BorderRadius.circular(radius),
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          context.tobyColors.elevatedSurface,
          context.tobyColors.layeredSurface,
        ],
      ),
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
