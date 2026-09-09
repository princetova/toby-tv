import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_theme.dart';
import '../../../design_system/tokens/app_colors.dart';
import '../../../design_system/tokens/app_spacing.dart';
import '../../profile/domain/viewing_profile.dart';
import '../../discovery/application/discovery_controller.dart';
import '../application/catalogue_controller.dart';
import '../domain/catalogue_models.dart';
import 'catalogue_home_selector.dart';
import 'categories_overlay.dart';
import 'movie_details_screen.dart';
import 'movie_player_screen.dart';
import '../../playback/application/playback_session_controller.dart';
import 'series_details_screen.dart';
import 'widgets/catalogue_artwork.dart';
import 'widgets/catalogue_home_widgets.dart';
import 'widgets/catalogue_states.dart';

class CatalogueBrowseScreen extends ConsumerStatefulWidget {
  const CatalogueBrowseScreen({
    required this.profile,
    this.initialMoviesOnly = false,
    this.initialShowCategories = false,
    this.onExit,
    super.key,
  });

  final ViewingProfile profile;
  final bool initialMoviesOnly;
  final bool initialShowCategories;
  final VoidCallback? onExit;

  @override
  ConsumerState<CatalogueBrowseScreen> createState() =>
      _CatalogueBrowseScreenState();
}

class _CatalogueBrowseScreenState extends ConsumerState<CatalogueBrowseScreen> {
  CatalogueHomeCategory _category = CatalogueHomeCategory.home;
  var _moviesOnly = false;

