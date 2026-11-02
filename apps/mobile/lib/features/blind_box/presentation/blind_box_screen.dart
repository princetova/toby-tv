import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_theme.dart';
import '../../../design_system/components/surfaces/toby_presentation.dart';
import '../../../design_system/tokens/app_spacing.dart';
import '../../catalogue/domain/catalogue_models.dart';
import '../../catalogue/presentation/widgets/catalogue_artwork.dart';
import '../../discovery/presentation/discovery_navigation.dart';
import '../application/blind_box_controller.dart';
import '../domain/blind_box_models.dart';

typedef BlindBoxTitleAction = Future<void> Function(CatalogueTitle title);

class BlindBoxScreen extends ConsumerWidget {
  const BlindBoxScreen({
    required this.profileId,
    this.onPlay,
    this.onViewDetails,
    super.key,
  });

  final String profileId;
  final BlindBoxTitleAction? onPlay;
  final BlindBoxTitleAction? onViewDetails;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(blindBoxProvider(profileId));
    final controller = ref.read(blindBoxProvider(profileId).notifier);
    return TobyPresentation(
      builder: (context) {
        return Scaffold(
          appBar: AppBar(title: const Text('Blind Box')),
          body: SafeArea(
            key: const ValueKey('blind-box-body'),
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 240),
              switchInCurve: Curves.easeOutCubic,
              switchOutCurve: Curves.easeInCubic,
              child: state.mood == null
                  ? _MoodPicker(onSelected: controller.select)
                  : state.loading
                  ? _Opening(mood: state.mood!)
                  : state.error != null
                  ? _ErrorState(
                      message: state.error!,
                      onRetry: controller.shuffle,
                      onChooseAnother: controller.chooseAnotherMood,
                    )
                  : state.pick?.item == null
                  ? _EmptyState(
                      onChooseAnother: controller.chooseAnotherMood,
                      onSurprise: () =>
                          controller.select(BlindBoxMood.surprise),
                    )
                  : _Reveal(
                      title: state.pick!.item!,
                      mood: state.mood!,
                      onShuffle: controller.shuffle,
                      onPlay: () => _play(context, ref, state.pick!.item!),
                      onDetails: () =>
                          _details(context, ref, state.pick!.item!),
                    ),
            ),
          ),
        );
      },
    );
  }

  Future<void> _play(
    BuildContext context,
    WidgetRef ref,
    CatalogueTitle title,
  ) => onPlay?.call(title) ?? playDiscoveryTitle(context, ref, title);

  Future<void> _details(
    BuildContext context,
    WidgetRef ref,
    CatalogueTitle title,
  ) =>
      onViewDetails?.call(title) ??
      openDiscoveryTitle(context, ref, title, showInitialMetadata: true);
}

class _MoodPicker extends StatelessWidget {
  const _MoodPicker({required this.onSelected});

  final ValueChanged<BlindBoxMood> onSelected;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      const padding = AppSpacing.large;
      final minimumHeight = constraints.maxHeight > padding * 2
          ? constraints.maxHeight - padding * 2
          : 0.0;
      return SingleChildScrollView(
        key: const ValueKey('blind-box-moods'),
        padding: const EdgeInsets.all(padding),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: minimumHeight),
          child: Center(
            child: Column(
              key: const ValueKey('blind-box-mood-group'),
              mainAxisSize: MainAxisSize.min,
              children: [
                const _MysteryMark(),
                const SizedBox(height: AppSpacing.medium),
                Text(
                  'Pick a feeling',
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'We’ll find one playable movie for your vibe.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: context.tobyColors.secondaryText),
                ),
                const SizedBox(height: AppSpacing.large),
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    for (final mood in BlindBoxMood.values)
                      ActionChip(
                        key: ValueKey('blind-box-mood-${mood.apiValue}'),
                        avatar: Text(mood.emoji),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 12,
                        ),
                        backgroundColor: context.tobyColors.layeredSurface,
                        side: BorderSide.none,
                        label: Text(mood.label),
                        onPressed: () => onSelected(mood),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
}

class _MysteryMark extends StatelessWidget {
  const _MysteryMark();

  @override
  Widget build(BuildContext context) => Container(
    width: 112,
    height: 112,
    decoration: BoxDecoration(
      color: context.tobyColors.layeredSurface,
      borderRadius: BorderRadius.circular(28),
    ),
    child: Icon(
      Icons.card_giftcard_rounded,
      size: 52,
      color: Theme.of(context).colorScheme.primary,
    ),
  );
}

class _Opening extends StatelessWidget {
  const _Opening({required this.mood});

  final BlindBoxMood mood;

  @override
  Widget build(BuildContext context) => Center(
    key: const ValueKey('blind-box-loading'),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Text('🎁', style: TextStyle(fontSize: 72)),
        const SizedBox(height: 18),
        const CircularProgressIndicator(),
        const SizedBox(height: 14),
        Text('Opening the ${mood.label} box…'),
      ],
    ),
  );
}

class _Reveal extends StatelessWidget {
  const _Reveal({
    required this.title,
    required this.mood,
    required this.onShuffle,
    required this.onPlay,
    required this.onDetails,
  });

