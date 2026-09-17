import 'dart:async';
import 'dart:ui';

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
    final dark = Theme.of(context).brightness == Brightness.dark;
    final glassColor = dark
        ? const Color(0xEB05070B)
        : context.tobyColors.glassSurface.withValues(alpha: 0.94);
    return ConstrainedBox(
      key: const ValueKey('more-sheet'),
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * .78,
      ),
      child: ClipRRect(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(30)),
        child: BackdropFilter(
          key: const ValueKey('more-sheet-backdrop-filter'),
          filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
          child: Material(
            key: const ValueKey('more-sheet-theme-surface'),
            color: glassColor,
            surfaceTintColor: Colors.transparent,
            child: SafeArea(
              top: false,
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.screenHorizontal,
                  10,
                  AppSpacing.screenHorizontal,
                  AppSpacing.medium,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Align(
                      child: Container(
                        key: const ValueKey('more-sheet-drag-handle'),
                        width: 42,
                        height: 4,
                        margin: const EdgeInsets.only(bottom: 14),
                        decoration: BoxDecoration(
                          color: context.tobyColors.primaryText.withValues(
                            alpha: 0.28,
                          ),
                          borderRadius: BorderRadius.circular(AppRadius.small),
                        ),
                      ),
                    ),
                    const _MoreSectionLabel('YOUR SPACE'),
                    const _MoreRow(
                      action: MoreAction.manageProfile,
                      icon: Icons.manage_accounts_outlined,
                      label: 'Manage Profile',
                    ),
                    _MoreRow(
                      action: MoreAction.messages,
                      icon: Icons.chat_bubble_outline_rounded,
                      label: 'Messages',
                      badgeCount: messageUnreadCount,
                    ),
                    const _MoreRow(
                      action: MoreAction.chatRequests,
                      icon: Icons.person_add_alt_1_outlined,
                      label: 'Chat Requests',
                    ),
                    const _MoreRow(
                      action: MoreAction.blockedViewers,
                      icon: Icons.block_outlined,
                      label: 'Blocked Viewers',
                    ),
                    const _MoreDivider(),
                    const _MoreSectionLabel('DISCOVER'),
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
                    const _MoreDivider(),
                    const _MoreSectionLabel('SETTINGS & SUPPORT'),
                    const _MoreRow(
                      action: MoreAction.appSettings,
                      icon: Icons.settings_outlined,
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
                    const _MoreDivider(),
                    const _MoreRow(
                      action: MoreAction.signOut,
                      icon: Icons.logout_rounded,
                      label: 'Sign Out',
                      destructive: true,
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

class _MoreSectionLabel extends StatelessWidget {
  const _MoreSectionLabel(this.label);

  final String label;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(12, 8, 12, 5),
    child: Text(
      label,
      style: Theme.of(context).textTheme.labelSmall?.copyWith(
        color: Theme.of(context).colorScheme.primary,
        fontWeight: FontWeight.w800,
        letterSpacing: 1.15,
      ),
    ),
  );
}

class _MoreDivider extends StatelessWidget {
  const _MoreDivider();

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 7),
    child: Divider(color: context.tobyColors.outline.withValues(alpha: 0.55)),
  );
}

class _MoreRow extends StatelessWidget {
  const _MoreRow({
    required this.action,
    required this.icon,
    required this.label,
    this.badgeCount = 0,
    this.destructive = false,
  });

  final MoreAction action;
  final IconData icon;
  final String label;
  final int badgeCount;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    final foreground = destructive
        ? context.tobyColors.error
        : Theme.of(context).colorScheme.onSurface;
    return ListTile(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      hoverColor: context.tobyColors.selectedSurface,
      focusColor: context.tobyColors.selectedSurface,
      minTileHeight: 52,
      minVerticalPadding: 6,
      contentPadding: const EdgeInsets.symmetric(horizontal: 8),
      leading: Container(
        width: 38,
        height: 38,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: destructive
              ? context.tobyColors.error.withValues(alpha: 0.10)
              : Theme.of(context).colorScheme.primary.withValues(alpha: 0.11),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Icon(icon, color: foreground, size: 22),
      ),
      title: Text(
        label,
        style: Theme.of(context).textTheme.titleMedium?.copyWith(
          color: foreground,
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
