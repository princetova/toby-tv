import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../design_system/components/branding/toby_wordmark.dart';
import '../../../design_system/tokens/app_colors.dart';
import '../../../design_system/tokens/app_spacing.dart';
import '../../profile/domain/viewing_profile.dart';
import '../../profile/presentation/widgets/profile_avatar.dart';
import '../application/catalogue_controller.dart';
import '../domain/catalogue_models.dart';
import 'movie_details_screen.dart';
import 'series_details_screen.dart';
import 'widgets/catalogue_states.dart';
import 'widgets/catalogue_title_card.dart';

class CatalogueBrowseScreen extends ConsumerWidget {
  const CatalogueBrowseScreen({required this.profile, super.key});
  final ViewingProfile profile;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final catalogue = ref.watch(catalogueControllerProvider);
    return Material(
      color: Colors.black,
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.screenHorizontal,
                AppSpacing.medium,
                AppSpacing.screenHorizontal,
                AppSpacing.small,
              ),
              child: Row(
                children: [
                  const TobyWordmark(width: 96),
                  const Spacer(),
                  ProfileAvatar(
                    name: profile.name,
                    size: 42,
                    showBorder: false,
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.screenHorizontal,
                AppSpacing.medium,
                AppSpacing.screenHorizontal,
                0,
              ),
              child: Text(
                'Explore',
                style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.5,
                ),
              ),
            ),
            Expanded(
              child: catalogue.when(
                loading: CatalogueLoadingState.new,
                error: (_, _) => CatalogueErrorState(
                  onRetry: () =>
                      ref.read(catalogueControllerProvider.notifier).retry(),
                ),
                data: (state) => _CatalogueContent(state: state),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CatalogueContent extends ConsumerWidget {
  const _CatalogueContent({required this.state});
  final CatalogueState state;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final controller = ref.read(catalogueControllerProvider.notifier);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          height: 54,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.screenHorizontal,
              vertical: AppSpacing.small,
            ),
            children: [
              _FilterChip(
                label: 'All',
                selected: state.filter.kind == null,
                onSelected: () => controller.selectKind(null),
              ),
              for (final kind in CatalogueKind.values)
                _FilterChip(
                  label: kind.label,
                  selected: state.filter.kind == kind,
                  onSelected: () => controller.selectKind(kind),
                ),
            ],
          ),
        ),
        if (state.genres.isNotEmpty)
          SizedBox(
            height: 48,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.screenHorizontal,
                vertical: 4,
              ),
              children: [
                _FilterChip(
                  label: 'All genres',
                  selected: state.filter.genre == null,
                  compact: true,
                  onSelected: () => controller.selectGenre(null),
                ),
                for (final genre in state.genres)
                  _FilterChip(
                    label: genre.name,
                    selected: state.filter.genre == genre.slug,
                    compact: true,
                    onSelected: () => controller.selectGenre(genre.slug),
                  ),
              ],
            ),
          ),
        Expanded(
          child: state.items.isEmpty
              ? CatalogueEmptyState(
                  onClearFilters: () => controller.selectKind(null),
                )
              : LayoutBuilder(
                  builder: (context, constraints) {
                    final columns = constraints.maxWidth >= 1000
                        ? 6
                        : constraints.maxWidth >= 720
                        ? 4
                        : constraints.maxWidth < 350
                        ? 2
                        : 2;
                    return GridView.builder(
                      key: const ValueKey('catalogue-grid'),
                      padding: const EdgeInsets.fromLTRB(
                        AppSpacing.screenHorizontal,
                        AppSpacing.small,
                        AppSpacing.screenHorizontal,
                        AppSpacing.extraLarge,
                      ),
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: columns,
                        childAspectRatio: constraints.maxWidth < 350
                            ? 0.54
                            : 0.58,
                        crossAxisSpacing: 14,
                        mainAxisSpacing: 20,
                      ),
                      itemCount:
                          state.items.length +
                          (state.nextCursor == null ? 0 : 1),
                      itemBuilder: (context, index) {
                        if (index == state.items.length) {
                          return Center(
                            child: state.isLoadingMore
                                ? const CircularProgressIndicator()
                                : OutlinedButton(
                                    key: const ValueKey('catalogue-load-more'),
                                    onPressed: () async {
                                      try {
                                        await controller.loadMore();
                                      } catch (_) {
                                        if (context.mounted) {
                                          ScaffoldMessenger.of(
                                            context,
                                          ).showSnackBar(
                                            const SnackBar(
                                              content: Text(
                                                'Couldn’t load more titles. Try again.',
                                              ),
                                            ),
                                          );
                                        }
                                      }
                                    },
                                    child: const Text('Load more'),
                                  ),
                          );
                        }
                        final title = state.items[index];
                        return CatalogueTitleCard(
                          title: title,
                          onTap: () => Navigator.of(context).push<void>(
                            MaterialPageRoute(
                              builder: (_) => title.kind == CatalogueKind.movie
                                  ? MovieDetailsScreen(slug: title.slug)
                                  : SeriesDetailsScreen(slug: title.slug),
                            ),
                          ),
                        );
                      },
                    );
                  },
                ),
        ),
      ],
    );
  }
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({
    required this.label,
    required this.selected,
    required this.onSelected,
    this.compact = false,
  });

  final String label;
  final bool selected;
  final VoidCallback onSelected;
  final bool compact;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(right: AppSpacing.small),
    child: ChoiceChip(
      label: Text(label),
      selected: selected,
      onSelected: (_) => onSelected(),
      visualDensity: compact ? VisualDensity.compact : VisualDensity.standard,
      selectedColor: AppColors.brandBlue,
      backgroundColor: const Color(0xFF171B25),
      side: BorderSide(
        color: selected ? AppColors.brandBlue : AppColors.outline,
      ),
      labelStyle: TextStyle(
        color: Colors.white,
        fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
      ),
      showCheckmark: false,
    ),
  );
}
