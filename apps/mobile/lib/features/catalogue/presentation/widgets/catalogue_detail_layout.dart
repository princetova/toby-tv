import 'package:flutter/material.dart';

import '../../../../design_system/tokens/app_colors.dart';
import '../../../../design_system/tokens/app_spacing.dart';
import '../../domain/catalogue_models.dart';
import 'abstract_catalogue_artwork.dart';

class CatalogueDetailLayout extends StatelessWidget {
  const CatalogueDetailLayout({
    required this.title,
    required this.action,
    this.children = const [],
    super.key,
  });

  final CatalogueTitle title;
  final Widget action;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => CustomScrollView(
    slivers: [
      SliverToBoxAdapter(child: _Hero(title: title)),
      SliverPadding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.screenHorizontal,
          AppSpacing.medium,
          AppSpacing.screenHorizontal,
          48,
        ),
        sliver: SliverList.list(
          children: [
            Wrap(
              spacing: AppSpacing.small,
              runSpacing: AppSpacing.small,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                _MetaPill(label: '${title.releaseYear}'),
                _MetaPill(label: title.maturityRating),
                if (title.runtimeMinutes != null)
                  _MetaPill(label: '${title.runtimeMinutes} min'),
                _MetaPill(label: title.kind.label),
              ],
            ),
            const SizedBox(height: AppSpacing.medium),
            Wrap(
              spacing: 7,
              runSpacing: 7,
              children: [
                for (final genre in title.genres)
                  Text(
                    genre.name,
                    style: const TextStyle(
                      color: AppColors.muted,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: AppSpacing.large),
            action,
            const SizedBox(height: AppSpacing.large),
            Text(
              title.synopsis,
              style: const TextStyle(fontSize: 16, height: 1.5),
            ),
            ...children,
          ],
        ),
      ),
    ],
  );
}

class _Hero extends StatelessWidget {
  const _Hero({required this.title});
  final CatalogueTitle title;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 350,
    child: Stack(
      fit: StackFit.expand,
      children: [
        AbstractCatalogueArtwork(
          seed: title.backdropRef ?? title.slug,
          borderRadius: 0,
          icon: title.kind == CatalogueKind.movie
              ? Icons.local_movies_outlined
              : Icons.tv_rounded,
        ),
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Colors.transparent, Color(0x66000000), Colors.black],
              stops: [0.25, 0.62, 1],
            ),
          ),
        ),
        SafeArea(
          child: Align(
            alignment: Alignment.topLeft,
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.small),
              child: IconButton.filledTonal(
                tooltip: 'Back',
                onPressed: () => Navigator.of(context).pop(),
                icon: const Icon(Icons.arrow_back_rounded),
                style: IconButton.styleFrom(
                  backgroundColor: Colors.black.withValues(alpha: 0.55),
                  foregroundColor: Colors.white,
                ),
              ),
            ),
          ),
        ),
        Align(
          alignment: Alignment.bottomLeft,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.screenHorizontal,
              AppSpacing.large,
              AppSpacing.screenHorizontal,
              AppSpacing.large,
            ),
            child: Text(
              title.title,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.displaySmall?.copyWith(
                fontWeight: FontWeight.w900,
                height: 0.98,
                shadows: const [Shadow(blurRadius: 18, color: Colors.black)],
              ),
            ),
          ),
        ),
      ],
    ),
  );
}

class _MetaPill extends StatelessWidget {
  const _MetaPill({required this.label});
  final String label;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: const Color(0xFF1A1F2B),
      borderRadius: BorderRadius.circular(8),
      border: Border.all(color: AppColors.outline),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      child: Text(
        label,
        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
      ),
    ),
  );
}
