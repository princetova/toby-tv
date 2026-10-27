import 'package:flutter/material.dart';

import '../../../../app/theme/app_theme.dart';
import '../../../../design_system/tokens/app_radius.dart';
import '../../../../design_system/tokens/app_spacing.dart';
import '../../domain/catalogue_models.dart';
import '../../domain/movie_ambient_palette.dart';
import 'catalogue_artwork.dart';

class CatalogueDetailLayout extends StatelessWidget {
  const CatalogueDetailLayout({
    required this.title,
    required this.action,
    this.ambientPalette,
    this.cinematicMovie = false,
    this.cinematicSeries = false,
    this.actionSemanticLabel = 'Movie actions',
    this.children = const [],
    super.key,
  });

  final CatalogueTitle title;
  final Widget action;
  final MovieAmbientPalette? ambientPalette;
  final bool cinematicMovie;
  final bool cinematicSeries;
  final String actionSemanticLabel;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final cinematic = cinematicMovie || cinematicSeries;
    if (!cinematic) {
      return _StandardDetailLayout(
        title: title,
        action: action,
        ambientPalette: ambientPalette,
        children: children,
      );
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final desktop = constraints.maxWidth >= 840;
        final horizontal = desktop
            ? AppSpacing.desktopHorizontal
            : AppSpacing.screenHorizontal;
        return CustomScrollView(
          slivers: [
            SliverToBoxAdapter(
              child: _Hero(
                title: title,
                ambientPalette: ambientPalette,
                showPoster: cinematic,
                desktop: desktop,
              ),
            ),
            SliverToBoxAdapter(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    maxWidth: AppSpacing.contentMaxWidth,
                  ),
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(
                      horizontal,
                      28,
                      horizontal,
                      64,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _TitleMetadata(title: title),
                        const SizedBox(height: AppSpacing.medium),
                        _Genres(title: title),
                        const SizedBox(height: AppSpacing.large),
                        Semantics(
                          container: true,
                          label: actionSemanticLabel,
                          child: action,
                        ),
                        const SizedBox(height: AppSpacing.extraLarge),
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 720),
                          child: Text(
                            title.synopsis,
                            key: const ValueKey('movie-details-synopsis'),
                            style: Theme.of(context).textTheme.bodyLarge
                                ?.copyWith(
                                  height: 1.62,
                                  color: context.tobyColors.primaryText,
                                ),
                          ),
                        ),
                        ...children,
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _StandardDetailLayout extends StatelessWidget {
  const _StandardDetailLayout({
    required this.title,
    required this.action,
    required this.children,
    this.ambientPalette,
  });

  final CatalogueTitle title;
  final Widget action;
  final MovieAmbientPalette? ambientPalette;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => CustomScrollView(
    slivers: [
      SliverToBoxAdapter(
        child: _Hero(
          title: title,
          ambientPalette: ambientPalette,
          desktop: false,
          showPoster: false,
          legacy: true,
        ),
      ),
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
                _LegacyMetaPill(label: '${title.releaseYear}'),
                _LegacyMetaPill(label: title.maturityRating),
                if (title.runtimeMinutes != null)
                  _LegacyMetaPill(label: '${title.runtimeMinutes} min'),
                _LegacyMetaPill(label: title.kind.label),
              ],
            ),
            const SizedBox(height: AppSpacing.medium),
            _Genres(title: title),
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
  const _Hero({
    required this.title,
    required this.desktop,
    required this.showPoster,
    this.legacy = false,
    this.ambientPalette,
  });
  final CatalogueTitle title;
  final MovieAmbientPalette? ambientPalette;
  final bool desktop;
  final bool showPoster;
  final bool legacy;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: desktop
        ? 500
        : legacy
        ? 350
        : 370,
    child: Stack(
      fit: StackFit.expand,
      children: [
        CatalogueArtwork(
          reference: title.backdropRef,
          expiresAt: title.backdropArtworkExpiresAt,
          variant: CatalogueArtworkVariant.backdrop,
        ),
        if (ambientPalette != null)
          DecoratedBox(
            key: const ValueKey('movie-details-ambient-hero-glow'),
            decoration: BoxDecoration(
              gradient: RadialGradient(
                center: const Alignment(0.72, 0.35),
                radius: 1.05,
                colors: [
                  ambientPalette!.softAccent.withValues(
                    alpha: Theme.of(context).brightness == Brightness.dark
                        ? 0.42
                        : 0.12,
                  ),
                  Colors.transparent,
                ],
              ),
            ),
          ),
        DecoratedBox(
          key: const ValueKey('movie-details-hero-fade'),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Colors.transparent,
                legacy ? const Color(0x8F000000) : const Color(0xAA000000),
                if (ambientPalette != null &&
                    Theme.of(context).brightness == Brightness.dark)
                  ambientPalette!.surfaceTint
                else
                  Colors.black,
              ],
              stops: [0.25, 0.62, 1],
            ),
          ),
        ),
        if (showPoster && desktop)
          Align(
            alignment: const Alignment(-0.72, 0.72),
            child: Semantics(
              image: true,
              label: '${title.title} poster',
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(AppRadius.large),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x99000000),
                      blurRadius: 28,
                      offset: Offset(0, 12),
                    ),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(AppRadius.large),
                  child: SizedBox(
                    width: 190,
                    child: AspectRatio(
                      key: const ValueKey('catalogue-details-poster-ratio'),
                      aspectRatio: CatalogueArtworkVariant.poster.aspectRatio,
                      child: CatalogueArtwork(
                        reference: title.posterRef,
                        expiresAt: title.posterArtworkExpiresAt,
                        variant: CatalogueArtworkVariant.poster,
                      ),
                    ),
                  ),
                ),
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
          alignment: desktop
              ? const Alignment(0.05, 0.72)
              : Alignment.bottomLeft,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.screenHorizontal,
              AppSpacing.large,
              AppSpacing.screenHorizontal,
              AppSpacing.large,
            ),
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: desktop ? 570 : 420),
              child: Text(
                title.title,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.displaySmall?.copyWith(
                  color: Colors.white,
                  fontWeight: FontWeight.w900,
                  height: 0.98,
                  shadows: const [Shadow(blurRadius: 18, color: Colors.black)],
                ),
              ),
            ),
          ),
        ),
      ],
    ),
  );
}

