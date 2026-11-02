import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/application/auth_controller.dart';
import '../../auth/domain/auth_models.dart';
import '../../chat_requests/presentation/chat_requests_screen.dart';
import '../../admin/presentation/admin_dashboard_screen.dart';
import '../../catalogue/presentation/catalogue_browse_screen.dart';
import '../../discovery/presentation/continue_watching_screen.dart';
import '../../discovery/presentation/home_screen.dart';
import '../../discovery/presentation/my_list_screen.dart';
import '../../discovery/presentation/search_screen.dart';
import '../../downloads/application/local_download_manager.dart';
import '../../messaging/presentation/messages_screen.dart';
import '../../messaging/application/message_controller.dart';
import '../../notifications/application/push_notification_coordinator.dart';
import '../../notifications/presentation/notifications_screen.dart';
import '../../product/presentation/offline_banner.dart';
import '../../profile_blocks/presentation/blocked_viewers_screen.dart';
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

class _ProfileAppShellState extends ConsumerState<ProfileAppShell>
    with WidgetsBindingObserver {
  var _index = 0;
  var _showCatalogueBrowse = false;
  var _openingMore = false;
  final _visitedDestinations = <int>{0};
  late final ProviderSubscription<PushOpenRequest?> _pushOpenSubscription;
  var _openingPushNotification = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    ref.read(localDownloadManagerProvider);
    _pushOpenSubscription = ref.listenManual<PushOpenRequest?>(
      pushOpenRequestProvider,
      (_, request) {
        if (request == null) return;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _openPushNotification(request);
        });
      },
      fireImmediately: true,
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _pushOpenSubscription.close();
    super.dispose();
  }

  Future<void> _openPushNotification(PushOpenRequest request) async {
    if (_openingPushNotification || !mounted) return;
    _openingPushNotification = true;
    ref.read(pushOpenRequestProvider.notifier).consume(request.sequence);
    try {
      await Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder: (_) => NotificationsScreen(profileId: widget.profile.id),
        ),
      );
    } finally {
      _openingPushNotification = false;
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final realtime = ref.read(messageRealtimeProvider.notifier);
    if (state == AppLifecycleState.resumed) {
      realtime.resume();
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      realtime.pause();
    }
  }

  void _activateDestination(int index) {
    setState(() {
      _visitedDestinations.add(index);
      _index = index;
      if (index == 0) _showCatalogueBrowse = false;
    });
  }

  Future<void> _selectDestination(int index) async {
    if (index == 4) {
      if (_openingMore) return;
      _openingMore = true;
      try {
        final action = await showMoreSheet(context, resolveAdminAccess: true);
        if (!mounted || action == null) return;
        await _handleMoreAction(action);
      } finally {
        _openingMore = false;
      }
      return;
    }
    _activateDestination(index);
  }

  void _showCategories() => setState(() {
    _index = 0;
    _showCatalogueBrowse = true;
  });

  void _showHome() => setState(() {
    _index = 0;
    _showCatalogueBrowse = false;
  });

  void _browseMovies() {
    _activateDestination(0);
    Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => CatalogueBrowseScreen(
          profile: widget.profile,
          initialMoviesOnly: true,
        ),
      ),
    );
  }

  void _browseSeries() {
    _activateDestination(0);
    Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => CatalogueBrowseScreen(
          profile: widget.profile,
          initialSeriesOnly: true,
        ),
      ),
    );
  }

  Widget _buildDestination(int index) {
    if (!_visitedDestinations.contains(index)) {
      return SizedBox.shrink(key: ValueKey('unvisited-destination-$index'));
    }
    return switch (index) {
      0 => IndexedStack(
        index: _showCatalogueBrowse ? 1 : 0,
        children: [
          HomeScreen(
            profile: widget.profile,
            onShowMyList: () => _activateDestination(2),
            onShowContinueWatching: _showContinueWatching,
            onShowCategories: _showCategories,
          ),
          if (_showCatalogueBrowse)
            CatalogueBrowseScreen(
              profile: widget.profile,
              initialShowCategories: true,
              onExit: _showHome,
            )
          else
            const SizedBox.shrink(
              key: ValueKey('catalogue-browse-not-visited'),
            ),
        ],
      ),
      1 => const SearchScreen(),
      2 => MyListScreen(onExplore: () => _activateDestination(1)),
      3 => const DownloadsScreen(),
      _ => const SizedBox.shrink(),
    };
  }

  void _showContinueWatching() {
    Navigator.of(context).push<void>(
      MaterialPageRoute(builder: (_) => const ContinueWatchingScreen()),
    );
  }

  Future<void> _handleMoreAction(MoreAction action) async {
    switch (action) {
      case MoreAction.messages:
        await Navigator.of(
          context,
        ).push<void>(MaterialPageRoute(builder: (_) => const MessagesScreen()));
      case MoreAction.chatRequests:
        await Navigator.of(context).push<void>(
          MaterialPageRoute(builder: (_) => const ChatRequestsScreen()),
        );
      case MoreAction.blockedViewers:
        await Navigator.of(context).push<void>(
          MaterialPageRoute(builder: (_) => const BlockedViewersScreen()),
        );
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
          MaterialPageRoute(
            builder: (_) => ComingSoonScreen(ownerKey: widget.user.id),
          ),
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
              onDeleteAccount: () => ref
                  .read(authControllerProvider.notifier)
                  .deleteAccount(
                    clearLocalAccountData: ref
                        .read(localDownloadManagerProvider.notifier)
                        .deleteAllOwned,
                  ),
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
    final isDesktop = MediaQuery.sizeOf(context).width >= 960;
    final screens = List<Widget>.generate(4, _buildDestination);
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      extendBody: true,
      body: Column(
        children: [
          if (isDesktop)
            TobyDesktopNavigation(
              currentIndex: _index,
              onSelected: _selectDestination,
              onBrowseMovies: _browseMovies,
              onBrowseSeries: _browseSeries,
            ),
          Expanded(
            child: Stack(
              children: [
                IndexedStack(index: _index, children: screens),
                const _MessageRealtimeSessionAnchor(),
                const Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  child: GlobalOfflineBanner(),
                ),
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: isDesktop
          ? null
          : TobyBottomNavigation(
              currentIndex: _index,
              onSelected: _selectDestination,
            ),
    );
  }
}

class _MessageRealtimeSessionAnchor extends ConsumerWidget {
  const _MessageRealtimeSessionAnchor();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Keep the owner-scoped realtime session alive without rebuilding the
    // entire navigation shell for message, receipt, or unread events.
    ref.watch(messageRealtimeProvider.select((state) => state.connected));
    return const SizedBox.shrink(
      key: ValueKey('message-realtime-session-anchor'),
    );
  }
}
