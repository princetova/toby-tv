import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_theme.dart';
import '../../../design_system/tokens/app_spacing.dart';
import '../../catalogue/domain/catalogue_models.dart';
import '../../catalogue/presentation/catalogue_browse_screen.dart';
import '../../catalogue/presentation/widgets/catalogue_artwork.dart';
import '../../catalogue/presentation/widgets/catalogue_home_widgets.dart';
import '../../profile/domain/viewing_profile.dart';
import '../../notifications/presentation/notification_bell.dart';
import '../../blind_box/presentation/blind_box_screen.dart';
import '../../mood_vibes/presentation/mood_vibe_discovery_screen.dart';
import '../application/discovery_controller.dart';
import '../data/discovery_repository.dart';
import '../domain/discovery_models.dart';
import 'discovery_navigation.dart';
import 'widgets/discovery_widgets.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({
    required this.profile,
    required this.onShowMyList,
    required this.onShowContinueWatching,
    this.onShowCategories,
    super.key,
  });

  final ViewingProfile profile;
  final VoidCallback onShowMyList;
  final VoidCallback onShowContinueWatching;
  final VoidCallback? onShowCategories;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final discovery = ref.watch(homeDiscoveryProvider);
    return Material(
      key: const ValueKey('home-theme-surface'),
      color: context.tobyColors.pageBackground,
      child: CatalogueArtworkRefreshScope(
        onRetry: () => ref.read(homeDiscoveryProvider.notifier).retry(),
        child: discovery.when(
          loading: () => const DiscoveryLoadingState(),
          error: (error, _) => _HomeFailureState(error: error),
          data: (value) => _HomeContent(
            profile: profile,
            discovery: value,
            onShowMyList: onShowMyList,
            onShowContinueWatching: onShowContinueWatching,
            onShowCategories: onShowCategories,
          ),
        ),
      ),
    );
  }
}

class _HomeFailureState extends ConsumerWidget {
  const _HomeFailureState({required this.error});

  final Object error;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final kind = classifyDiscoveryFailure(error);
    final presentation = switch (kind) {
      DiscoveryFailureKind.offline => const (
        title: 'Home is offline',
        message: 'Check your connection and try loading TOBY TV again.',
        icon: Icons.cloud_off_rounded,
      ),
      DiscoveryFailureKind.timeout => const (
        title: 'Home is taking longer than usual',
        message: 'TOBY TV did not respond in time. Please try again.',
        icon: Icons.schedule_rounded,
      ),
      DiscoveryFailureKind.authentication => const (
        title: 'Home needs your sign-in',
        message: 'Your session could not be refreshed. Please try again.',
        icon: Icons.lock_outline_rounded,
      ),
      DiscoveryFailureKind.forbidden || DiscoveryFailureKind.missing => const (
        title: 'Home is unavailable',
        message: 'This catalogue cannot be opened right now. Please retry.',
        icon: Icons.info_outline_rounded,
      ),
      DiscoveryFailureKind.rateLimited => const (
        title: 'Home is busy',
        message: 'Please wait a moment, then try again.',
        icon: Icons.hourglass_top_rounded,
      ),
      DiscoveryFailureKind.server => const (
        title: 'Home is temporarily unavailable',
        message: 'The TOBY TV service needs a moment. Please retry.',
        icon: Icons.cloud_queue_rounded,
      ),
      DiscoveryFailureKind.malformed ||
      DiscoveryFailureKind.unexpected => const (
        title: 'Home could not be loaded',
        message: 'Please try again. If this continues, contact support.',
        icon: Icons.error_outline_rounded,
      ),
    };
    return DiscoveryMessageState(
      title: presentation.title,
      message: presentation.message,
      icon: presentation.icon,
      actionLabel: 'Retry',
      onAction: () => ref.read(homeDiscoveryProvider.notifier).retry(),
    );
  }
}

class _HomeContent extends ConsumerWidget {
  const _HomeContent({
    required this.profile,
    required this.discovery,
    required this.onShowMyList,
    required this.onShowContinueWatching,
    required this.onShowCategories,
  });

