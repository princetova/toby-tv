import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../design_system/tokens/app_colors.dart';
import '../../../design_system/tokens/app_spacing.dart';
import '../../auth/domain/auth_models.dart';
import '../../admin/application/admin_controller.dart';
import '../../admin/presentation/admin_dashboard_screen.dart';
import '../../discovery/presentation/continue_watching_screen.dart';
import '../../discovery/presentation/home_screen.dart';
import '../../discovery/presentation/my_list_screen.dart';
import '../../discovery/presentation/search_screen.dart';
import '../domain/viewing_profile.dart';
import 'account_screen.dart';
import 'coming_soon_screen.dart';
import 'manage_profile_screen.dart';
import 'more_sheet.dart';
import 'toby_bottom_navigation.dart';

class ProfileAppShell extends ConsumerStatefulWidget {
  const ProfileAppShell({
    required this.user,
    required this.profile,
    required this.onSignOut,
    super.key,
  });

  final AuthUser user;
  final ViewingProfile profile;
  final VoidCallback onSignOut;

  @override
  ConsumerState<ProfileAppShell> createState() => _ProfileAppShellState();
}

class _ProfileAppShellState extends ConsumerState<ProfileAppShell> {
  var _index = 0;

  Future<void> _selectDestination(int index) async {
    if (index == 4) {
      final showAdmin = ref.read(adminAccessProvider).asData?.value ?? false;
      final action = await showMoreSheet(context, showAdmin: showAdmin);
      if (!mounted || action == null) return;
      await _handleMoreAction(action);
      return;
    }
    setState(() => _index = index);
  }

  void _showContinueWatching() {
    Navigator.of(context).push<void>(
      MaterialPageRoute(builder: (_) => const ContinueWatchingScreen()),
    );
  }

  Future<void> _handleMoreAction(MoreAction action) async {
    switch (action) {
      case MoreAction.manageProfile:
        await Navigator.of(context).push<void>(
          MaterialPageRoute(
            builder: (_) => ManageProfileScreen(profile: widget.profile),
          ),
        );
      case MoreAction.admin:
        await Navigator.of(context).push<void>(
          MaterialPageRoute(builder: (_) => const AdminDashboardScreen()),
        );
      case MoreAction.appSettings:
        await Navigator.of(context).push<void>(
          MaterialPageRoute(
            builder: (_) => const ComingSoonScreen(
              title: 'App Settings',
              icon: Icons.settings_rounded,
            ),
          ),
        );
      case MoreAction.account:
        await Navigator.of(context).push<void>(
          MaterialPageRoute(
            builder: (accountContext) => AccountScreen(
              user: widget.user,
              profile: widget.profile,
              onSignOut: () {
                Navigator.of(accountContext).pop();
                widget.onSignOut();
              },
            ),
          ),
        );
      case MoreAction.help:
        await Navigator.of(context).push<void>(
          MaterialPageRoute(
            builder: (_) => const ComingSoonScreen(
              title: 'Help',
              icon: Icons.help_outline_rounded,
            ),
          ),
        );
      case MoreAction.signOut:
        widget.onSignOut();
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(adminAccessProvider);
    final screens = [
      HomeScreen(
        profile: widget.profile,
        onShowMyList: () => setState(() => _index = 2),
        onShowContinueWatching: _showContinueWatching,
      ),
      const SearchScreen(),
      MyListScreen(onExplore: () => setState(() => _index = 1)),
      const _MilestonePlaceholder(
        title: 'Downloads',
        message: 'Offline viewing is planned for a later milestone.',
        icon: Icons.download_outlined,
      ),
    ];
    return Scaffold(
      backgroundColor: Colors.black,
      extendBody: true,
      body: IndexedStack(index: _index, children: screens),
      bottomNavigationBar: TobyBottomNavigation(
        currentIndex: _index,
        onSelected: _selectDestination,
      ),
    );
  }
}

class _MilestonePlaceholder extends StatelessWidget {
  const _MilestonePlaceholder({
    required this.title,
    required this.message,
    required this.icon,
  });
  final String title;
  final String message;
  final IconData icon;

  @override
  Widget build(BuildContext context) => SafeArea(
    child: Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.large),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: AppColors.brandBlue, size: 64),
            const SizedBox(height: AppSpacing.medium),
            Text(title, style: Theme.of(context).textTheme.headlineSmall),
            const SizedBox(height: AppSpacing.small),
            Text(
              message,
              style: const TextStyle(color: AppColors.muted),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    ),
  );
}
