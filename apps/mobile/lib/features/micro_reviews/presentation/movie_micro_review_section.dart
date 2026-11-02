import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_theme.dart';
import '../../../design_system/tokens/app_spacing.dart';
import '../../auth/domain/auth_models.dart';
import '../application/micro_review_controller.dart';
import '../domain/micro_review_models.dart';

class MovieMicroReviewSection extends ConsumerWidget {
  const MovieMicroReviewSection({required this.titleId, super.key});

  final String titleId;

  @override
  Widget build(BuildContext context, WidgetRef ref) =>
      _MicroReviewSection(titleId: titleId);
}

class EpisodeMicroReviewSection extends ConsumerWidget {
  const EpisodeMicroReviewSection({required this.episodeId, super.key});

  final String episodeId;

  @override
  Widget build(BuildContext context, WidgetRef ref) =>
      _MicroReviewSection(episodeId: episodeId);
}

class _MicroReviewSection extends ConsumerWidget {
  const _MicroReviewSection({this.titleId, this.episodeId});

  final String? titleId;
  final String? episodeId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ownerKey = ref.watch(microReviewOwnerProvider);
    if (ownerKey == null) return const SizedBox.shrink();
    final isEpisode = episodeId != null;
    final summary = isEpisode
        ? ref.watch(
            episodeMicroReviewProvider(
              EpisodeMicroReviewKey(episodeId: episodeId!, ownerKey: ownerKey),
            ),
          )
        : ref.watch(
            movieMicroReviewProvider(
              MovieMicroReviewKey(titleId: titleId!, ownerKey: ownerKey),
            ),
          );
    Future<void> retry() => isEpisode
        ? ref
              .read(
                episodeMicroReviewProvider(
                  EpisodeMicroReviewKey(
                    episodeId: episodeId!,
                    ownerKey: ownerKey,
                  ),
                ).notifier,
              )
              .retry()
        : ref
              .read(
                movieMicroReviewProvider(
                  MovieMicroReviewKey(titleId: titleId!, ownerKey: ownerKey),
                ).notifier,
              )
              .retry();
    Future<void> replace(Set<String> tagIds) => isEpisode
        ? ref
              .read(
                episodeMicroReviewProvider(
                  EpisodeMicroReviewKey(
                    episodeId: episodeId!,
                    ownerKey: ownerKey,
                  ),
                ).notifier,
              )
              .replace(tagIds)
        : ref
              .read(
                movieMicroReviewProvider(
                  MovieMicroReviewKey(titleId: titleId!, ownerKey: ownerKey),
                ).notifier,
              )
              .replace(tagIds);
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.extraLarge),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                flex: 3,
                child: Text(
                  'VIEWER VIBES',
                  style: Theme.of(context).textTheme.labelLarge?.copyWith(
                    color: Theme.of(context).colorScheme.primary,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.2,
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.small),
              Expanded(
                flex: 2,
                child: Divider(color: context.tobyColors.outline),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.compact),
          Text(
            'Quick reactions from people who watched it.',
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: context.tobyColors.secondaryText,
            ),
          ),
          const SizedBox(height: AppSpacing.compact),
          summary.when(
            loading: () => const LinearProgressIndicator(
              key: ValueKey('micro-review-loading'),
              minHeight: 2,
            ),
            error: (_, _) => Row(
              key: const ValueKey('micro-review-error'),
              children: [
                const Expanded(
                  child: Text('Community reactions are unavailable.'),
                ),
                TextButton(onPressed: retry, child: const Text('Retry')),
              ],
            ),
            data: (value) => _Summary(
              value: value,
              onOpen: () => _openPicker(context, value, replace, isEpisode),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _openPicker(
    BuildContext context,
    MovieMicroReviewSummary summary,
    Future<void> Function(Set<String> tagIds) replace,
    bool isEpisode,
  ) async {
    if (!summary.eligible && summary.selectedTagIds.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            isEpisode
                ? 'Watch at least 10 minutes or 20% of this episode before sharing your vibe.'
                : 'Watch at least 10 minutes or 20% of the movie before sharing your vibe.',
          ),
        ),
      );
      return;
    }
    final selected = {...summary.selectedTagIds};
    String? selectionError;
    var submitting = false;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, setSheetState) => SafeArea(
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              20,
              20,
              20,
              20 + MediaQuery.viewInsetsOf(context).bottom,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'What did you think?',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 4),
                const Text('Choose up to 3'),
                const SizedBox(height: 16),
                Flexible(
                  child: SingleChildScrollView(
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final tag in summary.activeTags)
                          FilterChip(
                            key: ValueKey('micro-review-tag-${tag.id}'),
                            label: Text('${tag.emoji} ${tag.label}'),
                            selected: selected.contains(tag.id),
                            onSelected: submitting
                                ? null
                                : (enabled) {
                                    setSheetState(() {
                                      selectionError = null;
                                      if (!enabled) {
                                        selected.remove(tag.id);
                                      } else if (selected.length >= 3) {
                                        selectionError =
                                            'You can choose up to 3 tags.';
                                      } else {
                                        selected.add(tag.id);
                                      }
                                    });
                                  },
                          ),
                      ],
                    ),
                  ),
                ),
                if (selectionError != null) ...[
                  const SizedBox(height: 10),
                  Text(
                    selectionError!,
                    key: const ValueKey('micro-review-selection-error'),
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                Row(
                  children: [
                    TextButton(
                      onPressed: submitting
                          ? null
                          : () => setSheetState(() {
                              selected.clear();
                              selectionError = null;
                            }),
                      child: const Text('Clear all'),
                    ),
                    const Spacer(),
                    FilledButton(
                      key: const ValueKey('submit-micro-review'),
                      onPressed: submitting
                          ? null
                          : () async {
                              setSheetState(() {
                                submitting = true;
                                selectionError = null;
                              });
                              try {
                                await replace(selected);
                                if (sheetContext.mounted) {
                                  Navigator.of(sheetContext).pop();
                                }
                              } catch (error) {
                                if (!sheetContext.mounted) return;
                                setSheetState(() {
                                  submitting = false;
                                  selectionError = error is AuthApiException
                                      ? error.message
                                      : 'Your vibe could not be saved. Try again.';
                                });
                              }
                            },
                      child: submitting
                          ? const SizedBox.square(
                              dimension: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Text('Save'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Summary extends StatelessWidget {
  const _Summary({required this.value, required this.onOpen});

  final MovieMicroReviewSummary value;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    return Column(
      key: const ValueKey('micro-review-summary'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (value.topTags.isEmpty)
          const Padding(
            padding: EdgeInsets.only(bottom: 12),
            child: Text('No reactions yet.\nBe the first to share your vibe.'),
          )
        else
          for (final tag in value.topTags)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.compact),
              child: _VibeRow(tag: tag, showPercentages: value.showPercentages),
            ),
        if (value.selectedTagIds.isNotEmpty) ...[
          const SizedBox(height: 6),
          Text('Your vibe', style: Theme.of(context).textTheme.labelLarge),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: value.activeTags
                .where((tag) => value.selectedTagIds.contains(tag.id))
                .map((tag) => Chip(label: Text('✓ ${tag.emoji} ${tag.label}')))
                .toList(growable: false),
          ),
        ],
        const SizedBox(height: 8),
        OutlinedButton(
          key: const ValueKey('share-micro-review'),
          onPressed: onOpen,
          child: Wrap(
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: AppSpacing.extraSmall,
            children: [
              const Icon(Icons.auto_awesome_outlined, size: 18),
              Text(
                value.selectedTagIds.isEmpty
                    ? 'Share your vibe'
                    : 'Update your vibe',
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _VibeRow extends StatelessWidget {
  const _VibeRow({required this.tag, required this.showPercentages});

  final MicroReviewAggregate tag;
  final bool showPercentages;

  @override
  Widget build(BuildContext context) {
    final detail = showPercentages
        ? '${tag.percentage}%'
        : '${tag.voteCount} ${tag.voteCount == 1 ? 'viewer' : 'viewers'}';
    return Row(
      children: [
        Expanded(
          child: Text(
            '${tag.emoji}  ${tag.label}',
            style: Theme.of(
              context,
            ).textTheme.bodyLarge?.copyWith(fontWeight: FontWeight.w700),
          ),
        ),
        Text(
          detail,
          style: Theme.of(context).textTheme.labelLarge?.copyWith(
            color: context.tobyColors.secondaryText,
          ),
        ),
      ],
    );
  }
}