  final CatalogueTitle title;
  final BlindBoxMood mood;
  final VoidCallback onShuffle;
  final VoidCallback onPlay;
  final VoidCallback onDetails;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      const padding = AppSpacing.large;
      final minimumHeight = constraints.maxHeight > padding * 2
          ? constraints.maxHeight - padding * 2
          : 0.0;
      return SingleChildScrollView(
        key: ValueKey('blind-box-reveal-${title.id}'),
        padding: const EdgeInsets.all(padding),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: minimumHeight),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                key: const ValueKey('blind-box-reveal-group'),
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Text(
                    '${mood.emoji}  Your pick is…',
                    style: Theme.of(
                      context,
                    ).textTheme.labelLarge?.copyWith(letterSpacing: 1.2),
                  ),
                  const SizedBox(height: AppSpacing.medium),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 230),
                    child: AspectRatio(
                      aspectRatio: CatalogueArtworkVariant.poster.aspectRatio,
                      child: CatalogueArtwork(
                        reference: title.posterRef,
                        expiresAt: title.posterArtworkExpiresAt,
                        borderRadius: 16,
                        cropIndex: title.id.hashCode,
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.large),
                  Text(
                    title.title.toUpperCase(),
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    _metadata(title),
                    textAlign: TextAlign.center,
                    style: TextStyle(color: context.tobyColors.secondaryText),
                  ),
                  const SizedBox(height: AppSpacing.large),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 280),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        FilledButton.icon(
                          key: const ValueKey('blind-box-play'),
                          onPressed: onPlay,
                          icon: const Icon(Icons.play_arrow_rounded),
                          label: const Text('Play the Pick'),
                        ),
                        TextButton(
                          key: const ValueKey('blind-box-details'),
                          onPressed: onDetails,
                          child: const Text('View Details'),
                        ),
                        TextButton.icon(
                          key: const ValueKey('blind-box-shuffle'),
                          onPressed: onShuffle,
                          icon: const Icon(Icons.shuffle_rounded),
                          label: const Text('Shuffle Again'),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    },
  );

  static String _metadata(CatalogueTitle title) {
    final genre = title.genres.isEmpty ? 'Movie' : title.genres.first.name;
    final runtime = title.runtimeMinutes;
    if (runtime == null) return genre;
    final hours = runtime ~/ 60;
    final minutes = runtime % 60;
    return '$genre • ${hours > 0 ? '${hours}h ' : ''}${minutes}m';
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.onChooseAnother, required this.onSurprise});

  final VoidCallback onChooseAnother;
  final VoidCallback onSurprise;

  @override
  Widget build(BuildContext context) => Center(
    key: const ValueKey('blind-box-empty'),
    child: Padding(
      padding: const EdgeInsets.all(AppSpacing.large),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text('🎁', style: TextStyle(fontSize: 64)),
          const Text('Nothing in this box right now.'),
          const Text('Try another vibe.'),
          const SizedBox(height: 16),
          OutlinedButton(
            onPressed: onChooseAnother,
            child: const Text('Choose another mood'),
          ),
          TextButton(onPressed: onSurprise, child: const Text('Surprise me')),
        ],
      ),
    ),
  );
}

class _ErrorState extends StatelessWidget {
  const _ErrorState({
    required this.message,
    required this.onRetry,
    required this.onChooseAnother,
  });

  final String message;
  final VoidCallback onRetry;
  final VoidCallback onChooseAnother;

  @override
  Widget build(BuildContext context) => Center(
    key: const ValueKey('blind-box-error'),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(message),
        TextButton(onPressed: onRetry, child: const Text('Retry')),
        TextButton(
          onPressed: onChooseAnother,
          child: const Text('Choose another mood'),
        ),
      ],
    ),
  );
}