class _TitleMetadata extends StatelessWidget {
  const _TitleMetadata({required this.title});
  final CatalogueTitle title;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: AppSpacing.small,
    runSpacing: AppSpacing.small,
    crossAxisAlignment: WrapCrossAlignment.center,
    children: [
      Text('${title.releaseYear}', style: _metaStyle(context)),
      _MetaDot(),
      Text(title.maturityRating, style: _metaStyle(context)),
      if (title.runtimeMinutes != null) ...[
        _MetaDot(),
        Text('${title.runtimeMinutes} min', style: _metaStyle(context)),
      ],
    ],
  );

  TextStyle _metaStyle(BuildContext context) => Theme.of(
    context,
  ).textTheme.labelLarge!.copyWith(color: context.tobyColors.secondaryText);
}

class _MetaDot extends StatelessWidget {
  @override
  Widget build(BuildContext context) =>
      Text('•', style: TextStyle(color: context.tobyColors.secondaryText));
}

class _Genres extends StatelessWidget {
  const _Genres({required this.title});
  final CatalogueTitle title;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 7,
    runSpacing: 7,
    children: [
      for (final genre in title.genres)
        Text(
          genre.name,
          style: Theme.of(context).textTheme.labelLarge?.copyWith(
            color: context.tobyColors.primaryText,
            fontWeight: FontWeight.w700,
          ),
        ),
    ],
  );
}

class _LegacyMetaPill extends StatelessWidget {
  const _LegacyMetaPill({required this.label});
  final String label;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: context.tobyColors.elevatedSurface,
      borderRadius: BorderRadius.circular(AppRadius.small),
      border: Border.all(color: context.tobyColors.outline),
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
