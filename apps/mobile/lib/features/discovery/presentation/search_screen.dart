import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_theme.dart';
import '../../../design_system/components/surfaces/toby_presentation.dart';
import '../../../design_system/tokens/app_radius.dart';
import '../../../design_system/tokens/app_spacing.dart';
import '../../catalogue/domain/catalogue_models.dart';
import '../../catalogue/presentation/widgets/catalogue_artwork.dart';
import '../application/discovery_controller.dart';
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

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    super.dispose();
  }

  void _queueSearch(String value) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () {
      if (mounted) _search(value);
    });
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
                      AppSpacing.large,
                      AppSpacing.screenHorizontal,
                      AppSpacing.small,
                    ),
                    child: const TobySectionIntro(
                      eyebrow: 'Search',
                      title: 'Search TOBY TV',
                      description:
                          'Find movies and series in the available catalogue.',
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.screenHorizontal,
                    ),
                    child: TextField(
                      key: const ValueKey('catalogue-search-field'),
                      controller: _controller,
                      onChanged: _queueSearch,
                      onSubmitted: _search,
                      textInputAction: TextInputAction.search,
                      maxLength: 100,
                      decoration: InputDecoration(
                        counterText: '',
                        hintText: 'Search movies and series',
                        prefixIcon: const Icon(Icons.search_rounded),
                        suffixIcon: _controller.text.isEmpty
                            ? null
                            : IconButton(
                                key: const ValueKey('catalogue-search-clear'),
                                tooltip: 'Clear search',
                                onPressed: () {
                                  _controller.clear();
                                  setState(() {});
                                  _search('');
                                },
                                icon: const Icon(Icons.close_rounded),
                              ),
                        filled: true,
                        fillColor: context.tobyColors.elevatedSurface,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(AppRadius.medium),
                          borderSide: BorderSide.none,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.screenHorizontal,
                    ),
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
                  const SizedBox(height: 8),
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
      setState(() => _kind = kind);
      _search(_controller.text);
    },
  );

  Widget _body(AsyncValue<SearchState> search) => search.when(
    loading: () => const _SearchLoading(),
    error: (_, _) => DiscoveryMessageState(
      title: 'We couldn’t load these titles',
      message: 'Check your connection, then try your search again.',
      icon: Icons.cloud_off_rounded,
      actionLabel: 'Retry',
      onAction: () => ref.read(catalogueSearchProvider.notifier).retry(),
    ),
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
              onRetry: () => ref.read(catalogueSearchProvider.notifier).retry(),
            ),
          Expanded(
            child: ListView.separated(
              key: const ValueKey('catalogue-search-results'),
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.screenHorizontal,
                8,
                AppSpacing.screenHorizontal,
                110,
              ),
              itemCount:
                  state.items.length + (state.nextCursor == null ? 0 : 1),
              separatorBuilder: (_, _) => const SizedBox(height: 10),
              itemBuilder: (context, index) {
                if (index == state.items.length) {
                  return Center(
                    child: TextButton(
                      onPressed: state.isLoadingMore
                          ? null
                          : () => ref
                                .read(catalogueSearchProvider.notifier)
                                .loadMore(),
                      child: Text(
                        state.isLoadingMore ? 'Loading…' : 'More results',
                      ),
                    ),
                  );
                }
                final title = state.items[index];
                return SizedBox(
                  height: 132,
                  child: DiscoveryTitleTile(
                    title: title,
                    wide: true,
                    onTap: () => openDiscoveryTitle(context, ref, title),
                  ),
                );
              },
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
        const Text(
          'Recent searches',
          style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        for (final query in _recentSearches)
          ListTile(
            leading: const Icon(Icons.history_rounded),
            title: Text(query),
            onTap: () {
              _controller.text = query;
              _controller.selection = TextSelection.collapsed(
                offset: query.length,
              );
              _search(query);
            },
          ),
      ],
    );
  }
}

class _SearchRefreshFailure extends StatelessWidget {
  const _SearchRefreshFailure({required this.onRetry});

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
        const Expanded(child: Text('Couldn’t refresh these results.')),
        TextButton(onPressed: onRetry, child: const Text('Retry')),
      ],
    ),
  );
}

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
