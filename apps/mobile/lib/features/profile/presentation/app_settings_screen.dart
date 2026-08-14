import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../design_system/components/buttons/toby_primary_button.dart';
import '../../../design_system/tokens/app_colors.dart';
import '../../../design_system/tokens/app_radius.dart';
import '../../../design_system/tokens/app_spacing.dart';
import '../../product/application/app_settings_controller.dart';

class AppSettingsScreen extends ConsumerWidget {
  const AppSettingsScreen({required this.onSignOut, super.key});
  final VoidCallback onSignOut;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(appSettingsProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('App Settings'),
        backgroundColor: Colors.black,
      ),
      backgroundColor: Colors.black,
      body: SafeArea(
        child: settings.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (_, _) => Center(
            child: FilledButton(
              onPressed: () => ref.invalidate(appSettingsProvider),
              child: const Text('Retry settings'),
            ),
          ),
          data: (value) => ListView(
            padding: const EdgeInsets.all(AppSpacing.screenHorizontal),
            children: [
              const _SettingsHeading('Playback'),
              _SettingsCard(
                children: [
                  SwitchListTile.adaptive(
                    title: const Text('Autoplay next video'),
                    subtitle: const Text(
                      'Applies on this device',
                      style: TextStyle(color: AppColors.muted),
                    ),
                    value: value.autoplay,
                    onChanged: ref
                        .read(appSettingsProvider.notifier)
                        .setAutoplay,
                  ),
                  const Divider(color: AppColors.outline),
                  _ChoiceTile<VideoQualityPreference>(
                    title: 'Video quality',
                    value: value.videoQuality,
                    values: VideoQualityPreference.values,
                    label: (item) => switch (item) {
                      VideoQualityPreference.automatic => 'Automatic',
                      VideoQualityPreference.dataSaver => 'Data saver',
                      VideoQualityPreference.highest => 'Highest available',
                    },
                    onChanged: ref
                        .read(appSettingsProvider.notifier)
                        .setVideoQuality,
                  ),
                ],
              ),
              const _SettingsHeading('Notifications'),
              _SettingsCard(
                children: [
                  SwitchListTile.adaptive(
                    title: const Text('TOBY TV notifications'),
                    subtitle: const Text(
                      'Preference only; operating-system permission still applies',
                      style: TextStyle(color: AppColors.muted),
                    ),
                    value: value.notifications,
                    onChanged: ref
                        .read(appSettingsProvider.notifier)
                        .setNotifications,
                  ),
                ],
              ),
              const _SettingsHeading('Accessibility'),
              _SettingsCard(
                children: [
                  _ChoiceTile<TextPreference>(
                    title: 'Text size preference',
                    value: value.textPreference,
                    values: TextPreference.values,
                    label: (item) => switch (item) {
                      TextPreference.system => 'Use system setting',
                      TextPreference.comfortable => 'Comfortable',
                      TextPreference.large => 'Large',
                    },
                    onChanged: ref
                        .read(appSettingsProvider.notifier)
                        .setTextPreference,
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.extraLarge),
              TobyPrimaryButton(
                label: 'Sign Out',
                fullWidth: true,
                onPressed: onSignOut,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SettingsHeading extends StatelessWidget {
  const _SettingsHeading(this.label);
  final String label;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(
      4,
      AppSpacing.large,
      4,
      AppSpacing.small,
    ),
    child: Text(
      label,
      style: Theme.of(
        context,
      ).textTheme.titleMedium?.copyWith(color: AppColors.secondary),
    ),
  );
}

class _SettingsCard extends StatelessWidget {
  const _SettingsCard({required this.children});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(AppRadius.large),
      border: Border.all(color: AppColors.outline),
    ),
    child: Column(children: children),
  );
}

class _ChoiceTile<T> extends StatelessWidget {
  const _ChoiceTile({
    required this.title,
    required this.value,
    required this.values,
    required this.label,
    required this.onChanged,
  });
  final String title;
  final T value;
  final List<T> values;
  final String Function(T) label;
  final ValueChanged<T> onChanged;
  @override
  Widget build(BuildContext context) => ListTile(
    title: Text(title),
    subtitle: Text(
      label(value),
      style: const TextStyle(color: AppColors.muted),
    ),
    trailing: const Icon(Icons.chevron_right_rounded),
    onTap: () async {
      final selected = await showModalBottomSheet<T>(
        context: context,
        builder: (context) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final item in values)
                ListTile(
                  title: Text(label(item)),
                  trailing: item == value
                      ? const Icon(Icons.check_rounded)
                      : null,
                  onTap: () => Navigator.of(context).pop(item),
                ),
            ],
          ),
        ),
      );
      if (selected != null) onChanged(selected);
    },
  );
}
