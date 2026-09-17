import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_theme.dart';
import '../../../design_system/components/surfaces/toby_presentation.dart';
import '../../../design_system/tokens/app_radius.dart';
import '../../../design_system/tokens/app_spacing.dart';
import '../../catalogue/domain/catalogue_models.dart';
import '../../catalogue/presentation/widgets/catalogue_title_card.dart';
import '../../discovery/presentation/discovery_navigation.dart';
import '../application/mood_vibe_controller.dart';
import '../domain/mood_vibe_models.dart';

class MoodVibeHomeEntry extends StatelessWidget {
  const MoodVibeHomeEntry({required this.ownerKey, super.key});

  final String ownerKey;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(
      AppSpacing.screenHorizontal,
      0,
      AppSpacing.screenHorizontal,
      AppSpacing.large,
    ),
    child: Semantics(
      button: true,
      label: 'Explore movies by mood and vibe',
      child: InkWell(
        key: const ValueKey('home-mood-vibe-entry'),
        borderRadius: BorderRadius.circular(AppRadius.medium),
        onTap: () => Navigator.of(context).push<void>(
          MaterialPageRoute(
            builder: (_) => MoodVibeBrowserScreen(ownerKey: ownerKey),
          ),
        ),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: context.tobyColors.layeredSurface,
            borderRadius: BorderRadius.circular(AppRadius.medium),
            border: Border.all(
              color: context.tobyColors.outline.withValues(alpha: 0.82),
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: Row(
              children: [
                const Text('🌧️', style: TextStyle(fontSize: 25)),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'What are you in the mood for?',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 3),
                      Text(
                        'Find a movie by how you want it to feel.',
                        style: TextStyle(
                          color: context.tobyColors.secondaryText,
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                const Icon(Icons.chevron_right_rounded),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

class MoodVibeBrowserScreen extends ConsumerWidget {
  const MoodVibeBrowserScreen({required this.ownerKey, super.key});

  final String ownerKey;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final vocabulary = ref.watch(moodVibeVocabularyProvider(ownerKey));
    return TobyPresentation(
      builder: (context) {
        return Scaffold(
          appBar: AppBar(title: const Text('Mood & Vibes')),
          body: SafeArea(
            top: false,
            child: vocabulary.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (_, _) => _MoodMessage(
                icon: Icons.cloud_off_rounded,
                title: 'We couldn’t load your moods',
                message: 'Check your connection and try again.',
                actionLabel: 'Retry',
                onAction: () =>
                    ref.invalidate(moodVibeVocabularyProvider(ownerKey)),
              ),
              data: (items) => items.isEmpty
                  ? const _MoodMessage(
                      icon: Icons.nights_stay_outlined,
                      title: 'No moods are available yet',
                      message: 'Check back when the catalogue has more vibes.',
                    )
                  : LayoutBuilder(
                      builder: (context, constraints) {
                        final largeText =
                            MediaQuery.textScalerOf(context).scale(1) > 1.25;
                        final narrow = constraints.maxWidth < 400;
                        final compact = narrow || largeText;
                        final columns = compact
                            ? 1
                            : constraints.maxWidth >= 680
                            ? 3
                            : 2;
                        return CustomScrollView(
                          key: const PageStorageKey('mood-vibe-browser-grid'),
                          slivers: [
                            const SliverPadding(
                              padding: EdgeInsets.fromLTRB(24, 24, 24, 8),
                              sliver: SliverToBoxAdapter(
                                child: TobySectionIntro(
                                  eyebrow: 'Discover by feeling',
                                  title: 'What are you in the mood for?',
                                  description:
                                      'Choose the atmosphere. Find your next story.',
                                ),
                              ),
                            ),
                            SliverPadding(
                              padding: const EdgeInsets.fromLTRB(24, 0, 24, 32),
                              sliver: SliverGrid.builder(
                                gridDelegate:
                                    SliverGridDelegateWithFixedCrossAxisCount(
                                      crossAxisCount: columns,
                                      crossAxisSpacing: 12,
                                      mainAxisSpacing: 12,
                                      mainAxisExtent: largeText
                                          ? 220
                                          : narrow
                                          ? 138
                                          : 150,
                                    ),
                                itemCount: items.length,
                                itemBuilder: (context, index) => _VibeTile(
                                  vibe: items[index],
                                  onTap: () => Navigator.of(context).push<void>(
                                    MaterialPageRoute(
                                      builder: (_) => MoodVibeResultsScreen(
                                        ownerKey: ownerKey,
                                        initialVibe: items[index],
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        );
                      },
                    ),
            ),
          ),
        );
      },
    );
  }
}

class MoodVibeResultsScreen extends ConsumerWidget {
  const MoodVibeResultsScreen({
    required this.ownerKey,
    required this.initialVibe,
    this.onOpenTitle,
    super.key,
  });

  final String ownerKey;
  final MoodVibe initialVibe;
  final ValueChanged<CatalogueTitle>? onOpenTitle;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final key = MoodVibeResultsKey(ownerKey: ownerKey, vibeId: initialVibe.id);
    final state = ref.watch(moodVibeResultsProvider(key));
    final vibe = state.vibe ?? initialVibe;
    return TobyPresentation(
      builder: (context) {
        return Scaffold(
          appBar: AppBar(title: Text('${vibe.emoji} ${vibe.label}')),
          body: SafeArea(
            top: false,
            child: state.loading && state.items.isEmpty
                ? const Center(child: CircularProgressIndicator())
                : state.error != null && state.items.isEmpty
                ? _MoodMessage(
                    icon: Icons.movie_filter_outlined,
                    title: state.error!,
                    message: 'Try another mood or refresh this one.',
                    actionLabel: 'Retry',
                    onAction: () =>
                        ref.read(moodVibeResultsProvider(key).notifier).retry(),
                    secondaryLabel: 'Choose another mood',
                    onSecondary: () => Navigator.of(context).pop(),
                  )
                : state.items.isEmpty
                ? _MoodMessage(
                    icon: Icons.movie_filter_outlined,
                    title: 'Nothing matches this vibe right now.',
                    message: 'Try another mood.',
                    actionLabel: 'Choose another mood',
                    onAction: () => Navigator.of(context).pop(),
                  )
                : LayoutBuilder(
                    builder: (context, constraints) {
                      final columns = constraints.maxWidth >= 760
                          ? 4
                          : constraints.maxWidth >= 520
                          ? 3
                          : 2;
                      return CustomScrollView(
                        key: PageStorageKey(
                          'mood-vibe-results-$ownerKey-${initialVibe.id}',
                        ),
                        slivers: [
                          SliverToBoxAdapter(
                            child: Padding(
                              padding: const EdgeInsets.fromLTRB(
                                AppSpacing.screenHorizontal,
                                AppSpacing.medium,
                                AppSpacing.screenHorizontal,
                                AppSpacing.large,
                              ),
                              child: TobySectionIntro(
                                eyebrow: 'Your selected vibe',
                                title: vibe.label,
                                description:
                                    vibe.description ??
                                    'Movies chosen for this feeling.',
                              ),
                            ),
                          ),
                          SliverPadding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: AppSpacing.screenHorizontal,
                            ),
                            sliver: SliverGrid.builder(
                              key: const ValueKey('mood-vibe-results-grid'),
                              gridDelegate:
                                  SliverGridDelegateWithFixedCrossAxisCount(
                                    crossAxisCount: columns,
                                    crossAxisSpacing: 14,
                                    mainAxisSpacing: 18,
                                    childAspectRatio: 0.56,
                                  ),
                              itemCount: state.items.length,
                              itemBuilder: (context, index) {
                                final title = state.items[index];
                                return CatalogueTitleCard(
                                  title: title,
                                  onTap: () {
                                    final callback = onOpenTitle;
                                    if (callback != null) {
                                      callback(title);
                                      return;
                                    }
                                    openDiscoveryTitle(
                                      context,
                                      ref,
                                      title,
                                      showInitialMetadata: true,
                                    );
                                  },
                                );
                              },
                            ),
                          ),
                          SliverToBoxAdapter(
                            child: Padding(
                              padding: const EdgeInsets.fromLTRB(
                                AppSpacing.screenHorizontal,
                                AppSpacing.large,
                                AppSpacing.screenHorizontal,
                                AppSpacing.large,
                              ),
                              child: state.error != null
                                  ? Column(
                                      children: [
                                        Text(
                                          state.error!,
                                          textAlign: TextAlign.center,
                                          style: TextStyle(
                                            color: context
                                                .tobyColors
                                                .secondaryText,
                                          ),
                                        ),
                                        const SizedBox(
                                          height: AppSpacing.small,
                                        ),
                                        OutlinedButton(
                                          key: const ValueKey(
                                            'mood-vibe-load-more-retry',
                                          ),
                                          onPressed: () => ref
                                              .read(
                                                moodVibeResultsProvider(
                                                  key,
                                                ).notifier,
                                              )
                                              .loadMore(),
                                          child: const Text('Retry'),
                                        ),
                                      ],
                                    )
                                  : state.nextCursor == null
                                  ? const SizedBox(height: 12)
                                  : OutlinedButton(
                                      key: const ValueKey(
                                        'mood-vibe-load-more',
                                      ),
                                      onPressed: state.loadingMore
                                          ? null
                                          : () => ref
                                                .read(
                                                  moodVibeResultsProvider(
                                                    key,
                                                  ).notifier,
                                                )
                                                .loadMore(),
                                      child: state.loadingMore
                                          ? const SizedBox.square(
                                              dimension: 20,
                                              child: CircularProgressIndicator(
                                                strokeWidth: 2,
                                              ),
                                            )
                                          : const Text('Load more'),
                                    ),
                            ),
                          ),
                        ],
                      );
                    },
                  ),
          ),
        );
      },
    );
  }
}

class _VibeTile extends StatelessWidget {
  const _VibeTile({required this.vibe, required this.onTap});

  final MoodVibe vibe;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkWell(
    key: ValueKey('mood-vibe-${vibe.id}'),
    borderRadius: BorderRadius.circular(AppRadius.medium),
    onTap: onTap,
    child: DecoratedBox(
      decoration: BoxDecoration(
        color: context.tobyColors.layeredSurface,
        borderRadius: BorderRadius.circular(AppRadius.medium),
      ),
      child: Padding(
        padding: const EdgeInsets.all(15),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Row(
              children: [
                Text(vibe.emoji, style: const TextStyle(fontSize: 27)),
                const Spacer(),
                Icon(
                  Icons.north_east_rounded,
                  size: 17,
                  color: context.tobyColors.secondaryText,
                ),
              ],
            ),
            const SizedBox(height: 9),
            Text(
              vibe.label,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.titleSmall,
            ),
            if (vibe.description case final description?) ...[
              const SizedBox(height: 5),
              Text(
                description,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: context.tobyColors.secondaryText,
                ),
              ),
            ],
          ],
        ),
      ),
    ),
  );
}

class _MoodMessage extends StatelessWidget {
  const _MoodMessage({
    required this.icon,
    required this.title,
    required this.message,
    this.actionLabel,
    this.onAction,
    this.secondaryLabel,
    this.onSecondary,
  });

  final IconData icon;
  final String title;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;
  final String? secondaryLabel;
  final VoidCallback? onSecondary;

  @override
  Widget build(BuildContext context) => Center(
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpacing.large),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 380),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 52, color: context.tobyColors.secondaryText),
            const SizedBox(height: AppSpacing.medium),
            Text(
              title,
              textAlign: TextAlign.center,
              style: Theme.of(
                context,
              ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: AppSpacing.small),
            Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(color: context.tobyColors.secondaryText),
            ),
            if (actionLabel != null && onAction != null) ...[
              const SizedBox(height: AppSpacing.large),
              FilledButton(onPressed: onAction, child: Text(actionLabel!)),
            ],
            if (secondaryLabel != null && onSecondary != null)
              TextButton(onPressed: onSecondary, child: Text(secondaryLabel!)),
          ],
        ),
      ),
    ),
  );
}
