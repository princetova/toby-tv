import 'package:flutter/material.dart';

import '../../../app/theme/app_theme.dart';
import 'catalogue_home_selector.dart';

Future<CatalogueHomeCategory?> showCatalogueCategories(
  BuildContext context, {
  required CatalogueHomeCategory selected,
}) => Navigator.of(context).push<CatalogueHomeCategory>(
  PageRouteBuilder(
    opaque: true,
    barrierColor: context.tobyColors.scrim,
    transitionDuration: const Duration(milliseconds: 140),
    reverseTransitionDuration: const Duration(milliseconds: 100),
    pageBuilder: (_, animation, _) => FadeTransition(
      opacity: animation,
      child: CatalogueCategoriesOverlay(selected: selected),
    ),
  ),
);

class CatalogueCategoriesOverlay extends StatefulWidget {
  const CatalogueCategoriesOverlay({required this.selected, super.key});

  final CatalogueHomeCategory selected;

  @override
  State<CatalogueCategoriesOverlay> createState() =>
      _CatalogueCategoriesOverlayState();
}

class _CatalogueCategoriesOverlayState
    extends State<CatalogueCategoriesOverlay> {
  late final ScrollController _scrollController;

  @override
  void initState() {
    super.initState();
    _scrollController = ScrollController(initialScrollOffset: 0);
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      key: const ValueKey('catalogue-categories-overlay'),
      backgroundColor: dark
          ? const Color(0xFF03060A)
          : context.tobyColors.pageBackground,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 14, 12, 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Browse',
                          style: Theme.of(context).textTheme.headlineMedium
                              ?.copyWith(fontWeight: FontWeight.w900),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Choose where you want to explore.',
                          style: Theme.of(context).textTheme.bodyMedium
                              ?.copyWith(color: context.tobyColors.subduedText),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    key: const ValueKey('catalogue-categories-close'),
                    tooltip: 'Close categories',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
            ),
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final singleColumn =
                      constraints.maxWidth < 330 ||
                      MediaQuery.textScalerOf(context).scale(1) > 1.35;
                  return GridView.builder(
                    key: const ValueKey('catalogue-category-list'),
                    controller: _scrollController,
                    primary: false,
                    padding: const EdgeInsets.fromLTRB(20, 14, 20, 28),
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: singleColumn ? 1 : 2,
                      crossAxisSpacing: 10,
                      mainAxisSpacing: 10,
                      mainAxisExtent: 68,
                    ),
                    itemCount: CatalogueHomeCategory.values.length,
                    itemBuilder: (context, index) {
                      final category = CatalogueHomeCategory.values[index];
                      final isSelected = category == widget.selected;
                      return Semantics(
                        selected: isSelected,
                        button: true,
                        child: Material(
                          color: isSelected
                              ? context.tobyColors.selectedSurface
                              : context.tobyColors.layeredSurface.withValues(
                                  alpha: dark ? 0.44 : 0.72,
                                ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                            side: BorderSide(
                              color: isSelected
                                  ? Theme.of(context).colorScheme.primary
                                  : context.tobyColors.subtleBorder.withValues(
                                      alpha: 0.52,
                                    ),
                            ),
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: InkWell(
                            key: ValueKey(
                              'catalogue-category-${category.name}',
                            ),
                            onTap: () => Navigator.of(context).pop(category),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 13,
                              ),
                              child: Row(
                                children: [
                                  Icon(
                                    _categoryIcon(category),
                                    size: 21,
                                    color: isSelected
                                        ? Theme.of(context).colorScheme.primary
                                        : context.tobyColors.secondaryText,
                                  ),
                                  const SizedBox(width: 11),
                                  Expanded(
                                    child: Text(
                                      category.label,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleSmall
                                          ?.copyWith(
                                            fontWeight: isSelected
                                                ? FontWeight.w800
                                                : FontWeight.w600,
                                          ),
                                    ),
                                  ),
                                  if (isSelected)
                                    Icon(
                                      Icons.check_rounded,
                                      size: 18,
                                      color: Theme.of(
                                        context,
                                      ).colorScheme.primary,
                                    ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

IconData _categoryIcon(CatalogueHomeCategory category) => switch (category) {
  CatalogueHomeCategory.home => Icons.home_outlined,
  CatalogueHomeCategory.myList => Icons.bookmark_border_rounded,
  CatalogueHomeCategory.availableForDownload => Icons.download_outlined,
  CatalogueHomeCategory.action => Icons.local_fire_department_outlined,
  CatalogueHomeCategory.anime => Icons.animation_outlined,
  CatalogueHomeCategory.astrology => Icons.auto_awesome_outlined,
  CatalogueHomeCategory.bookAdaptations => Icons.menu_book_outlined,
  CatalogueHomeCategory.comedies => Icons.sentiment_very_satisfied_outlined,
  CatalogueHomeCategory.crime => Icons.fingerprint_rounded,
  CatalogueHomeCategory.horror => Icons.nightlight_outlined,
  CatalogueHomeCategory.kidsAndFamily => Icons.family_restroom_outlined,
  CatalogueHomeCategory.moods => Icons.theater_comedy_outlined,
  CatalogueHomeCategory.musicAndMusicals => Icons.music_note_rounded,
  CatalogueHomeCategory.reality => Icons.visibility_outlined,
  CatalogueHomeCategory.romance => Icons.favorite_border_rounded,
  CatalogueHomeCategory.scienceFiction => Icons.rocket_launch_outlined,
  CatalogueHomeCategory.sports => Icons.sports_basketball_outlined,
  CatalogueHomeCategory.thrillers => Icons.bolt_outlined,
};
