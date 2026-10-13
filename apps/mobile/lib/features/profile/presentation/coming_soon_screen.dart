import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_theme.dart';
import '../../../design_system/components/surfaces/toby_presentation.dart';
import '../../../design_system/tokens/app_radius.dart';
import '../../../design_system/tokens/app_spacing.dart';
import '../../product/application/coming_soon_controller.dart';
import '../../catalogue/presentation/widgets/catalogue_artwork.dart';

class ComingSoonScreen extends ConsumerWidget {
  const ComingSoonScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final upcoming = ref.watch(comingSoonProvider);
    return TobyPresentation(
      builder: (context) {
        return Scaffold(
          appBar: AppBar(title: const Text('Coming Soon')),
          body: SafeArea(
            child: upcoming.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (_, _) => _MessageState(
                icon: Icons.cloud_off_rounded,
                title: 'Upcoming titles are unavailable',
                message: 'Check your connection and try again.',
                actionLabel: 'Retry',
                onAction: () => ref.read(comingSoonProvider.notifier).retry(),
              ),
              data: (state) => state.titles.isEmpty
                  ? const _MessageState(
                      icon: Icons.movie_filter_outlined,
                      title: 'Nothing announced yet',
                      message:
                          'New TOBY TV releases will appear here when their dates are confirmed.',
                    )
                  : RefreshIndicator(
                      onRefresh: () =>
                          ref.read(comingSoonProvider.notifier).retry(),
                      child: ListView(
                        padding: const EdgeInsets.all(
                          AppSpacing.screenHorizontal,
                        ),
                        children: [
                          Text(
                            'Next on TOBY TV',
                            style: Theme.of(context).textTheme.headlineMedium,
                          ),
                          const SizedBox(height: AppSpacing.small),
                          Text(
                            'Stay up to date with the next releases announced by TOBY TV.',
                            style: TextStyle(
                              color: context.tobyColors.subduedText,
                            ),
                          ),
                          const SizedBox(height: AppSpacing.large),
                          for (final title in state.titles)
                            _UpcomingCard(
                              title: title,
                              reminded: state.reminders.contains(title.id),
                              onReminderChanged: (value) => ref
                                  .read(comingSoonProvider.notifier)
                                  .setReminder(title.id, value),
                            ),
                        ],
                      ),
                    ),
            ),
          ),
        );
      },
    );
  }
}

class _UpcomingCard extends StatelessWidget {
  const _UpcomingCard({
    required this.title,
    required this.reminded,
    required this.onReminderChanged,
  });
  final UpcomingTitle title;
  final bool reminded;
  final ValueChanged<bool> onReminderChanged;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(bottom: AppSpacing.medium),
    padding: const EdgeInsets.all(AppSpacing.medium),
    decoration: BoxDecoration(
      color: context.tobyColors.layeredSurface,
      borderRadius: BorderRadius.circular(AppRadius.medium),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AspectRatio(
          aspectRatio: CatalogueArtworkVariant.backdrop.aspectRatio,
          child: CatalogueArtwork(
            reference: title.artworkRef,
            expiresAt: title.artworkExpiresAt,
            variant: CatalogueArtworkVariant.backdrop,
            borderRadius: AppRadius.medium,
          ),
        ),
        const SizedBox(height: AppSpacing.medium),
        Text(title.title, style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: AppSpacing.small),
        Text(
          '${title.kind == 'SERIES' ? 'Series' : 'Movie'} • ${title.releaseLabel}',
          style: TextStyle(color: Theme.of(context).colorScheme.secondary),
        ),
        const SizedBox(height: AppSpacing.small),
        Text(
          title.summary,
          style: TextStyle(color: context.tobyColors.subduedText),
        ),
        Divider(
          color: context.tobyColors.subtleBorder,
          height: AppSpacing.large,
        ),
        Material(
          color: Colors.transparent,
          child: SwitchListTile.adaptive(
            contentPadding: EdgeInsets.zero,
            title: const Text('Remind me'),
            subtitle: Text(
              'Saved to your TOBY TV account',
              style: TextStyle(color: context.tobyColors.subduedText),
            ),
            value: reminded,
            onChanged: onReminderChanged,
          ),
        ),
      ],
    ),
  );
}

class _MessageState extends StatelessWidget {
  const _MessageState({
    required this.icon,
    required this.title,
    required this.message,
    this.actionLabel,
    this.onAction,
  });
  final IconData icon;
  final String title;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) => Center(
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpacing.large),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 64, color: Theme.of(context).colorScheme.primary),
          const SizedBox(height: AppSpacing.medium),
          Text(
            title,
            style: Theme.of(context).textTheme.headlineSmall,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: AppSpacing.small),
          Text(
            message,
            style: TextStyle(color: context.tobyColors.subduedText),
            textAlign: TextAlign.center,
          ),
          if (onAction != null) ...[
            const SizedBox(height: AppSpacing.large),
            FilledButton(
              onPressed: onAction,
              child: Text(actionLabel ?? 'Retry'),
            ),
          ],
        ],
      ),
    ),
  );
}
