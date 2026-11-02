import 'package:flutter/material.dart';

import '../../../../app/theme/app_theme.dart';
import '../../../../design_system/components/buttons/toby_primary_button.dart';
import '../../../../design_system/tokens/app_spacing.dart';

class CatalogueLoadingState extends StatelessWidget {
  const CatalogueLoadingState({this.detail = false, super.key});
  final bool detail;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Loading catalogue',
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0.35, end: 0.72),
        duration: const Duration(milliseconds: 850),
        builder: (context, opacity, child) =>
            Opacity(opacity: opacity, child: child),
        child: detail ? const _DetailSkeleton() : const _GridSkeleton(),
      ),
    );
  }
}

class CatalogueEmptyState extends StatelessWidget {
  const CatalogueEmptyState({required this.onClearFilters, super.key});
  final VoidCallback onClearFilters;

  @override
  Widget build(BuildContext context) => Center(
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpacing.large),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.movie_filter_outlined,
            size: 62,
            color: context.tobyColors.secondaryText,
          ),
          const SizedBox(height: AppSpacing.medium),
          Text(
            'Nothing here just yet',
            style: Theme.of(context).textTheme.headlineSmall,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: AppSpacing.small),
          Text(
            'Try another catalogue filter or check back later.',
            style: TextStyle(color: context.tobyColors.secondaryText),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: AppSpacing.large),
          TobyPrimaryButton(label: 'Clear filters', onPressed: onClearFilters),
        ],
      ),
    ),
  );
}

class CatalogueErrorState extends StatelessWidget {
  const CatalogueErrorState({
    required this.onRetry,
    this.compact = false,
    super.key,
  });
  final VoidCallback onRetry;
  final bool compact;

  @override
  Widget build(BuildContext context) => Center(
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpacing.large),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.cloud_off_rounded,
              size: compact ? 44 : 62,
              color: context.tobyColors.secondaryText,
            ),
            const SizedBox(height: AppSpacing.medium),
            Text(
              'We couldn’t load the catalogue',
              style: Theme.of(context).textTheme.headlineSmall,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: AppSpacing.small),
            Text(
              'Check your connection and try again.',
              style: TextStyle(color: context.tobyColors.secondaryText),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: AppSpacing.large),
            TobyPrimaryButton(label: 'Retry', onPressed: onRetry),
          ],
        ),
      ),
    ),
  );
}

class _GridSkeleton extends StatelessWidget {
  const _GridSkeleton();

  @override
  Widget build(BuildContext context) => GridView.builder(
    padding: const EdgeInsets.all(AppSpacing.screenHorizontal),
    gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
      crossAxisCount: 2,
      childAspectRatio: 0.58,
      crossAxisSpacing: 14,
      mainAxisSpacing: 18,
    ),
    itemCount: 6,
    itemBuilder: (_, _) => const _SkeletonBlock(radius: 18),
  );
}

class _DetailSkeleton extends StatelessWidget {
  const _DetailSkeleton();

  @override
  Widget build(BuildContext context) => const SingleChildScrollView(
    child: Column(
      children: [
        SizedBox(height: 330, width: double.infinity, child: _SkeletonBlock()),
        Padding(
          padding: EdgeInsets.all(AppSpacing.screenHorizontal),
          child: Column(
            children: [
              SizedBox(
                height: 34,
                width: double.infinity,
                child: _SkeletonBlock(),
              ),
              SizedBox(height: AppSpacing.medium),
              SizedBox(
                height: 110,
                width: double.infinity,
                child: _SkeletonBlock(),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

class _SkeletonBlock extends StatelessWidget {
  const _SkeletonBlock({this.radius = 0});
  final double radius;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: context.tobyColors.elevatedSurface,
      borderRadius: BorderRadius.circular(radius),
    ),
  );
}
