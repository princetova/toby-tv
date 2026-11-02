import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_theme.dart';
import '../../../design_system/components/surfaces/toby_presentation.dart';
import '../../../design_system/tokens/app_colors.dart';
import '../../../design_system/tokens/app_radius.dart';
import '../../../design_system/tokens/app_spacing.dart';
import '../../catalogue/domain/catalogue_models.dart';
import '../../catalogue/presentation/widgets/catalogue_artwork.dart';
import '../application/discovery_controller.dart';
import '../data/discovery_repository.dart';
import 'discovery_navigation.dart';
import 'widgets/discovery_widgets.dart';

class SearchScreen extends ConsumerStatefulWidget {
  const SearchScreen({super.key});

  @override
  ConsumerState<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends ConsumerState<SearchScreen> {
  final _controller = TextEditingController();
  final _recentSearches = <String>[];
  Timer? _debounce;
  CatalogueKind? _kind;
  bool _isOpeningTitle = false;

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    super.dispose();
  }

  void _queueSearch(String value) {
    _debounce?.cancel();
    setState(() {});
    if (value.trim().isEmpty) {
      _search('');
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 350), () {
      if (mounted) _search(value);
    });
  }

  Future<void> _submitSearch(String value) {
    _debounce?.cancel();
    return _search(value);
  }

  void _clearSearch() {
    _debounce?.cancel();
    _controller.clear();
    setState(() {});
    _search('');
  }

  Future<void> _openTitle(CatalogueTitle title) async {
    if (_isOpeningTitle) return;
    setState(() => _isOpeningTitle = true);
    try {
      await openDiscoveryTitle(context, ref, title);
    } finally {
      if (mounted) setState(() => _isOpeningTitle = false);
    }
  }

  Future<void> _search(String value) async {
    final query = value.trim();
    if (query.isNotEmpty) {
      setState(() {
        _recentSearches
          ..removeWhere((item) => item.toLowerCase() == query.toLowerCase())
          ..insert(0, query);
        if (_recentSearches.length > 5) _recentSearches.removeLast();
      });
    }
    await ref.read(catalogueSearchProvider.notifier).search(query, kind: _kind);
  }

  @override
  Widget build(BuildContext context) {
    return TobyPresentation(
      builder: (context) {
        return Material(
          key: const ValueKey('search-theme-surface'),
          color: Theme.of(context).scaffoldBackgroundColor,
          child: CatalogueArtworkRefreshScope(
            onRetry: () => ref.read(catalogueSearchProvider.notifier).retry(),
            child: SafeArea(
              bottom: false,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.screenHorizontal,
                      AppSpacing.medium,
                      AppSpacing.screenHorizontal,
                      AppSpacing.compact,
                    ),
                    child: _SearchHero(
                      controller: _controller,
                      onChanged: _queueSearch,
                      onSubmitted: _submitSearch,
                      onClear: _controller.text.isEmpty ? null : _clearSearch,
                      filters: SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            _filterChip('All', null),
                            const SizedBox(width: 8),
                            _filterChip('Movies', CatalogueKind.movie),
                            const SizedBox(width: 8),
                            _filterChip('Series', CatalogueKind.series),
                          ],
                        ),
                      ),
                    ),
                  ),
                  Expanded(
                    child: Consumer(
                      builder: (context, ref, _) =>
                          _body(ref.watch(catalogueSearchProvider)),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _filterChip(String label, CatalogueKind? kind) => ChoiceChip(
    label: Text(label),
    selected: _kind == kind,
    onSelected: (_) {
      _debounce?.cancel();
      setState(() => _kind = kind);
      _search(_controller.text);
    },
  );

  Widget _body(AsyncValue<SearchState> search) => search.when(
    loading: () => const _SearchLoading(),
    error: (error, _) => _SearchFailureState(error: error),
    data: (state) {
      if (state.query.isEmpty) return _initialState();
      if (state.items.isEmpty) {
        return DiscoveryMessageState(
          title: 'No matches for “${state.query}”',
          message: 'Try another title or browse the catalogue.',
          icon: Icons.search_off_rounded,
        );
      }
      return Column(
        children: [
          if (state.isRefreshing)
            const LinearProgressIndicator(
              key: ValueKey('catalogue-search-refreshing'),
              minHeight: 2,
            ),
          if (state.hasRefreshError)
            _SearchRefreshFailure(
              error: state.refreshError!,
              onRetry: () => ref.read(catalogueSearchProvider.notifier).retry(),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.screenHorizontal,
              AppSpacing.small,
              AppSpacing.screenHorizontal,
              0,
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'Results for “${state.query}”',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
                Text(
                  '${state.items.length} found',
                  style: TextStyle(color: context.tobyColors.secondaryText),
                ),
              ],
            ),
          ),
          Expanded(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 980),
                child: ListView.separated(
                  key: const ValueKey('catalogue-search-results'),
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.screenHorizontal,
                    AppSpacing.compact,
                    AppSpacing.screenHorizontal,
                    110,
                  ),
                  itemCount:
                      state.items.length + (state.nextCursor == null ? 0 : 1),
                  separatorBuilder: (_, _) => const SizedBox(height: 12),
                  itemBuilder: (context, index) {
                    if (index == state.items.length) {
                      return Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (state.hasLoadMoreError)
                              Text(
                                _searchFailurePresentation(
                                  state.loadMoreError!,
                                ).refreshMessage,
                                textAlign: TextAlign.center,
                              ),
                            TextButton(
                              onPressed: state.isLoadingMore
                                  ? null
                                  : () => ref
                                        .read(catalogueSearchProvider.notifier)
                                        .loadMore(),
                              child: Text(
                                state.isLoadingMore
                                    ? 'Loading…'
                                    : state.hasLoadMoreError
                                    ? 'Retry more results'
                                    : 'More results',
                              ),
                            ),
                          ],
                        ),
                      );
                    }
                    final title = state.items[index];
                    return SizedBox(
                      height: 148,
                      child: DiscoveryTitleTile(
                        title: title,
                        wide: true,
                        onTap: () => _openTitle(title),
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
        ],
      );
    },
  );

  Widget _initialState() {
    if (_recentSearches.isEmpty) {
      return const DiscoveryMessageState(
        title: 'Start with a story',
        message: 'Search titles or genres in the available catalogue.',
        icon: Icons.search_rounded,
      );
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.screenHorizontal,
        AppSpacing.medium,
        AppSpacing.screenHorizontal,
        110,
      ),
      children: [
        Text(
          'Recent searches',
          style: Theme.of(
            context,
          ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900),
        ),
        const SizedBox(height: AppSpacing.compact),
        Wrap(
          spacing: AppSpacing.small,
          runSpacing: AppSpacing.small,
          children: [
            for (final query in _recentSearches)
              ActionChip(
                avatar: const Icon(Icons.history_rounded, size: 18),
                label: Text(query),
                onPressed: () {
                  _controller.text = query;
                  _controller.selection = TextSelection.collapsed(
                    offset: query.length,
                  );
                  _submitSearch(query);
                },
              ),
          ],
        ),
      ],
    );
  }
}

