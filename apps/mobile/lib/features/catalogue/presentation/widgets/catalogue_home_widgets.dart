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
          'assets/branding/toby_tv_monogram2.png',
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
      final isWide = constraints.maxWidth >= 680;
      final height = isWide
          ? (constraints.maxWidth * 0.46).clamp(390.0, 520.0)
          : (constraints.maxWidth * 1.03).clamp(400.0, 500.0);
      final artworkReference = title.backdropRef ?? title.posterRef;
      final artworkExpiry = title.backdropRef != null
          ? title.backdropArtworkExpiresAt
          : title.posterArtworkExpiresAt;
      return Semantics(
        label: 'Featured: ${title.title}',
        child: Container(
          key: const ValueKey('catalogue-featured-hero'),
          height: height,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadius.hero),
          ),
          clipBehavior: Clip.antiAlias,
          child: Stack(
            fit: StackFit.expand,
            children: [
              CatalogueArtwork(
                reference: artworkReference,
                expiresAt: artworkExpiry,
                variant: CatalogueArtworkVariant.backdrop,
              ),
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: isWide ? Alignment.centerLeft : Alignment.topCenter,
                    end: isWide
                        ? Alignment.centerRight
                        : Alignment.bottomCenter,
                    colors: isWide
                        ? const [
                            Color(0xF205070B),
                            Color(0xC905070B),
                            Color(0x2405070B),
                            Color(0x1005070B),
                          ]
                        : const [
                            Color(0x1005070B),
                            Color(0x2005070B),
                            Color(0xC905070B),
                            Color(0xF205070B),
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
                left: isWide ? 32 : 20,
                right: isWide ? constraints.maxWidth * 0.48 : 20,
                bottom: isWide ? 36 : 82,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 500),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        title.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.displaySmall
                            ?.copyWith(
                              color: Colors.white,
                              height: 0.96,
                              shadows: const [
                                Shadow(
                                  color: Color(0xB3000000),
                                  blurRadius: 18,
                                ),
                              ],
                            ),
                      ),
                      const SizedBox(height: AppSpacing.small),
                      Text(
                        '${title.releaseYear}  •  ${title.maturityRating}${title.runtimeMinutes == null ? '' : '  •  ${title.runtimeMinutes} min'}',
                        style: Theme.of(context).textTheme.labelMedium
                            ?.copyWith(color: const Color(0xDDF6F8FC)),
                      ),
                      const SizedBox(height: AppSpacing.small),
                      Text(
                        title.synopsis,
                        maxLines: isWide ? 3 : 2,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: const Color(0xD6F6F8FC),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Positioned(
                left: isWide ? 32 : 16,
                right: isWide ? null : 16,
                bottom: 16,
                child: SizedBox(
                  width: isWide ? 360 : null,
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
                      const SizedBox(width: AppSpacing.small),
                      Expanded(
                        child: _HeroAction(
                          key: const ValueKey('catalogue-hero-details'),
                          label: 'Details',
                          icon: Icons.info_outline_rounded,
                          background: const Color(0xB6121A27),
                          foreground: Colors.white,
                          onPressed: onOpen,
                        ),
                      ),
                      const SizedBox(width: AppSpacing.small),
                      IconButton(
                        key: const ValueKey('catalogue-hero-my-list'),
                        tooltip: isInMyList
                            ? 'Remove ${title.title} from My List'
                            : 'Add ${title.title} to My List',
                        onPressed: onMyList,
                        style: IconButton.styleFrom(
                          minimumSize: const Size(48, 48),
                          backgroundColor: const Color(0xB6121A27),
                          foregroundColor: Colors.white,
                        ),
                        icon: Icon(
                          isInMyList
                              ? Icons.bookmark_rounded
                              : Icons.bookmark_add_outlined,
                        ),
                      ),
                    ],
                  ),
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
    final isDesktop = width >= 960;
    final horizontalPadding = isDesktop
        ? AppSpacing.desktopHorizontal
        : AppSpacing.screenHorizontal;
    final cardWidth = isDesktop
        ? ((width - horizontalPadding * 2 - AppSpacing.compact * 5) / 6).clamp(
            142.0,
            192.0,
          )
        : ((width - horizontalPadding * 2 - AppSpacing.small * 2) / 3).clamp(
            104.0,
            144.0,
          );
    final cardHeight = cardWidth * 1.5;
    return Semantics(
      container: true,
      label: title,
      child: Column(
        key: ValueKey('catalogue-rail-$title'),
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: EdgeInsets.symmetric(
              horizontal: isDesktop
                  ? AppSpacing.desktopHorizontal
                  : AppSpacing.screenHorizontal,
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
                padding: EdgeInsets.symmetric(
                  horizontal: isDesktop
                      ? AppSpacing.desktopHorizontal
                      : AppSpacing.screenHorizontal,
                ),
                itemCount: titles.length,
                separatorBuilder: (_, _) =>
                    const SizedBox(width: AppSpacing.compact),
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

class _CompactTitleCard extends StatefulWidget {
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
  State<_CompactTitleCard> createState() => _CompactTitleCardState();
}

class _CompactTitleCardState extends State<_CompactTitleCard> {
  var _isActive = false;

  void _setActive(bool value) {
    if (_isActive == value) return;
    setState(() => _isActive = value);
  }

  @override
  Widget build(BuildContext context) {
    final motionDisabled = MediaQuery.of(context).disableAnimations;
    return Semantics(
      button: true,
      label: '${widget.title.title}, ${widget.title.kind.label}',
      child: MouseRegion(
        onEnter: (_) => _setActive(true),
        onExit: (_) => _setActive(false),
        child: FocusableActionDetector(
          onShowFocusHighlight: _setActive,
          child: AnimatedScale(
            duration: motionDisabled
                ? Duration.zero
                : const Duration(milliseconds: 160),
            curve: Curves.easeOutCubic,
            scale: _isActive ? 1.025 : 1,
            child: Material(
              color: context.tobyColors.layeredSurface,
              surfaceTintColor: Colors.transparent,
              borderRadius: BorderRadius.circular(AppRadius.medium),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                key: ValueKey('catalogue-home-title-${widget.title.slug}'),
                onTap: widget.onTap,
                child: Stack(
                  fit: StackFit.expand,
                  alignment: Alignment.bottomLeft,
                  children: [
                    CatalogueArtwork(
                      reference: widget.title.posterRef,
                      expiresAt: widget.title.posterArtworkExpiresAt,
                      variant: CatalogueArtworkVariant.poster,
                      cropIndex: widget.cropIndex,
                    ),
                    const DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            Color(0x00000000),
                            Color(0x1705070B),
                            Color(0xD905070B),
                          ],
                          stops: [0.52, 0.68, 1],
                        ),
                      ),
                    ),
                    Positioned(
                      left: 8,
                      right: 8,
                      bottom: widget.showProgress ? 10 : 8,
                      child: Text(
                        widget.title.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.labelLarge?.copyWith(
                          color: Colors.white,
                          height: 1.08,
                          shadows: const [
                            Shadow(color: Color(0xCC000000), blurRadius: 8),
                          ],
                        ),
                      ),
                    ),
                    if (widget.showProgress)
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: 0,
                        child: LinearProgressIndicator(
                          value: 0.42 + (widget.title.slug.length % 4) * 0.1,
                          minHeight: 3,
                          color: AppColors.brandBlue,
                          backgroundColor: Colors.white30,
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
