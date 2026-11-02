import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_theme.dart';
import '../../../design_system/tokens/app_colors.dart';
import '../../../design_system/tokens/app_radius.dart';
import '../../../design_system/tokens/app_spacing.dart';
import '../../profile/domain/viewing_profile.dart';
import '../../discovery/application/discovery_controller.dart';
import '../application/catalogue_controller.dart';
import '../domain/catalogue_models.dart';
import 'catalogue_home_selector.dart';
import 'categories_overlay.dart';
import 'movie_details_screen.dart';
import 'series_details_screen.dart';
import 'widgets/catalogue_artwork.dart';
import 'widgets/catalogue_home_widgets.dart';
import 'widgets/catalogue_states.dart';

class CatalogueBrowseScreen extends ConsumerStatefulWidget {
  const CatalogueBrowseScreen({
    required this.profile,
    this.initialMoviesOnly = false,
    this.initialSeriesOnly = false,
    this.initialShowCategories = false,
    this.onExit,
    super.key,
  }) : assert(!initialMoviesOnly || !initialSeriesOnly);

  final ViewingProfile profile;
  final bool initialMoviesOnly;
  final bool initialSeriesOnly;
  final bool initialShowCategories;
  final VoidCallback? onExit;

  @override
  ConsumerState<CatalogueBrowseScreen> createState() =>
      _CatalogueBrowseScreenState();
}

class _CatalogueBrowseScreenState extends ConsumerState<CatalogueBrowseScreen> {
  CatalogueHomeCategory _category = CatalogueHomeCategory.home;
  CatalogueKind? _kind;
  Object? _loadMoreError;
  bool _openingTitle = false;

  @override
  void initState() {
    super.initState();
    _kind = widget.initialMoviesOnly
        ? CatalogueKind.movie
        : widget.initialSeriesOnly
        ? CatalogueKind.series
        : null;
    if (widget.initialShowCategories) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _showCategories();
      });
    }
  }

  bool get _isFiltered =>
      _kind != null || _category != CatalogueHomeCategory.home;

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
    final visibleTitles = _kind != null
        ? state.items
              .where((title) => title.kind == _kind)
              .toList(growable: false)
        : CatalogueHomeSelector.forCategory(state.items, _category);
    final awaitingFilteredPage =
        visibleTitles.isEmpty &&
        state.nextCursor != null &&
        !_category.deferred;
    if (awaitingFilteredPage &&
        !state.isLoadingMore &&
        _loadMoreError == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _loadMore());
    }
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
        child: NotificationListener<ScrollNotification>(
          onNotification: (notification) {
            if (notification.metrics.axis == Axis.vertical &&
                notification.metrics.extentAfter < 420) {
              _loadMore();
            }
            return false;
          },
          child: CustomScrollView(
            key: const ValueKey('catalogue-home-scroll'),
            slivers: [
              SliverToBoxAdapter(child: _buildHeader()),
              if (visibleTitles.isEmpty)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: awaitingFilteredPage || state.isLoadingMore
                      ? const _CataloguePageLoading()
                      : _loadMoreError != null
                      ? _CataloguePageFailure(onRetry: _loadMore)
                      : _category.deferred
                      ? _DeferredCategoryState(category: _category)
                      : _CatalogueHomeEmpty(onReset: _resetFilters),
                )
              else ...[
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.screenHorizontal,
                    AppSpacing.small,
                    AppSpacing.screenHorizontal,
                    110,
                  ),
                  sliver: SliverLayoutBuilder(
                    builder: (context, constraints) {
                      final count = constraints.crossAxisExtent >= 1180
                          ? 6
                          : constraints.crossAxisExtent >= 850
                          ? 5
                          : constraints.crossAxisExtent >= 600
                          ? 4
                          : 2;
                      return SliverGrid(
                        delegate: SliverChildBuilderDelegate(
                          (context, index) => _CatalogueBrowseCard(
                            title: visibleTitles[index],
                            onTap: () => _openTitle(visibleTitles[index]),
                          ),
                          childCount: visibleTitles.length,
                        ),
                        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: count,
                          mainAxisSpacing: AppSpacing.medium,
                          crossAxisSpacing: AppSpacing.medium,
                          childAspectRatio: .58,
                        ),
                      );
                    },
                  ),
                ),
                if (state.nextCursor != null || _loadMoreError != null)
                  SliverToBoxAdapter(
                    child: _CataloguePageFooter(
                      loading: state.isLoadingMore,
                      failed: _loadMoreError != null,
                      onLoadMore: _loadMore,
                    ),
                  ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  String get _browseTitle => _kind == CatalogueKind.movie
      ? 'Movies'
      : _kind == CatalogueKind.series
      ? 'Series'
      : _category == CatalogueHomeCategory.home
      ? 'Browse'
      : _category.label;
  String get _browseDescription => _kind == CatalogueKind.movie
      ? 'Discover films on TOBY TV'
      : _kind == CatalogueKind.series
      ? 'Explore episodic stories'
      : _category == CatalogueHomeCategory.home
      ? 'Explore the available catalogue'
      : 'Browse this catalogue category';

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
              _browseTitle,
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
        Text(
          _browseDescription,
          style: TextStyle(color: context.tobyColors.secondaryText),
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
                  onPressed: () => _selectKind(CatalogueKind.movie),
                ),
              const SizedBox(width: 9),
              _HomePill(
                key: const ValueKey('catalogue-series-pill'),
                label: 'Series',
                onPressed: () => _selectKind(CatalogueKind.series),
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
      _kind = null;
      _category = selected;
      _loadMoreError = null;
    });
  }

  void _selectKind(CatalogueKind kind) => setState(() {
    _kind = kind;
    _category = CatalogueHomeCategory.home;
    _loadMoreError = null;
  });

  void _resetFilters() {
    if (widget.onExit case final onExit?) {
      onExit();
      return;
    }
    setState(() {
      _kind = null;
      _category = CatalogueHomeCategory.home;
      _loadMoreError = null;
    });
  }

  Future<void> _loadMore() async {
    final current = ref.read(catalogueControllerProvider).value;
    if (!mounted ||
        current == null ||
        current.nextCursor == null ||
        current.isLoadingMore) {
      return;
    }
    if (_loadMoreError != null) setState(() => _loadMoreError = null);
    try {
      await ref.read(catalogueControllerProvider.notifier).loadMore();
    } catch (error) {
      if (mounted) setState(() => _loadMoreError = error);
    }
  }

  Future<void> _openTitle(CatalogueTitle title) async {
    if (_openingTitle || !mounted) return;
    _openingTitle = true;
    try {
      await Navigator.of(context).push<void>(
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
    } finally {
      _openingTitle = false;
    }
  }
}

