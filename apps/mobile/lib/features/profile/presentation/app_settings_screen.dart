import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_theme.dart';
import '../../../design_system/tokens/app_radius.dart';
import '../../../design_system/tokens/app_spacing.dart';
import '../../product/application/app_settings_controller.dart';

class AppSettingsScreen extends ConsumerWidget {
  const AppSettingsScreen({required this.onSignOut, super.key});

  final VoidCallback onSignOut;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(appSettingsProvider);
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      key: const ValueKey('app-settings-theme-surface'),
      backgroundColor: Theme.of(context).brightness == Brightness.dark
          ? const Color(0xFF03060A)
          : context.tobyColors.pageBackground,
      appBar: AppBar(title: const Text('App Settings')),
      body: SafeArea(
        child: settings.when(
          loading: () => const _SettingsLoadingState(),
          error: (_, _) => _SettingsErrorState(
            onRetry: () => ref.invalidate(appSettingsProvider),
          ),
          data: (value) => Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 780),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.screenHorizontal,
                  AppSpacing.small,
                  AppSpacing.screenHorizontal,
                  48,
                ),
                children: [
                  Text(
                    'Your viewing experience',
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.4,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Preferences are saved on this device and can be changed at any time.',
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: context.tobyColors.subduedText,
                      height: 1.4,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.large),
                  const _SettingsSectionLabel(
                    icon: Icons.palette_outlined,
                    label: 'Appearance',
                  ),
                  _SettingsGroup(
                    children: [
                      _ThemeSelector(
                        value: value.themePreference,
                        onChanged: ref
                            .read(appSettingsProvider.notifier)
                            .setThemePreference,
                      ),
                      _ChoiceTile<TextPreference>(
                        icon: Icons.text_fields_rounded,
                        title: 'Text size',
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
                  const _SettingsSectionLabel(
                    icon: Icons.play_circle_outline_rounded,
                    label: 'Playback',
                  ),
                  _SettingsGroup(
                    children: [
                      _SettingsSwitchTile(
                        icon: Icons.skip_next_rounded,
                        title: 'Autoplay next video',
                        subtitle:
                            'Continue playback automatically on this device',
                        value: value.autoplay,
                        onChanged: ref
                            .read(appSettingsProvider.notifier)
                            .setAutoplay,
                      ),
                      _ChoiceTile<VideoQualityPreference>(
                        icon: Icons.high_quality_outlined,
                        title: 'Video quality and data',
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
                  const _SettingsSectionLabel(
                    icon: Icons.notifications_none_rounded,
                    label: 'Notifications',
                  ),
                  _SettingsGroup(
                    children: [
                      _SettingsSwitchTile(
                        icon: Icons.notifications_active_outlined,
                        title: 'TOBY TV notifications',
                        subtitle:
                            'Your operating system still controls notification permission',
                        value: value.notifications,
                        onChanged: ref
                            .read(appSettingsProvider.notifier)
                            .setNotifications,
                      ),
                    ],
                  ),
                  const _SettingsSectionLabel(
                    icon: Icons.person_outline_rounded,
                    label: 'Account',
                  ),
                  Material(
                    color: context.tobyColors.layeredSurface,
                    surfaceTintColor: Colors.transparent,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(AppRadius.large),
                      side: BorderSide(color: context.tobyColors.subtleBorder),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: Semantics(
                      button: true,
                      label: 'Sign out of TOBY TV',
                      child: InkWell(
                        key: const ValueKey('app-settings-sign-out'),
                        onTap: onSignOut,
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(minHeight: 64),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: AppSpacing.medium,
                              vertical: AppSpacing.small,
                            ),
                            child: Row(
                              children: [
                                _SettingsIcon(
                                  icon: Icons.logout_rounded,
                                  color: context.tobyColors.destructive,
                                ),
                                const SizedBox(width: AppSpacing.medium),
                                Expanded(
                                  child: Text(
                                    'Sign Out',
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleMedium
                                        ?.copyWith(
                                          color: context.tobyColors.destructive,
                                          fontWeight: FontWeight.w700,
                                        ),
                                  ),
                                ),
                                Icon(
                                  Icons.chevron_right_rounded,
                                  color: context.tobyColors.destructive,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.medium),
                  Text(
                    'Signing out removes access to this account on this device. Your viewing profile remains with your account.',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: context.tobyColors.subduedText,
                      height: 1.4,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.large),
                  Center(
                    child: Text(
                      'TOBY TV',
                      style: Theme.of(context).textTheme.labelMedium?.copyWith(
                        color: scheme.primary,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1.4,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SettingsSectionLabel extends StatelessWidget {
  const _SettingsSectionLabel({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(2, AppSpacing.large, 2, 10),
    child: Row(
      children: [
        Icon(icon, size: 19, color: Theme.of(context).colorScheme.primary),
        const SizedBox(width: 9),
        Text(
          label.toUpperCase(),
          style: Theme.of(context).textTheme.labelLarge?.copyWith(
            color: Theme.of(context).colorScheme.primary,
            fontWeight: FontWeight.w800,
            letterSpacing: 1.1,
          ),
        ),
      ],
    ),
  );
}

class _SettingsGroup extends StatelessWidget {
  const _SettingsGroup({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Material(
    color: context.tobyColors.layeredSurface.withValues(
      alpha: Theme.of(context).brightness == Brightness.dark ? 0.36 : 0.66,
    ),
    surfaceTintColor: Colors.transparent,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AppRadius.large),
    ),
    clipBehavior: Clip.antiAlias,
    child: Column(
      children: [
        for (var index = 0; index < children.length; index++) ...[
          children[index],
          if (index != children.length - 1)
            Divider(
              height: 1,
              indent: 64,
              color: context.tobyColors.subtleBorder,
            ),
        ],
      ],
    ),
  );
}

class _ThemeSelector extends StatelessWidget {
  const _ThemeSelector({required this.value, required this.onChanged});

  final AppThemePreference value;
  final ValueChanged<AppThemePreference> onChanged;

  @override
  Widget build(BuildContext context) => Padding(
    key: const ValueKey('app-settings-theme-selector'),
    padding: const EdgeInsets.all(AppSpacing.medium),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Theme',
          style: Theme.of(
            context,
          ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 4),
        Text(
          'System follows your device appearance automatically.',
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
            color: context.tobyColors.subduedText,
            height: 1.35,
          ),
        ),
        const SizedBox(height: AppSpacing.medium),
        LayoutBuilder(
          builder: (context, constraints) {
            final stackChoices =
                constraints.maxWidth < 300 ||
                MediaQuery.textScalerOf(context).scale(1) > 1.35;
            final choices = [
              for (final preference in AppThemePreference.values)
                _ThemeChoice(
                  preference: preference,
                  selected: value == preference,
                  onSelected: () => onChanged(preference),
                ),
            ];
            if (stackChoices) {
              return Column(
                children: [
                  for (var index = 0; index < choices.length; index++) ...[
                    SizedBox(width: double.infinity, child: choices[index]),
                    if (index != choices.length - 1)
                      const SizedBox(height: AppSpacing.small),
                  ],
                ],
              );
            }
            return Row(
              children: [
                for (var index = 0; index < choices.length; index++) ...[
                  Expanded(child: choices[index]),
                  if (index != choices.length - 1)
                    const SizedBox(width: AppSpacing.small),
                ],
              ],
            );
          },
        ),
      ],
    ),
  );
}

class _ThemeChoice extends StatefulWidget {
  const _ThemeChoice({
    required this.preference,
    required this.selected,
    required this.onSelected,
  });

  final AppThemePreference preference;
  final bool selected;
  final VoidCallback onSelected;

  @override
  State<_ThemeChoice> createState() => _ThemeChoiceState();
}

class _ThemeChoiceState extends State<_ThemeChoice> {
  var _focused = false;

  String get _label => switch (widget.preference) {
    AppThemePreference.system => 'System',
    AppThemePreference.light => 'Light',
    AppThemePreference.dark => 'Dark',
  };

  IconData get _icon => switch (widget.preference) {
    AppThemePreference.system => Icons.brightness_auto_rounded,
    AppThemePreference.light => Icons.light_mode_outlined,
    AppThemePreference.dark => Icons.dark_mode_outlined,
  };

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      selected: widget.selected,
      label: '$_label theme',
      onTap: widget.onSelected,
      child: FocusableActionDetector(
        onShowFocusHighlight: (value) => setState(() => _focused = value),
        shortcuts: const {
          SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
          SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
        },
        actions: {
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              widget.onSelected();
              return null;
            },
          ),
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          constraints: const BoxConstraints(minHeight: 56, minWidth: 48),
          decoration: BoxDecoration(
            color: widget.selected
                ? context.tobyColors.selectedSurface
                : context.tobyColors.elevatedSurface,
            borderRadius: BorderRadius.circular(AppRadius.medium),
            border: Border.all(
              color: _focused || widget.selected
                  ? scheme.primary
                  : Colors.transparent,
              width: _focused ? 2.5 : 1,
            ),
          ),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              key: ValueKey('theme-${widget.preference.name}'),
              borderRadius: BorderRadius.circular(AppRadius.medium),
              onTap: widget.onSelected,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.small,
                  vertical: 11,
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      _icon,
                      size: 21,
                      color: widget.selected
                          ? scheme.onPrimaryContainer
                          : scheme.onSurface,
                    ),
                    const SizedBox(width: 7),
                    Flexible(
                      child: Text(
                        _label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.labelLarge?.copyWith(
                          color: widget.selected
                              ? scheme.onPrimaryContainer
                              : scheme.onSurface,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SettingsSwitchTile extends StatelessWidget {
  const _SettingsSwitchTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(minHeight: 72),
    child: SwitchListTile.adaptive(
      contentPadding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.medium,
        vertical: 4,
      ),
      secondary: _SettingsIcon(icon: icon),
      title: Text(title),
      subtitle: Text(
        subtitle,
        style: TextStyle(color: context.tobyColors.subduedText, height: 1.35),
      ),
      value: value,
      onChanged: onChanged,
    ),
  );
}

class _ChoiceTile<T> extends StatelessWidget {
  const _ChoiceTile({
    required this.icon,
    required this.title,
    required this.value,
    required this.values,
    required this.label,
    required this.onChanged,
  });

  final IconData icon;
  final String title;
  final T value;
  final List<T> values;
  final String Function(T) label;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(minHeight: 72),
    child: ListTile(
      contentPadding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.medium,
        vertical: 4,
      ),
      leading: _SettingsIcon(icon: icon),
      title: Text(title),
      subtitle: Text(
        label(value),
        style: TextStyle(color: context.tobyColors.subduedText),
      ),
      trailing: const Icon(Icons.chevron_right_rounded),
      onTap: () async {
        final selected = await showModalBottomSheet<T>(
          context: context,
          showDragHandle: true,
          useSafeArea: true,
          builder: (context) => ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: SingleChildScrollView(
              padding: const EdgeInsets.only(bottom: AppSpacing.medium),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.large,
                      0,
                      AppSpacing.large,
                      AppSpacing.small,
                    ),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        title,
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
                  for (final item in values)
                    ListTile(
                      minVerticalPadding: AppSpacing.medium,
                      title: Text(label(item)),
                      trailing: item == value
                          ? Icon(
                              Icons.check_circle_rounded,
                              color: Theme.of(context).colorScheme.primary,
                            )
                          : null,
                      selected: item == value,
                      onTap: () => Navigator.of(context).pop(item),
                    ),
                ],
              ),
            ),
          ),
        );
        if (selected != null) onChanged(selected);
      },
    ),
  );
}

class _SettingsIcon extends StatelessWidget {
  const _SettingsIcon({required this.icon, this.color});

  final IconData icon;
  final Color? color;

  @override
  Widget build(BuildContext context) => Container(
    width: 40,
    height: 40,
    decoration: BoxDecoration(
      color: context.tobyColors.elevatedSurface,
      borderRadius: BorderRadius.circular(12),
    ),
    child: Icon(
      icon,
      size: 22,
      color: color ?? Theme.of(context).colorScheme.primary,
    ),
  );
}

class _SettingsLoadingState extends StatelessWidget {
  const _SettingsLoadingState();

  @override
  Widget build(BuildContext context) => Center(
    child: Semantics(
      label: 'Loading app settings',
      child: const CircularProgressIndicator(),
    ),
  );
}

class _SettingsErrorState extends StatelessWidget {
  const _SettingsErrorState({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Center(
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpacing.large),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.settings_backup_restore_rounded,
            size: 52,
            color: Theme.of(context).colorScheme.primary,
          ),
          const SizedBox(height: AppSpacing.medium),
          Text(
            'Settings could not be loaded',
            style: Theme.of(
              context,
            ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: AppSpacing.small),
          Text(
            'Your saved preferences have not been changed.',
            style: TextStyle(color: context.tobyColors.subduedText),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: AppSpacing.large),
          FilledButton.icon(
            onPressed: onRetry,
            icon: const Icon(Icons.refresh_rounded),
            label: const Text('Retry'),
          ),
        ],
      ),
    ),
  );
}
