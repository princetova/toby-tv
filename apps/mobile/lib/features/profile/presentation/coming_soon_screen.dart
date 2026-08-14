import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../design_system/tokens/app_colors.dart';
import '../../../design_system/tokens/app_radius.dart';
import '../../../design_system/tokens/app_spacing.dart';
import '../../product/application/coming_soon_controller.dart';

class ComingSoonScreen extends ConsumerWidget {
  const ComingSoonScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final upcoming = ref.watch(comingSoonProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Coming Soon'),
        backgroundColor: Colors.black,
      ),
      backgroundColor: Colors.black,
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
                    padding: const EdgeInsets.all(AppSpacing.screenHorizontal),
                    children: [
                      Text(
                        'Next on TOBY TV',
                        style: Theme.of(context).textTheme.headlineMedium,
                      ),
                      const SizedBox(height: AppSpacing.small),
                      const Text(
                        'Dates and availability remain subject to rights and publication approval.',
                        style: TextStyle(color: AppColors.muted),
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
      gradient: const LinearGradient(
        colors: [AppColors.surface, Color(0xFF10182B)],
      ),
      borderRadius: BorderRadius.circular(AppRadius.large),
      border: Border.all(color: AppColors.outline),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title.title, style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: AppSpacing.small),
        Text(
          '${title.status} • ${title.releaseLabel}',
          style: const TextStyle(color: AppColors.secondary),
        ),
        const SizedBox(height: AppSpacing.small),
        Text(title.summary, style: const TextStyle(color: AppColors.muted)),
        const Divider(color: AppColors.outline, height: AppSpacing.large),
        SwitchListTile.adaptive(
          contentPadding: EdgeInsets.zero,
          title: const Text('Remind me'),
          subtitle: const Text(
            'Saved on this device',
            style: TextStyle(color: AppColors.muted),
          ),
          value: reminded,
          onChanged: onReminderChanged,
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
          Icon(icon, size: 64, color: AppColors.brandBlue),
          const SizedBox(height: AppSpacing.medium),
          Text(
            title,
            style: Theme.of(context).textTheme.headlineSmall,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: AppSpacing.small),
          Text(
            message,
            style: const TextStyle(color: AppColors.muted),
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
