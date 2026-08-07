import 'package:flutter/material.dart';

import 'catalogue_home_selector.dart';

Future<CatalogueHomeCategory?> showCatalogueCategories(
  BuildContext context, {
  required CatalogueHomeCategory selected,
}) => Navigator.of(context).push<CatalogueHomeCategory>(
  MaterialPageRoute(
    fullscreenDialog: true,
    builder: (_) => CatalogueCategoriesOverlay(selected: selected),
  ),
);

class CatalogueCategoriesOverlay extends StatelessWidget {
  const CatalogueCategoriesOverlay({required this.selected, super.key});

  final CatalogueHomeCategory selected;

  @override
  Widget build(BuildContext context) => Scaffold(
    key: const ValueKey('catalogue-categories-overlay'),
    backgroundColor: Colors.black,
    body: SafeArea(
      child: Stack(
        alignment: Alignment.bottomCenter,
        children: [
          ListView.separated(
            key: const ValueKey('catalogue-category-list'),
            padding: const EdgeInsets.fromLTRB(24, 54, 24, 126),
            itemCount: CatalogueHomeCategory.values.length,
            separatorBuilder: (_, _) => const SizedBox(height: 39),
            itemBuilder: (context, index) {
              final category = CatalogueHomeCategory.values[index];
              final isSelected = category == selected;
              return Center(
                child: Semantics(
                  selected: isSelected,
                  button: true,
                  child: TextButton(
                    key: ValueKey('catalogue-category-${category.name}'),
                    onPressed: () => Navigator.of(context).pop(category),
                    style: TextButton.styleFrom(
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 22,
                        vertical: 8,
                      ),
                      textStyle: TextStyle(
                        fontSize: 19,
                        fontWeight: isSelected
                            ? FontWeight.w800
                            : FontWeight.w400,
                      ),
                    ),
                    child: Text(category.label, textAlign: TextAlign.center),
                  ),
                ),
              );
            },
          ),
          Padding(
            padding: const EdgeInsets.only(bottom: 22),
            child: Semantics(
              button: true,
              label: 'Close categories',
              child: Material(
                color: Colors.white,
                shape: const CircleBorder(),
                elevation: 8,
                child: InkWell(
                  key: const ValueKey('catalogue-categories-close'),
                  customBorder: const CircleBorder(),
                  onTap: () => Navigator.of(context).pop(),
                  child: const SizedBox.square(
                    dimension: 70,
                    child: Icon(
                      Icons.close_rounded,
                      color: Colors.black,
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
  );
}
