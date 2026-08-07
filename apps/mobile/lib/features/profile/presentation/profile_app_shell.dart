import 'package:flutter/material.dart';

import '../../../design_system/components/branding/toby_wordmark.dart';
import '../../../design_system/tokens/app_colors.dart';
import '../../../design_system/tokens/app_spacing.dart';
import '../../auth/domain/auth_models.dart';
import '../domain/viewing_profile.dart';
import 'account_screen.dart';
import 'coming_soon_screen.dart';
import 'manage_profile_screen.dart';
import 'more_sheet.dart';
import 'toby_bottom_navigation.dart';
import 'widgets/profile_avatar.dart';

class ProfileAppShell extends StatefulWidget {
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
  State<ProfileAppShell> createState() => _ProfileAppShellState();
}

class _ProfileAppShellState extends State<ProfileAppShell> {
  var _index = 0;

  Future<void> _selectDestination(int index) async {
    if (index == 4) {
      final action = await showMoreSheet(context);
      if (!mounted || action == null) return;
      await _handleMoreAction(action);
      return;
    }
    setState(() => _index = index);
  }

  Future<void> _handleMoreAction(MoreAction action) async {
    switch (action) {
      case MoreAction.manageProfile:
        await Navigator.of(context).push<void>(
          MaterialPageRoute(
            builder: (_) => ManageProfileScreen(profile: widget.profile),
          ),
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
    final screens = [
      _HomePlaceholder(profile: widget.profile),
      const _MilestonePlaceholder(
        title: 'Search',
        message: 'Search arrives with the catalogue milestone.',
        icon: Icons.search_rounded,
      ),
      const _MilestonePlaceholder(
        title: 'Coming Soon',
        message: 'Upcoming titles arrive with the catalogue milestone.',
        icon: Icons.video_library_outlined,
      ),
      const _MilestonePlaceholder(
        title: 'Downloads',
        message: 'Offline viewing is planned for a later milestone.',
        icon: Icons.download_outlined,
      ),
    ];
    return Scaffold(
      backgroundColor: Colors.black,
      body: IndexedStack(index: _index, children: screens),
      bottomNavigationBar: TobyBottomNavigation(
        currentIndex: _index,
        onSelected: _selectDestination,
      ),
    );
  }
}

class _HomePlaceholder extends StatelessWidget {
  const _HomePlaceholder({required this.profile});
  final ViewingProfile profile;

  @override
  Widget build(BuildContext context) => SafeArea(
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpacing.screenHorizontal),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const TobyWordmark(width: 96),
              const Spacer(),
              ProfileAvatar(name: profile.name, size: 46, showBorder: false),
            ],
          ),
          const SizedBox(height: 72),
          Text(
            'Welcome, ${profile.name}',
            style: Theme.of(
              context,
            ).textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: AppSpacing.small),
          const Text(
            'Your TOBY TV profile is ready.',
            style: TextStyle(color: AppColors.muted, fontSize: 17),
          ),
          const SizedBox(height: AppSpacing.extraLarge),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(AppSpacing.large),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(24),
              gradient: const LinearGradient(
                colors: [Color(0xFF111C39), Color(0xFF061120)],
              ),
              border: Border.all(color: AppColors.outline),
            ),
            child: const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.person_rounded,
                  color: AppColors.brandBlue,
                  size: 38,
                ),
                SizedBox(height: AppSpacing.medium),
                Text(
                  'One profile, made for you',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
                ),
                SizedBox(height: AppSpacing.small),
                Text(
                  'Movies, shows and personalized viewing features arrive in upcoming milestones.',
                  style: TextStyle(color: AppColors.muted, height: 1.4),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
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