  @override
  void initState() {
    super.initState();
    _moviesOnly = widget.initialMoviesOnly;
    if (widget.initialShowCategories) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _showCategories();
      });
    }
  }

  bool get _isFiltered =>
      _moviesOnly || _category != CatalogueHomeCategory.home;

  @override
  Widget build(BuildContext context) {
    final catalogue = ref.watch(catalogueControllerProvider);
    final content = Material(
      color: context.tobyColors.pageBackground,
      child: catalogue.when(
        loading: _CatalogueHomeLoading.new,
        error: (_, _) => SafeArea(
          child: CatalogueErrorState(
            onRetry: () =>
                ref.read(catalogueControllerProvider.notifier).retry(),
          ),
        ),
        data: (state) => CatalogueArtworkRefreshScope(
          onRetry: () => ref.read(catalogueControllerProvider.notifier).retry(),
          child: _buildHome(context, state),
        ),
      ),
    );
    if (widget.onExit == null) return content;
    return PopScope<void>(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) widget.onExit!();
      },
      child: content,
    );
  }

  Widget _buildHome(BuildContext context, CatalogueState state) {
    final visibleTitles = _moviesOnly
        ? state.items
              .where((title) => title.kind == CatalogueKind.movie)
              .toList(growable: false)
        : CatalogueHomeSelector.forCategory(state.items, _category);
    final palette = catalogueArtworkPalette(
      variant: CatalogueArtworkVariant.backdrop,
      seed: visibleTitles.isEmpty ? 0 : visibleTitles.first.id.hashCode,
    );
    final colors = context.tobyColors;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color.alphaBlend(
              palette.first.withValues(alpha: isDark ? 0.38 : 0.08),
              colors.pageBackground,
            ),
            Color.alphaBlend(
              palette[1].withValues(alpha: isDark ? 0.18 : 0.04),
              colors.pageBackground,
            ),
            colors.pageBackground,
          ],
          stops: const [0, 0.34, 0.68],
        ),
      ),
      child: SafeArea(
        bottom: false,
        child: CustomScrollView(
          key: const ValueKey('catalogue-home-scroll'),
          slivers: [
            SliverToBoxAdapter(child: _buildHeader()),
            if (visibleTitles.isEmpty)
              SliverFillRemaining(
                hasScrollBody: false,
                child: _category.deferred
                    ? _DeferredCategoryState(category: _category)
                    : _CatalogueHomeEmpty(onReset: _resetFilters),
              )
            else ...[
              SliverToBoxAdapter(
                child: Align(
                  alignment: Alignment.topCenter,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 470),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(
                        AppSpacing.screenHorizontal,
                        AppSpacing.small,
                        AppSpacing.screenHorizontal,
                        AppSpacing.large,
                      ),
                      child: CatalogueFeaturedHero(
                        title: visibleTitles.first,
                        onOpen: () => _openTitle(visibleTitles.first),
                        onPlay: () => _playTitle(visibleTitles.first),
                        onMyList: () =>
                            _showMessage('My List is coming in v0.6'),
                      ),
                    ),
                  ),
                ),
              ),
              SliverList.builder(
                itemCount: CatalogueHomeSelector.railTitles.length,
                itemBuilder: (context, index) {
                  final baseTitle = CatalogueHomeSelector.railTitles[index];
                  final title = index == 1
                      ? '$baseTitle for ${widget.profile.name}'
                      : baseTitle;
                  return Padding(
                    padding: const EdgeInsets.only(bottom: AppSpacing.large),
                    child: CatalogueHomeRail(
                      title: title,
                      presentationIndex: index,
                      titles: CatalogueHomeSelector.forRail(
                        visibleTitles,
                        index,
                      ),
                      showProgress: index == 1,
                      onSeeAll: index == 3
                          ? () => _showMessage('My List is coming in v0.6')
                          : null,
                      onSelected: _openTitle,
                    ),
                  );
                },
              ),
              const SliverToBoxAdapter(child: SizedBox(height: 110)),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildHeader() => Padding(
    padding: const EdgeInsets.fromLTRB(
      AppSpacing.screenHorizontal,
      AppSpacing.medium,
      AppSpacing.screenHorizontal,
      AppSpacing.small,
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const TobyHomeBrand(),
            const SizedBox(width: 9),
            Text(
              'Home',
              style: TextStyle(
                color: context.tobyColors.primaryText,
                fontSize: 18,
                height: 1,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.medium),
        SizedBox(
          height: 44,
          child: ListView(
            scrollDirection: Axis.horizontal,
            children: [
              if (_isFiltered)
                IconButton(
                  key: const ValueKey('catalogue-filter-back'),
                  tooltip: 'Back to Home',
                  onPressed: _resetFilters,
                  color: context.tobyColors.primaryText,
                  icon: const Icon(Icons.chevron_left_rounded),
                )
              else
                _HomePill(
                  key: const ValueKey('catalogue-movies-pill'),
                  label: 'Movies',
                  onPressed: () => setState(() {
                    _moviesOnly = true;
                    _category = CatalogueHomeCategory.home;
                  }),
                ),
              const SizedBox(width: 9),
              _HomePill(
                key: const ValueKey('catalogue-categories-pill'),
                label: 'Categories',
                trailing: Icons.keyboard_arrow_down_rounded,
                onPressed: _showCategories,
              ),
            ],
          ),
        ),
      ],
    ),
  );

  Future<void> _showCategories() async {
    final exitOnDismiss = widget.initialShowCategories && !_isFiltered;
    final selected = await showCatalogueCategories(
      context,
      selected: _category,
    );
    if (!mounted) return;
    if (selected == null) {
      if (exitOnDismiss) widget.onExit?.call();
      return;
    }
    if (selected == CatalogueHomeCategory.home && widget.onExit != null) {
      widget.onExit!();
      return;
    }
    setState(() {
      _moviesOnly = false;
      _category = selected;
    });
  }

  void _resetFilters() {
    if (widget.onExit case final onExit?) {
      onExit();
      return;
    }
    setState(() {
      _moviesOnly = false;
      _category = CatalogueHomeCategory.home;
    });
  }

  void _openTitle(CatalogueTitle title) => Navigator.of(context).push<void>(
    MaterialPageRoute(
      builder: (_) => title.kind == CatalogueKind.movie
          ? MovieDetailsScreen(
              slug: title.slug,
              initialTitle: title,
              myListRepository: ref.read(discoveryRepositoryProvider),
            )
          : SeriesDetailsScreen(
              slug: title.slug,
              myListRepository: ref.read(discoveryRepositoryProvider),
            ),
    ),
  );

  void _playTitle(CatalogueTitle title) {
    if (!title.playbackAvailable) {
      _showMessage('Playback is not available for this title.');
      return;
    }
    Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => MoviePlayerScreen(
          title: title.title,
          titleId: title.id,
          loadPlaybackSession: () => ref
              .read(playbackSessionRepositoryProvider)
              .create(titleId: title.id),
          loadPlaybackSessionForQuality: (quality) => ref
              .read(playbackSessionRepositoryProvider)
              .create(titleId: title.id, quality: quality),
          shareTitle: title,
        ),
      ),
    );
  }

  void _showMessage(String message) => ScaffoldMessenger.of(
    context,
  ).showSnackBar(SnackBar(content: Text(message)));
}

