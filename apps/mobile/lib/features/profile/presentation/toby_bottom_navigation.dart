import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../../app/theme/app_theme.dart';
import '../../../design_system/tokens/app_radius.dart';
import '../../../design_system/tokens/app_spacing.dart';
import '../../catalogue/presentation/widgets/catalogue_home_widgets.dart';

class TobyDesktopNavigation extends StatelessWidget {
  const TobyDesktopNavigation({
    required this.currentIndex,
    required this.onSelected,
    required this.onBrowseMovies,
    required this.onBrowseSeries,
    super.key,
  });

  final int currentIndex;
  final ValueChanged<int> onSelected;
  final VoidCallback onBrowseMovies;
  final VoidCallback onBrowseSeries;

  @override
  Widget build(BuildContext context) => SafeArea(
    bottom: false,
    child: Material(
      color: context.tobyColors.glassSurface,
      child: Container(
        height: 68,
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(
              color: context.tobyColors.subtleBorder.withValues(alpha: 0.5),
            ),
          ),
        ),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1280),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.desktopHorizontal,
              ),
              child: Row(
                children: [
                  const TobyHomeBrand(),
                  const SizedBox(width: AppSpacing.medium),
                  _DesktopNavigationItem(
                    label: 'Home',
                    selected: currentIndex == 0,
                    onPressed: () => onSelected(0),
                  ),
                  _DesktopNavigationItem(
                    label: 'Movies',
                    onPressed: onBrowseMovies,
                  ),
                  _DesktopNavigationItem(
                    label: 'Series',
                    onPressed: onBrowseSeries,
                  ),
                  _DesktopNavigationItem(
                    label: 'My List',
                    selected: currentIndex == 2,
                    onPressed: () => onSelected(2),
                  ),
                  _DesktopNavigationItem(
                    label: 'Search',
                    selected: currentIndex == 1,
                    onPressed: () => onSelected(1),
                  ),
                  const Spacer(),
                  IconButton(
                    tooltip: 'Downloads',
                    onPressed: () => onSelected(3),
                    icon: const Icon(Icons.download_outlined),
                  ),
                  IconButton(
                    tooltip: 'More',
                    onPressed: () => onSelected(4),
                    icon: const Icon(Icons.account_circle_outlined),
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

class _DesktopNavigationItem extends StatelessWidget {
  const _DesktopNavigationItem({
    required this.label,
    required this.onPressed,
    this.selected = false,
  });

  final String label;
  final VoidCallback onPressed;
  final bool selected;

  @override
  Widget build(BuildContext context) => TextButton(
    onPressed: onPressed,
    style: TextButton.styleFrom(
      foregroundColor: selected
          ? Theme.of(context).colorScheme.primary
          : context.tobyColors.secondaryText,
      backgroundColor: selected
          ? context.tobyColors.selectedSurface.withValues(alpha: 0.7)
          : Colors.transparent,
      minimumSize: const Size(44, 40),
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.compact),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.small),
      ),
    ),
    child: Text(label),
  );
}

class TobyBottomNavigation extends StatelessWidget {
  const TobyBottomNavigation({
    required this.currentIndex,
    required this.onSelected,
    super.key,
  });

  final int currentIndex;
  final ValueChanged<int> onSelected;

  static const _items = [
    (Icons.home_outlined, Icons.home_rounded, 'Home'),
    (Icons.search_rounded, Icons.search_rounded, 'Search'),
    (Icons.bookmark_border_rounded, Icons.bookmark_rounded, 'My List'),
    (Icons.download_outlined, Icons.download_rounded, 'Downloads'),
    (Icons.menu_rounded, Icons.menu_rounded, 'More'),
  ];

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final navigationColor = context.tobyColors.navigationBackground.withValues(
      alpha: scheme.brightness == Brightness.dark ? 0.78 : 0.86,
    );
    return SafeArea(
      top: false,
      minimum: const EdgeInsets.fromLTRB(10, 0, 10, 9),
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: context.tobyColors.subtleBorder.withValues(alpha: 0.72),
          ),
          boxShadow: [
            BoxShadow(
              color: scheme.shadow.withValues(alpha: 0.14),
              blurRadius: 22,
              offset: const Offset(0, 10),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(18),
          child: BackdropFilter(
            key: const ValueKey('toby-bottom-navigation-blur'),
            filter: ui.ImageFilter.blur(sigmaX: 12, sigmaY: 12),
            child: ColoredBox(
              color: navigationColor,
              child: SizedBox(
                height: 66,
                child: Material(
                  color: Colors.transparent,
                  child: Row(
                    children: [
                      for (var index = 0; index < _items.length; index++)
                        Expanded(
                          child: _NavigationItem(
                            icon: currentIndex == index
                                ? _items[index].$2
                                : _items[index].$1,
                            label: _items[index].$3,
                            selected: currentIndex == index,
                            onTap: () => onSelected(index),
                          ),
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

class _NavigationItem extends StatelessWidget {
  const _NavigationItem({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final color = selected ? scheme.primary : context.tobyColors.secondaryText;
    return Semantics(
      selected: selected,
      button: true,
      label: label,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 6),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                curve: Curves.easeOutCubic,
                width: selected ? 38 : 34,
                height: 29,
                decoration: BoxDecoration(
                  color: selected
                      ? context.tobyColors.selectedSurface
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, color: color, size: selected ? 24 : 23),
              ),
              const SizedBox(height: 3),
              Expanded(
                child: Center(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      label,
                      maxLines: 1,
                      style: TextStyle(
                        color: color,
                        fontSize: 10,
                        height: 1,
                        fontWeight: selected
                            ? FontWeight.w700
                            : FontWeight.w600,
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
}
