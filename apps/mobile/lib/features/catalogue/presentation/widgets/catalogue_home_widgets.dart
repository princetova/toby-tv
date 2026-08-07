import 'package:flutter/material.dart';

import '../../../../design_system/tokens/app_colors.dart';
import '../../../../design_system/tokens/app_spacing.dart';
import '../../domain/catalogue_models.dart';
import 'abstract_catalogue_artwork.dart';

class TobyTvCompactMark extends StatelessWidget {
  const TobyTvCompactMark({super.key});

  @override
  Widget build(BuildContext context) => Semantics(
    image: true,
    label: 'TOBY TV',
    child: ExcludeSemantics(
      child: ShaderMask(
        shaderCallback: (bounds) => const LinearGradient(
          colors: [Color(0xFF39B8FF), Color(0xFF045DAB)],
        ).createShader(bounds),
        child: const Text(
          'TT',
          style: TextStyle(
            color: Colors.white,
            fontSize: 27,
            height: 1,
            fontStyle: FontStyle.italic,
            fontWeight: FontWeight.w900,
            letterSpacing: -5,
          ),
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
    super.key,
  });

  final CatalogueTitle title;
  final VoidCallback onOpen;
  final VoidCallback onPlay;
  final VoidCallback onMyList;

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Featured: ${title.title}',
    child: Container(
      key: const ValueKey('catalogue-featured-hero'),
      height: 255,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.white.withValues(alpha: 0.62)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        fit: StackFit.expand,
        children: [
          AbstractCatalogueArtwork(
            seed: title.backdropRef ?? title.slug,
            borderRadius: 17,
            icon: Icons.auto_awesome_rounded,
          ),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Colors.transparent, Color(0xE6000000)],
                stops: [0.25, 1],
              ),
            ),
          ),
          Positioned(
            left: 16,
            right: 16,
            bottom: 74,
            child: InkWell(
              key: ValueKey('catalogue-feature-${title.slug}'),
              onTap: onOpen,
              child: Text(
                title.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 23,
                  height: 1.05,
                  fontWeight: FontWeight.w900,
                  shadows: [Shadow(color: Colors.black, blurRadius: 6)],
                ),
              ),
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
                    label: 'My List',
                    icon: Icons.add_rounded,
                    background: const Color(0xB22A2A2A),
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
}

class CatalogueHomeRail extends StatelessWidget {
  const CatalogueHomeRail({
    required this.title,
    required this.titles,
    required this.onSelected,
    this.onSeeAll,
    this.showProgress = false,
    super.key,
  });

  final String title;
  final List<CatalogueTitle> titles;
  final ValueChanged<CatalogueTitle> onSelected;
  final VoidCallback? onSeeAll;
  final bool showProgress;

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final cardWidth = ((width - 64) / 3).clamp(92.0, 132.0);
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
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Text(
                    title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 16,
                      height: 1.18,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                if (onSeeAll != null)
                  TextButton(
                    key: const ValueKey('catalogue-my-list-see-all'),
                    onPressed: onSeeAll,
                    style: TextButton.styleFrom(
                      foregroundColor: Colors.white,
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.only(left: 12),
                    ),
                    child: const Text(
                      'See All',
                      style: TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 198,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.screenHorizontal,
              ),
              itemCount: titles.length,
              separatorBuilder: (_, _) => const SizedBox(width: 10),
              itemBuilder: (context, index) => SizedBox(
                width: cardWidth,
                child: _CompactTitleCard(
                  title: titles[index],
                  showProgress: showProgress,
                  onTap: () => onSelected(titles[index]),
                ),
              ),
            ),
          ),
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
      minimumSize: const Size.fromHeight(49),
      backgroundColor: background,
      foregroundColor: foreground,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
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
    required this.showProgress,
    required this.onTap,
  });

  final CatalogueTitle title;
  final bool showProgress;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: '${title.title}, ${title.kind.label}',
    child: InkWell(
      key: ValueKey('catalogue-home-title-${title.slug}'),
      borderRadius: BorderRadius.circular(9),
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Stack(
              alignment: Alignment.bottomLeft,
              children: [
                SizedBox.expand(
                  child: AbstractCatalogueArtwork(
                    seed: title.posterRef ?? title.slug,
                    borderRadius: 8,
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
          const SizedBox(height: 7),
          Text(
            title.title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 13,
              height: 1.15,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    ),
  );
}