class _SearchHero extends StatelessWidget {
  const _SearchHero({
    required this.controller,
    required this.onChanged,
    required this.onSubmitted,
    required this.onClear,
    required this.filters,
  });

  final TextEditingController controller;
  final ValueChanged<String> onChanged;
  final ValueChanged<String> onSubmitted;
  final VoidCallback? onClear;
  final Widget filters;

  @override
  Widget build(BuildContext context) => Container(
    key: const ValueKey('catalogue-search-hero'),
    padding: const EdgeInsets.all(AppSpacing.large),
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(AppRadius.hero),
      border: Border.all(color: const Color(0x553B9DFF)),
      gradient: const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFF123158), Color(0xFF081525), Color(0xFF05070B)],
      ),
      boxShadow: const [
        BoxShadow(
          color: Color(0x290A84E8),
          blurRadius: 32,
          offset: Offset(0, 14),
        ),
      ],
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'DISCOVER YOUR NEXT STORY',
          style: Theme.of(context).textTheme.labelMedium?.copyWith(
            color: AppColors.blueHighlight,
            fontWeight: FontWeight.w900,
            letterSpacing: 1.35,
          ),
        ),
        const SizedBox(height: AppSpacing.small),
        Text(
          'Search TOBY TV',
          style: Theme.of(context).textTheme.headlineMedium?.copyWith(
            color: Colors.white,
            fontWeight: FontWeight.w900,
            height: 1,
          ),
        ),
        const SizedBox(height: AppSpacing.compact),
        TextField(
          key: const ValueKey('catalogue-search-field'),
          controller: controller,
          onChanged: onChanged,
          onSubmitted: onSubmitted,
          textInputAction: TextInputAction.search,
          maxLength: 100,
          style: const TextStyle(color: Colors.white),
          decoration: InputDecoration(
            counterText: '',
            hintText: 'Titles, genres and stories',
            hintStyle: const TextStyle(color: Color(0xFF9EABBC)),
            prefixIcon: const Icon(
              Icons.search_rounded,
              color: AppColors.blueHighlight,
            ),
            suffixIcon: onClear == null
                ? null
                : IconButton(
                    key: const ValueKey('catalogue-search-clear'),
                    tooltip: 'Clear search',
                    onPressed: onClear,
                    icon: const Icon(Icons.close_rounded),
                  ),
            filled: true,
            fillColor: const Color(0xD90B1018),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(AppRadius.large),
              borderSide: const BorderSide(color: Color(0x663B9DFF)),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(AppRadius.large),
              borderSide: const BorderSide(color: Color(0x663B9DFF)),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(AppRadius.large),
              borderSide: const BorderSide(
                color: AppColors.blueHighlight,
                width: 1.5,
              ),
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.compact),
        filters,
      ],
    ),
  );
}

