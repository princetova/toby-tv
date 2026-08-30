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
  Widget build(BuildContext context) => Scaffold(
    key: const ValueKey('catalogue-categories-overlay'),
    backgroundColor: context.tobyColors.pageBackground,
    body: ColoredBox(
      color: context.tobyColors.pageBackground,
      child: SafeArea(
        child: Stack(
          alignment: Alignment.bottomCenter,
          children: [
            Padding(
              padding: const EdgeInsets.only(bottom: 104),
              child: ListView.builder(
                key: const ValueKey('catalogue-category-list'),
                controller: _scrollController,
                primary: false,
                padding: const EdgeInsets.fromLTRB(24, 22, 24, 24),
                itemCount: CatalogueHomeCategory.values.length,
                itemBuilder: (context, index) {
                  final category = CatalogueHomeCategory.values[index];
                  final isSelected = category == widget.selected;
                  return Center(
                    child: Semantics(
                      selected: isSelected,
                      button: true,
                      child: TextButton(
                        key: ValueKey('catalogue-category-${category.name}'),
                        onPressed: () => Navigator.of(context).pop(category),
                        style: TextButton.styleFrom(
                          minimumSize: const Size(88, 64),
                          foregroundColor: isSelected
                              ? Theme.of(context).colorScheme.primary
                              : context.tobyColors.primaryText,
                          backgroundColor: isSelected
                              ? context.tobyColors.selectedSurface
                              : Colors.transparent,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 20,
                            vertical: 14,
                          ),
                          textStyle: TextStyle(
                            fontSize: 18,
                            height: 1.15,
                            fontWeight: isSelected
                                ? FontWeight.w800
                                : FontWeight.w400,
                          ),
                        ),
                        child: Text(
                          category.label,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(bottom: 18),
              child: Semantics(
                button: true,
                label: 'Close categories',
                child: Material(
                  color: context.tobyColors.layeredSurface,
                  shape: const CircleBorder(),
                  surfaceTintColor: Colors.transparent,
                  elevation: 0,
                  child: InkWell(
                    key: const ValueKey('catalogue-categories-close'),
                    customBorder: const CircleBorder(),
                    onTap: () => Navigator.of(context).pop(),
                    child: SizedBox.square(
                      dimension: 70,
                      child: Icon(
                        Icons.close_rounded,
                        color: context.tobyColors.primaryText,
                        size: 43,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