class _CatalogueBrowseCard extends StatelessWidget {
  const _CatalogueBrowseCard({required this.title, required this.onTap});
  final CatalogueTitle title;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label:
        '${title.kind == CatalogueKind.movie ? 'Movie' : 'Series'}: ${title.title}',
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppRadius.medium),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: CatalogueArtwork(
              reference: title.posterRef ?? title.backdropRef,
              variant: CatalogueArtworkVariant.poster,
              borderRadius: AppRadius.medium,
              expiresAt:
                  title.posterArtworkExpiresAt ??
                  title.backdropArtworkExpiresAt,
            ),
          ),
          const SizedBox(height: AppSpacing.small),
          Text(
            title.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(
              context,
            ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800),
          ),
          Text(
            '${title.kind == CatalogueKind.movie ? 'Movie' : 'Series'} · ${title.releaseYear}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: context.tobyColors.secondaryText),
          ),
        ],
      ),
    ),
  );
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

class _CataloguePageLoading extends StatelessWidget {
  const _CataloguePageLoading();

  @override
  Widget build(BuildContext context) => const Center(
    child: CircularProgressIndicator(key: ValueKey('catalogue-page-loading')),
  );
}

class _CataloguePageFailure extends StatelessWidget {
  const _CataloguePageFailure({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(AppSpacing.large),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'More titles could not be loaded.',
            style: TextStyle(color: context.tobyColors.secondaryText),
          ),
          const SizedBox(height: AppSpacing.medium),
          OutlinedButton(onPressed: onRetry, child: const Text('Retry')),
        ],
      ),
    ),
  );
}

class _CataloguePageFooter extends StatelessWidget {
  const _CataloguePageFooter({
    required this.loading,
    required this.failed,
    required this.onLoadMore,
  });

  final bool loading;
  final bool failed;
  final VoidCallback onLoadMore;

  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.screenHorizontal,
        0,
        AppSpacing.screenHorizontal,
        110,
      ),
      child: Center(
        child: loading
            ? const CircularProgressIndicator(
                key: ValueKey('catalogue-page-loading'),
              )
            : OutlinedButton(
                key: const ValueKey('catalogue-load-more'),
                onPressed: onLoadMore,
                child: Text(failed ? 'Retry loading titles' : 'Load more'),
              ),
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