class _SearchRefreshFailure extends StatelessWidget {
  const _SearchRefreshFailure({required this.error, required this.onRetry});

  final Object error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Padding(
    key: const ValueKey('catalogue-search-refresh-error'),
    padding: const EdgeInsets.fromLTRB(
      AppSpacing.screenHorizontal,
      AppSpacing.small,
      AppSpacing.screenHorizontal,
      0,
    ),
    child: Row(
      children: [
        Expanded(child: Text(_searchFailurePresentation(error).refreshMessage)),
        TextButton(onPressed: onRetry, child: const Text('Retry')),
      ],
    ),
  );
}

class _SearchFailureState extends ConsumerWidget {
  const _SearchFailureState({required this.error});

  final Object error;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final presentation = _searchFailurePresentation(error);
    return DiscoveryMessageState(
      title: presentation.title,
      message: presentation.message,
      icon: presentation.icon,
      actionLabel: 'Retry',
      onAction: () => ref.read(catalogueSearchProvider.notifier).retry(),
    );
  }
}

({String title, String message, String refreshMessage, IconData icon})
_searchFailurePresentation(Object error) => switch (classifyDiscoveryFailure(
  error,
)) {
  DiscoveryFailureKind.offline => const (
    title: 'Search is offline',
    message: 'Check your connection, then try your search again.',
    refreshMessage: 'Couldn’t refresh while offline.',
    icon: Icons.cloud_off_rounded,
  ),
  DiscoveryFailureKind.timeout => const (
    title: 'Search is taking longer than usual',
    message: 'TOBY TV did not respond in time. Please try again.',
    refreshMessage: 'The refresh timed out.',
    icon: Icons.schedule_rounded,
  ),
  DiscoveryFailureKind.authentication => const (
    title: 'Search needs your sign-in',
    message: 'Your session could not be refreshed. Please try again.',
    refreshMessage: 'Your session needs to be refreshed.',
    icon: Icons.lock_outline_rounded,
  ),
  DiscoveryFailureKind.forbidden || DiscoveryFailureKind.missing => const (
    title: 'Search is unavailable',
    message: 'The catalogue cannot be searched right now. Please retry.',
    refreshMessage: 'These results couldn’t be refreshed.',
    icon: Icons.info_outline_rounded,
  ),
  DiscoveryFailureKind.rateLimited => const (
    title: 'Search is busy',
    message: 'Please wait a moment, then try again.',
    refreshMessage: 'Search is busy. Try again shortly.',
    icon: Icons.hourglass_top_rounded,
  ),
  DiscoveryFailureKind.server => const (
    title: 'Search is temporarily unavailable',
    message: 'The TOBY TV service needs a moment. Please retry.',
    refreshMessage: 'The service couldn’t refresh these results.',
    icon: Icons.cloud_queue_rounded,
  ),
  DiscoveryFailureKind.malformed || DiscoveryFailureKind.unexpected => const (
    title: 'Search could not be loaded',
    message: 'Please try again. If this continues, contact support.',
    refreshMessage: 'Couldn’t refresh these results.',
    icon: Icons.error_outline_rounded,
  ),
};

class _SearchLoading extends StatelessWidget {
  const _SearchLoading();

  @override
  Widget build(BuildContext context) => GridView.builder(
    padding: const EdgeInsets.all(AppSpacing.screenHorizontal),
    itemCount: 6,
    gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
      crossAxisCount: 2,
      mainAxisSpacing: AppSpacing.medium,
      crossAxisSpacing: AppSpacing.medium,
      childAspectRatio: .6,
    ),
    itemBuilder: (_, _) => DecoratedBox(
      decoration: BoxDecoration(
        color: context.tobyColors.elevatedSurface,
        borderRadius: BorderRadius.circular(AppRadius.medium),
      ),
    ),
  );
}