  final ViewingProfile profile;
  final HomeDiscovery discovery;
  final VoidCallback onShowMyList;
  final VoidCallback onShowContinueWatching;
  final VoidCallback? onShowCategories;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final featured = discovery.featured;
    final palette = catalogueArtworkPalette(
      variant: CatalogueArtworkVariant.backdrop,
      seed: featured?.id.hashCode ?? 0,
    );
    if (featured == null) {
      return DiscoveryMessageState(
        title: 'Your home is ready for stories',
        message: 'Published movies and series will appear here.',
        icon: Icons.live_tv_rounded,
        actionLabel: 'Refresh',
        onAction: () => ref.read(homeDiscoveryProvider.notifier).retry(),
      );
    }
    final colors = context.tobyColors;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color.alphaBlend(
              palette.first.withValues(alpha: isDark ? 0.42 : 0.08),
              colors.pageBackground,
            ),
            colors.pageBackground,
          ],
          stops: const [0, 0.52],
        ),
      ),
      child: SafeArea(
        bottom: false,
        child: CustomScrollView(
          key: const ValueKey('discovery-home-scroll'),
          slivers: [
            SliverToBoxAdapter(child: _header(context)),
            SliverToBoxAdapter(
              child: Align(
                alignment: Alignment.topCenter,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    maxWidth: AppSpacing.contentMaxWidth,
                  ),
                  child: LayoutBuilder(
                    builder: (context, constraints) => Padding(
                      padding: EdgeInsets.fromLTRB(
                        constraints.maxWidth >= 960
                            ? AppSpacing.desktopHorizontal
                            : AppSpacing.screenHorizontal,
                        AppSpacing.small,
                        constraints.maxWidth >= 960
                            ? AppSpacing.desktopHorizontal
                            : AppSpacing.screenHorizontal,
                        AppSpacing.extraLarge,
                      ),
                      child: CatalogueFeaturedHero(
                        title: featured,
                        isInMyList: discovery.containsInMyList(featured.id),
                        onOpen: () => openDiscoveryTitle(
                          context,
                          ref,
                          featured,
                          showInitialMetadata: true,
                        ),
                        onPlay: () =>
                            playDiscoveryTitle(context, ref, featured),
                        onMyList: () => _toggleMyList(context, ref, featured),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            SliverToBoxAdapter(child: MoodVibeHomeEntry(ownerKey: profile.id)),
            if (discovery.continueWatching.isNotEmpty)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.only(bottom: AppSpacing.large),
                  child: ContinueWatchingRail(
                    items: discovery.continueWatching,
                    onSeeAll: onShowContinueWatching,
                    onSelected: (item) => playDiscoveryTitle(
                      context,
                      ref,
                      item.title,
                      initialProgress: item,
                    ),
                  ),
                ),
              ),
            SliverList.builder(
              itemCount: discovery.rails.length,
              itemBuilder: (context, index) {
                final rail = discovery.rails[index];
                return Padding(
                  padding: const EdgeInsets.only(bottom: AppSpacing.large),
                  child: CatalogueHomeRail(
                    title: rail.title,
                    titles: rail.items,
                    presentationIndex: index,
                    onSeeAll: rail.key == 'my-list' ? onShowMyList : null,
                    onSelected: (title) => openDiscoveryTitle(
                      context,
                      ref,
                      title,
                      showInitialMetadata: true,
                    ),
                  ),
                );
              },
            ),
            const SliverToBoxAdapter(child: SizedBox(height: 110)),
          ],
        ),
      ),
    );
  }

  Widget _header(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final isDesktop = constraints.maxWidth >= 960;
      final horizontal = isDesktop
          ? AppSpacing.desktopHorizontal
          : AppSpacing.screenHorizontal;
      final actions = [
        HomeNotificationBell(profileId: profile.id),
        IconButton(
          key: const ValueKey('home-blind-box'),
          tooltip: 'Blind Box',
          onPressed: () => Navigator.of(context).push<void>(
            MaterialPageRoute(
              builder: (_) => BlindBoxScreen(profileId: profile.id),
            ),
          ),
          icon: const Text('🎁', style: TextStyle(fontSize: 22)),
        ),
      ];
      return Padding(
        padding: EdgeInsets.fromLTRB(
          horizontal,
          AppSpacing.medium,
          horizontal,
          AppSpacing.small,
        ),
        child: isDesktop
            ? Row(
                children: [
                  Text('Home', style: Theme.of(context).textTheme.titleLarge),
                  const Spacer(),
                  ...actions,
                ],
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const TobyHomeBrand(),
                      const SizedBox(width: 9),
                      Expanded(
                        child: Text(
                          'Home',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                      ),
                      ...actions,
                    ],
                  ),
                  const SizedBox(height: AppSpacing.medium),
                  Wrap(
                    spacing: AppSpacing.small,
                    runSpacing: AppSpacing.small,
                    children: [
                      OutlinedButton(
                        onPressed: () => Navigator.of(context).push<void>(
                          MaterialPageRoute(
                            builder: (_) => CatalogueBrowseScreen(
                              profile: profile,
                              initialMoviesOnly: true,
                            ),
                          ),
                        ),
                        child: const Text('Movies'),
                      ),
                      OutlinedButton.icon(
                        key: const ValueKey('home-categories-button'),
                        onPressed:
                            onShowCategories ??
                            () => Navigator.of(context).push<void>(
                              MaterialPageRoute(
                                builder: (_) => CatalogueBrowseScreen(
                                  profile: profile,
                                  initialShowCategories: true,
                                ),
                              ),
                            ),
                        icon: const Icon(
                          Icons.keyboard_arrow_down_rounded,
                          size: 18,
                        ),
                        label: const Text('Categories'),
                      ),
                    ],
                  ),
                ],
              ),
      );
    },
  );

  Future<void> _toggleMyList(
    BuildContext context,
    WidgetRef ref,
    CatalogueTitle title,
  ) async {
    try {
      await ref.read(homeDiscoveryProvider.notifier).toggleMyList(title);
    } catch (_) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Couldn’t update My List. Try again.')),
      );
    }
  }
}
