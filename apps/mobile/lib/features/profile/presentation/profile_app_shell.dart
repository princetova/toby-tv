import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/domain/auth_models.dart';
import '../../admin/application/admin_controller.dart';
import '../../admin/presentation/admin_dashboard_screen.dart';
import '../../catalogue/presentation/catalogue_browse_screen.dart';
import '../../discovery/presentation/continue_watching_screen.dart';
import '../../discovery/presentation/home_screen.dart';
import '../../discovery/presentation/my_list_screen.dart';
import '../../discovery/presentation/search_screen.dart';
import '../../product/presentation/offline_banner.dart';
import '../domain/viewing_profile.dart';
import 'account_screen.dart';
import 'app_settings_screen.dart';
import 'coming_soon_screen.dart';
import 'downloads_screen.dart';
import 'help_support_screen.dart';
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
  var _showCatalogueBrowse = false;

  Future<void> _selectDestination(int index) async {
    if (index == 4) {
      final showAdmin = ref.read(adminAccessProvider).asData?.value ?? false;
      final action = await showMoreSheet(context, showAdmin: showAdmin);
      if (!mounted || action == null) return;
      await _handleMoreAction(action);
      return;
    }
    setState(() {
      _index = index;
      if (index == 0) _showCatalogueBrowse = false;
    });
  }

  void _showCategories() => setState(() {
    _index = 0;
    _showCatalogueBrowse = true;
  });

  void _showHome() => setState(() {
    _index = 0;
    _showCatalogueBrowse = false;
  });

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
      case MoreAction.comingSoon:
        await Navigator.of(context).push<void>(
          MaterialPageRoute(builder: (_) => const ComingSoonScreen()),
        );
      case MoreAction.appSettings:
        await Navigator.of(context).push<void>(
          MaterialPageRoute(
            builder: (settingsContext) => AppSettingsScreen(
              onSignOut: () {
                Navigator.of(settingsContext).pop();
                widget.onSignOut();
              },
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
          MaterialPageRoute(builder: (_) => const HelpSupportScreen()),
        );
      case MoreAction.signOut:
        widget.onSignOut();
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(adminAccessProvider);
    final screens = [
      if (_showCatalogueBrowse)
        CatalogueBrowseScreen(
          profile: widget.profile,
          initialShowCategories: true,
          onExit: _showHome,
        )
      else
        HomeScreen(
          profile: widget.profile,
          onShowMyList: () => setState(() => _index = 2),
          onShowContinueWatching: _showContinueWatching,
          onShowCategories: _showCategories,
        ),
      const SearchScreen(),
      MyListScreen(onExplore: () => setState(() => _index = 1)),
      const DownloadsScreen(),
    ];
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      extendBody: true,
      body: Stack(
        children: [
          IndexedStack(index: _index, children: screens),
          const Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: GlobalOfflineBanner(),
          ),
        ],
      ),
      bottomNavigationBar: TobyBottomNavigation(
        currentIndex: _index,
        onSelected: _selectDestination,
      ),
    );
  }
}
