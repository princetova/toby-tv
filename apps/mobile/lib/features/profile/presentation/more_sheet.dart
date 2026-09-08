import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_theme.dart';
import '../../../design_system/tokens/app_radius.dart';
import '../../../design_system/tokens/app_spacing.dart';
import '../../admin/application/admin_controller.dart';
import '../../messaging/application/message_controller.dart';

enum MoreAction {
  manageProfile,
  messages,
  chatRequests,
  blockedViewers,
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

class MoreSheet extends ConsumerStatefulWidget {
  const MoreSheet({
    this.showAdmin = false,
    this.resolveAdminAccess = false,
    super.key,
  });

  final bool showAdmin;
  final bool resolveAdminAccess;

  @override
  ConsumerState<MoreSheet> createState() => _MoreSheetState();
}

class _MoreSheetState extends ConsumerState<MoreSheet> {
  @override
  void initState() {
    super.initState();
    if (widget.resolveAdminAccess) {
      scheduleMicrotask(() {
        if (mounted) {
          unawaited(ref.read(adminAccessProvider.notifier).revalidate());
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final resolvedAdminAccess = widget.resolveAdminAccess
        ? ref.watch(adminAccessProvider)
        : widget.showAdmin;
    final messageUnreadCount = ref.watch(
      messageRealtimeProvider.select((state) => state.totalUnreadCount),
    );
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
                _MoreRow(
                  action: MoreAction.messages,
                  icon: Icons.chat_bubble_outline_rounded,
                  label: 'Messages',
                  badgeCount: messageUnreadCount,
                ),
                const _MoreRow(
                  action: MoreAction.chatRequests,
                  icon: Icons.person_add_alt_outlined,
                  label: 'Chat Requests',
                ),
                const _MoreRow(
                  action: MoreAction.blockedViewers,
                  icon: Icons.block_outlined,
                  label: 'Blocked Viewers',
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
    this.badgeCount = 0,
  });

  final MoreAction action;
  final IconData icon;
  final String label;
  final int badgeCount;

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
      trailing: badgeCount > 0
          ? Container(
              key: ValueKey('more-messages-unread-badge'),
              width: badgeCount > 99 ? 38 : 24,
              height: 24,
              alignment: Alignment.center,
              decoration: const BoxDecoration(
                color: Colors.redAccent,
                borderRadius: BorderRadius.all(Radius.circular(12)),
              ),
              child: Text(
                badgeCount > 99 ? '99+' : '$badgeCount',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                ),
              ),
            )
          : null,
      onTap: () => Navigator.of(context).pop(action),
    );
  }
}