class _HomePill extends StatelessWidget {
  const _HomePill({
    required this.label,
    required this.onPressed,
    this.trailing,
    super.key,
  });

  final String label;
  final VoidCallback onPressed;
  final IconData? trailing;

  @override
  Widget build(BuildContext context) => OutlinedButton(
    onPressed: onPressed,
    style: OutlinedButton.styleFrom(
      foregroundColor: context.tobyColors.primaryText,
      side: BorderSide(color: context.tobyColors.outline),
      padding: const EdgeInsets.symmetric(horizontal: 14),
      shape: const StadiumBorder(),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
        if (trailing != null) ...[
          const SizedBox(width: 3),
          Icon(trailing, size: 18),
        ],
      ],
    ),
  );
}

class _CatalogueHomeLoading extends StatelessWidget {
  const _CatalogueHomeLoading();

  @override
  Widget build(BuildContext context) => SafeArea(
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpacing.screenHorizontal),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              TobyHomeBrand(),
              SizedBox(width: 9),
              Text(
                'Home',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
              ),
            ],
          ),
          const SizedBox(height: 68),
          Center(
            child: Container(
              width: 390,
              height: 500,
              decoration: BoxDecoration(
                color: context.tobyColors.elevatedSurface,
                borderRadius: BorderRadius.circular(18),
              ),
            ),
          ),
          const SizedBox(height: 28),
          LinearProgressIndicator(
            color: Theme.of(context).colorScheme.primary,
            backgroundColor: context.tobyColors.outline,
          ),
        ],
      ),
    ),
  );
}

class _CatalogueHomeEmpty extends StatelessWidget {
  const _CatalogueHomeEmpty({required this.onReset});

  final VoidCallback onReset;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(AppSpacing.large),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.movie_filter_outlined,
            color: context.tobyColors.secondaryText,
            size: 58,
          ),
          const SizedBox(height: AppSpacing.medium),
          Text(
            'Nothing here just yet',
            style: Theme.of(context).textTheme.headlineSmall,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: AppSpacing.small),
          Text(
            'Try another category.',
            style: TextStyle(color: context.tobyColors.secondaryText),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: AppSpacing.large),
          OutlinedButton(onPressed: onReset, child: const Text('Back to Home')),
        ],
      ),
    ),
  );
}

class _DeferredCategoryState extends StatelessWidget {
  const _DeferredCategoryState({required this.category});

  final CatalogueHomeCategory category;

  @override
  Widget build(BuildContext context) => Center(
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 360),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.large),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: context.tobyColors.layeredSurface,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: context.tobyColors.outline),
          ),
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.large),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.schedule_rounded,
                  color: AppColors.brandBlue,
                  size: 48,
                ),
                const SizedBox(height: AppSpacing.medium),
                Text(
                  category.label,
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: AppSpacing.small),
                Text(
                  'Coming in a later TOBY TV milestone.',
                  style: TextStyle(color: context.tobyColors.secondaryText),
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
