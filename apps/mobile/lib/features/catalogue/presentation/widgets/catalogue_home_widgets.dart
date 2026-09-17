import 'package:flutter/material.dart';

import '../../../../app/theme/app_theme.dart';
import '../../../../design_system/tokens/app_colors.dart';
import '../../../../design_system/tokens/app_radius.dart';
import '../../../../design_system/tokens/app_spacing.dart';
import '../../domain/catalogue_models.dart';
import 'catalogue_artwork.dart';

class TobyHomeBrand extends StatelessWidget {
  const TobyHomeBrand({super.key});

  @override
  Widget build(BuildContext context) => Semantics(
    image: true,
    label: 'TOBY TV',
    child: ExcludeSemantics(
      child: SizedBox.square(
        key: const ValueKey('toby-home-monogram'),
        dimension: 38,
        child: Image.asset(
          'assets/branding/toby_tv_monogram.png',
          alignment: Alignment.center,
          fit: BoxFit.contain,
          filterQuality: FilterQuality.medium,
        ),
      ),
    ),
  );
}

class CatalogueFeaturedHero extends StatelessWidget {
  const CatalogueFeaturedHero({
    required this.title,
    required this.onOpen,
    required this.onPlay,
    required this.onMyList,
    this.isInMyList = false,
    super.key,
  });

  final CatalogueTitle title;
  final VoidCallback onOpen;
  final VoidCallback onPlay;
  final VoidCallback onMyList;
  final bool isInMyList;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final height = (constraints.maxWidth * 1.38).clamp(420.0, 540.0);
      return Semantics(
        label: 'Featured: ${title.title}',
        child: Container(
          key: const ValueKey('catalogue-featured-hero'),
          height: height,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadius.large),
            border: Border.all(
              color: context.tobyColors.outline.withValues(alpha: 0.82),
            ),
            boxShadow: [
              BoxShadow(
                color: Theme.of(
                  context,
                ).colorScheme.shadow.withValues(alpha: 0.18),
                blurRadius: 20,
                offset: const Offset(0, 10),
              ),
            ],
          ),
          clipBehavior: Clip.antiAlias,
          child: Stack(
            fit: StackFit.expand,
            children: [
              CatalogueArtwork(
                reference: title.posterRef,
                expiresAt: title.posterArtworkExpiresAt,
                variant: CatalogueArtworkVariant.poster,
              ),
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Color(0x10000000),
                      Color(0x10000000),
                      Color(0xB8000000),
                      Color(0xF2000000),
                    ],
                    stops: [0, 0.48, 0.76, 1],
                  ),
                ),
              ),
              Positioned.fill(
                bottom: 66,
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    key: ValueKey('catalogue-feature-${title.slug}'),
                    onTap: onOpen,
                    splashColor: Colors.white12,
                  ),
                ),
              ),
              Positioned(
                left: 16,
                right: 16,
                bottom: 78,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 27,
                        height: 1,
                        fontWeight: FontWeight.w900,
                        letterSpacing: -0.5,
                        shadows: [Shadow(color: Colors.black, blurRadius: 12)],
                      ),
                    ),
                    const SizedBox(height: 7),
                    Text(
                      '${title.releaseYear}  •  ${title.maturityRating}',
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
              Positioned(
                left: 12,
                right: 12,
                bottom: 12,
                child: Row(
                  children: [
                    Expanded(
                      child: _HeroAction(
                        key: const ValueKey('catalogue-hero-play'),
                        label: 'Play',
                        icon: Icons.play_arrow_rounded,
                        background: Colors.white,
                        foreground: Colors.black,
                        onPressed: onPlay,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _HeroAction(
                        key: const ValueKey('catalogue-hero-my-list'),
                        label: isInMyList ? 'In My List' : 'My List',
                        icon: isInMyList
                            ? Icons.check_rounded
                            : Icons.add_rounded,
                        background: const Color(0xD02A2A2E),
                        foreground: Colors.white,
                        onPressed: onMyList,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}

class CatalogueHomeRail extends StatelessWidget {
  const CatalogueHomeRail({
    required this.title,
    required this.titles,
    required this.onSelected,
    required this.presentationIndex,
    this.onSeeAll,
    this.showProgress = false,
    super.key,
  });

  final String title;
  final List<CatalogueTitle> titles;
  final ValueChanged<CatalogueTitle> onSelected;
  final int presentationIndex;
  final VoidCallback? onSeeAll;
  final bool showProgress;

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final cardWidth = ((width - 52) / 3).clamp(88.0, 136.0);
    final cardHeight = cardWidth * 1.5;
    return Semantics(
      container: true,
      label: title,
      child: Column(
        key: ValueKey('catalogue-rail-$title'),
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.screenHorizontal,
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: Text(
                    title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                if (onSeeAll != null)
                  TextButton(
                    key: const ValueKey('catalogue-my-list-see-all'),
                    onPressed: onSeeAll,
                    style: TextButton.styleFrom(
                      foregroundColor: context.tobyColors.primaryText,
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.only(left: 12),
                      minimumSize: const Size(44, 44),
                    ),
                    child: const Text(
                      'See All',
                      style: TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ),
              ],
            ),
          ),
          if (titles.isNotEmpty) ...[
            const SizedBox(height: 8),
            SizedBox(
              height: cardHeight,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.screenHorizontal,
                ),
                itemCount: titles.length,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (context, index) => SizedBox(
                  width: cardWidth,
                  child: _CompactTitleCard(
                    title: titles[index],
                    cropIndex: presentationIndex + index,
                    showProgress: showProgress,
                    onTap: () => onSelected(titles[index]),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _HeroAction extends StatelessWidget {
  const _HeroAction({
    required this.label,
    required this.icon,
    required this.background,
    required this.foreground,
    required this.onPressed,
    super.key,
  });

  final String label;
  final IconData icon;
  final Color background;
  final Color foreground;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => FilledButton.icon(
    onPressed: onPressed,
    style: FilledButton.styleFrom(
      minimumSize: const Size.fromHeight(48),
      backgroundColor: background,
      foregroundColor: foreground,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.medium),
      ),
    ),
    icon: Icon(icon, size: 24),
    label: FittedBox(
      fit: BoxFit.scaleDown,
      child: Text(label, style: const TextStyle(fontWeight: FontWeight.w800)),
    ),
  );
}

class _CompactTitleCard extends StatelessWidget {
  const _CompactTitleCard({
    required this.title,
    required this.cropIndex,
    required this.showProgress,
    required this.onTap,
  });

  final CatalogueTitle title;
  final int cropIndex;
  final bool showProgress;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: '${title.title}, ${title.kind.label}',
    child: Material(
      color: context.tobyColors.layeredSurface,
      surfaceTintColor: Colors.transparent,
      borderRadius: BorderRadius.circular(8),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: ValueKey('catalogue-home-title-${title.slug}'),
        onTap: onTap,
        child: Stack(
          fit: StackFit.expand,
          alignment: Alignment.bottomLeft,
          children: [
            CatalogueArtwork(
              reference: title.posterRef,
              expiresAt: title.posterArtworkExpiresAt,
              variant: CatalogueArtworkVariant.poster,
              cropIndex: cropIndex,
            ),
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Colors.transparent, Color(0x24000000)],
                  stops: [0.68, 1],
                ),
              ),
            ),
            if (showProgress)
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: LinearProgressIndicator(
                  value: 0.42 + (title.slug.length % 4) * 0.1,
                  minHeight: 4,
                  color: AppColors.brandBlue,
                  backgroundColor: Colors.white30,
                ),
              ),
          ],
        ),
      ),
    ),
  );
}
