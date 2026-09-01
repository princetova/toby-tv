import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_theme.dart';
import '../../../design_system/tokens/app_radius.dart';
import '../../../design_system/tokens/app_spacing.dart';
import '../../admin/application/admin_controller.dart';

enum MoreAction {
  manageProfile,
  admin,
  comingSoon,
  appSettings,
  account,
  help,
  signOut,
}

Future<MoreAction?> showMoreSheet(
  BuildContext context, {
  bool showAdmin = false,
  bool resolveAdminAccess = false,
}) {
  return showModalBottomSheet<MoreAction>(
    context: context,
    backgroundColor: Colors.transparent,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (context) =>
        MoreSheet(showAdmin: showAdmin, resolveAdminAccess: resolveAdminAccess),
  );
}

class MoreSheet extends ConsumerWidget {
  const MoreSheet({
    this.showAdmin = false,
    this.resolveAdminAccess = false,
    super.key,
  });

  final bool showAdmin;
  final bool resolveAdminAccess;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final resolvedAdminAccess = resolveAdminAccess
        ? ref.watch(adminAccessProvider).asData?.value ?? false
        : showAdmin;
    return ConstrainedBox(
      key: const ValueKey('more-sheet'),
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * .72,
      ),
      child: Material(
        key: const ValueKey('more-sheet-theme-surface'),
        color: context.tobyColors.layeredSurface,
        surfaceTintColor: Colors.transparent,
        borderRadius: BorderRadius.vertical(top: Radius.circular(32)),
        clipBehavior: Clip.antiAlias,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.screenHorizontal,
            AppSpacing.medium,
            AppSpacing.screenHorizontal,
            AppSpacing.large,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 48,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: AppSpacing.medium),
                  decoration: BoxDecoration(
                    color: context.tobyColors.outline,
                    borderRadius: BorderRadius.circular(AppRadius.small),
                  ),
                ),
                const _MoreRow(
                  action: MoreAction.manageProfile,
                  icon: Icons.edit_outlined,
                  label: 'Manage Profile',
                ),
                if (resolvedAdminAccess)
                  const _MoreRow(
                    action: MoreAction.admin,
                    icon: Icons.admin_panel_settings_outlined,
                    label: 'Admin',
                  ),
                const _MoreRow(
                  action: MoreAction.comingSoon,
                  icon: Icons.upcoming_outlined,
                  label: 'Coming Soon',
                ),
                const _MoreRow(
                  action: MoreAction.appSettings,
                  icon: Icons.settings_rounded,
                  label: 'App Settings',
                ),
                const _MoreRow(
                  action: MoreAction.account,
                  icon: Icons.person_outline_rounded,
                  label: 'Account',
                ),
                const _MoreRow(
                  action: MoreAction.help,
                  icon: Icons.help_outline_rounded,
                  label: 'Help',
                ),
                const _MoreRow(
                  action: MoreAction.signOut,
                  icon: Icons.logout_rounded,
                  label: 'Sign Out',
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _MoreRow extends StatelessWidget {
  const _MoreRow({
    required this.action,
    required this.icon,
    required this.label,
  });

  final MoreAction action;
  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      hoverColor: context.tobyColors.selectedSurface,
      focusColor: context.tobyColors.selectedSurface,
      minVerticalPadding: AppSpacing.medium,
      leading: Icon(
        icon,
        color: Theme.of(context).colorScheme.onSurface,
        size: 30,
      ),
      title: Text(
        label,
        style: Theme.of(context).textTheme.titleLarge?.copyWith(
          color: Theme.of(context).colorScheme.onSurface,
          fontWeight: FontWeight.w600,
        ),
      ),
      onTap: () => Navigator.of(context).pop(action),
    );
  }
}
