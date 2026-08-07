import 'package:flutter/material.dart';

import '../../../design_system/tokens/app_colors.dart';
import '../../../design_system/tokens/app_radius.dart';
import '../../../design_system/tokens/app_spacing.dart';

enum MoreAction { manageProfile, appSettings, account, help, signOut }

Future<MoreAction?> showMoreSheet(BuildContext context) {
  return showModalBottomSheet<MoreAction>(
    context: context,
    backgroundColor: Colors.transparent,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (context) => const MoreSheet(),
  );
}

class MoreSheet extends StatelessWidget {
  const MoreSheet({super.key});

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      key: const ValueKey('more-sheet'),
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * .72,
      ),
      child: Material(
        color: Color(0xFF262425),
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
                    color: AppColors.muted,
                    borderRadius: BorderRadius.circular(AppRadius.small),
                  ),
                ),
                const _MoreRow(
                  action: MoreAction.manageProfile,
                  icon: Icons.edit_outlined,
                  label: 'Manage Profile',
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
      minVerticalPadding: AppSpacing.medium,
      leading: Icon(icon, color: Colors.white, size: 30),
      title: Text(
        label,
        style: Theme.of(context).textTheme.titleLarge?.copyWith(
          color: Colors.white,
          fontWeight: FontWeight.w600,
        ),
      ),
      onTap: () => Navigator.of(context).pop(action),
    );
  }
}
