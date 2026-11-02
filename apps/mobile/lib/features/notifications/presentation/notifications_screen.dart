import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_theme.dart';
import '../../catalogue/presentation/movie_details_screen.dart';
import '../../catalogue/presentation/series_details_screen.dart';
import '../../catalogue/presentation/episode_information_screen.dart';
import '../../chat_requests/presentation/chat_requests_screen.dart';
import '../../profile/presentation/public_profile_screen.dart';
import '../../messaging/presentation/private_conversation_screen.dart';
import '../../profile/presentation/widgets/profile_avatar.dart';
import '../application/notification_controller.dart';
import '../domain/notification_models.dart';

class NotificationsScreen extends ConsumerStatefulWidget {
  const NotificationsScreen({required this.profileId, super.key});

  final String profileId;

  @override
  ConsumerState<NotificationsScreen> createState() =>
      _NotificationsScreenState();
}

class _NotificationsScreenState extends ConsumerState<NotificationsScreen> {
  var _openingNotification = false;

  @override
  void initState() {
    super.initState();
    scheduleMicrotask(() {
      if (mounted) {
        unawaited(
          ref
              .read(notificationCenterProvider(widget.profileId).notifier)
              .refresh(),
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(notificationCenterProvider(widget.profileId));
    final controller = ref.read(
      notificationCenterProvider(widget.profileId).notifier,
    );
    final showEmpty =
        !state.loading && state.items.isEmpty && state.error == null;
    final leading = <Widget>[
      if (state.loading) const LinearProgressIndicator(),
      if (state.error != null)
        Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              const Expanded(
                child: Text(
                  'We couldn’t load your notifications. Check your connection and retry.',
                ),
              ),
              TextButton(
                onPressed: controller.refresh,
                child: const Text('Retry'),
              ),
            ],
          ),
        ),
      if (showEmpty)
        const Padding(
          key: ValueKey('notifications-empty'),
          padding: EdgeInsets.all(32),
          child: Text('You’re all caught up.', textAlign: TextAlign.center),
        ),
      if (state.loading && state.items.isEmpty)
        const _NotificationLoadingState(),
    ];
    final trailing = <Widget>[
      if (state.loadingMore) const Center(child: CircularProgressIndicator()),
      if (state.nextCursor != null)
        TextButton(
          key: const ValueKey('notifications-load-more'),
          onPressed: state.loadingMore ? null : controller.loadMore,
          child: const Text('Load more'),
        ),
      const SizedBox(height: 32),
    ];
    return Scaffold(
      backgroundColor: Theme.of(context).brightness == Brightness.dark
          ? const Color(0xFF03060A)
          : context.tobyColors.pageBackground,
      appBar: AppBar(
        title: const Text('Notifications'),
        actions: [
          TextButton(
            key: const ValueKey('notifications-mark-all-read'),
            onPressed: state.unreadCount == 0 || state.markingAll
                ? null
                : controller.markAllRead,
            child: const Text('Mark all read'),
          ),
        ],
      ),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: controller.refresh,
          child: ListView.builder(
            key: const ValueKey('notification-feed'),
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
            itemCount: leading.length + state.items.length + trailing.length,
            itemBuilder: (context, index) {
              if (index < leading.length) {
                return _readingWidth(leading[index]);
              }
              final itemIndex = index - leading.length;
              if (itemIndex < state.items.length) {
                final item = state.items[itemIndex];
                return _readingWidth(
                  _NotificationTile(
                    key: ValueKey(item.id),
                    item: item,
                    onTap: () => unawaited(_open(item)),
                  ),
                );
              }
              return _readingWidth(trailing[itemIndex - state.items.length]);
            },
          ),
        ),
      ),
    );
  }

  Widget _readingWidth(Widget child) => Align(
    alignment: Alignment.topCenter,
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 760),
      child: child,
    ),
  );

  Future<void> _open(TobyNotification item) async {
    if (_openingNotification) return;
    if (!item.read) {
      unawaited(
        ref
            .read(notificationCenterProvider(widget.profileId).notifier)
            .markRead(item.id),
      );
    }
    final action = item.action;
    if (action == null) return;
    final route = switch (action.kind) {
      NotificationActionKind.chatRequests => MaterialPageRoute<void>(
        builder: (_) => const ChatRequestsScreen(),
      ),
      NotificationActionKind.publicProfile
          when action.publicProfileId != null =>
        MaterialPageRoute<void>(
          builder: (_) =>
              PublicProfileScreen(publicProfileId: action.publicProfileId!),
        ),
      NotificationActionKind.movieComments when action.titleSlug != null =>
        MaterialPageRoute<void>(
          builder: (_) => MovieDetailsScreen(slug: action.titleSlug!),
        ),
      NotificationActionKind.movieDetails when action.titleSlug != null =>
        MaterialPageRoute<void>(
          builder: (_) => MovieDetailsScreen(slug: action.titleSlug!),
        ),
      NotificationActionKind.seriesDetails when action.titleSlug != null =>
        MaterialPageRoute<void>(
          builder: (_) => SeriesDetailsScreen(slug: action.titleSlug!),
        ),
      NotificationActionKind.episodeComments
          when action.seriesId != null &&
              action.seriesSlug != null &&
              action.seasonNumber != null &&
              action.episodeNumber != null =>
        MaterialPageRoute<void>(
          builder: (_) => EpisodeInformationScreen(
            seriesId: action.seriesId!,
            seriesSlug: action.seriesSlug!,
            seasonNumber: action.seasonNumber!,
            episodeNumber: action.episodeNumber!,
          ),
        ),
      NotificationActionKind.privateConversation
          when action.publicProfileId != null =>
        MaterialPageRoute<void>(
          builder: (_) => PrivateConversationScreen(
            publicProfileId: action.publicProfileId!,
          ),
        ),
      _ => null,
    };
    if (route == null || !mounted) return;
    _openingNotification = true;
    try {
      await Navigator.of(context).push<void>(route);
    } finally {
      _openingNotification = false;
    }
  }
}

class _NotificationTile extends StatelessWidget {
  const _NotificationTile({required this.item, required this.onTap, super.key});
  final TobyNotification item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final actor = item.actor;
    final system =
        item.type == TobyNotificationType.systemAnnouncement ||
        item.type == TobyNotificationType.titleReleased;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: item.read
            ? Colors.transparent
            : Theme.of(context).colorScheme.primary.withValues(alpha: 0.075),
        border: Border(
          left: BorderSide(
            color: item.read
                ? Colors.transparent
                : Theme.of(context).colorScheme.primary,
            width: 2,
          ),
          bottom: BorderSide(
            color: context.tobyColors.subtleBorder.withValues(alpha: 0.44),
          ),
        ),
      ),
      child: Material(
        color: Colors.transparent,
        child: ListTile(
          onTap: onTap,
          minLeadingWidth: 48,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 12,
            vertical: 10,
          ),
          leading: system
              ? Image.asset(
                  'assets/branding/toby_tv_monogram2.png',
                  width: 40,
                  height: 40,
                  fit: BoxFit.contain,
                  errorBuilder: (_, _, _) =>
                      const Icon(Icons.live_tv_rounded, size: 36),
                )
              : ProfileAvatar(
                  name: actor?.displayName ?? 'TOBY TV member',
                  avatarRef: actor?.avatarRef,
                  size: 40,
                  showBorder: false,
                ),
          title: actor == null || system
              ? Text(
                  item.title,
                  style: TextStyle(
                    fontWeight: item.read ? FontWeight.w600 : FontWeight.w700,
                  ),
                )
              : Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: actor.displayName,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      TextSpan(
                        text: ' ${item.body}',
                        style: TextStyle(
                          fontWeight: item.read
                              ? FontWeight.w400
                              : FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
          subtitle: system
              ? Text(item.body, maxLines: 2, overflow: TextOverflow.ellipsis)
              : Padding(
                  padding: const EdgeInsets.only(top: 5),
                  child: Text(
                    _relativeTime(item.createdAt),
                    style: TextStyle(
                      color: context.tobyColors.subduedText,
                      fontSize: 12,
                    ),
                  ),
                ),
          trailing: item.read
              ? null
              : Icon(
                  Icons.circle,
                  size: 8,
                  color: Theme.of(context).colorScheme.primary,
                ),
        ),
      ),
    );
  }
}

class _NotificationLoadingState extends StatelessWidget {
  const _NotificationLoadingState();

  @override
  Widget build(BuildContext context) => Column(
    children: List.generate(
      5,
      (index) => Container(
        height: 68,
        margin: EdgeInsets.only(bottom: index == 4 ? 0 : 1),
        decoration: BoxDecoration(
          color: context.tobyColors.layeredSurface,
          borderRadius: BorderRadius.circular(10),
        ),
      ),
    ),
  );
}

String _relativeTime(DateTime value) {
  final elapsed = DateTime.now().toUtc().difference(value.toUtc());
  if (elapsed.inMinutes < 1) return 'Just now';
  if (elapsed.inHours < 1) return '${elapsed.inMinutes}m ago';
  if (elapsed.inDays < 1) return '${elapsed.inHours}h ago';
  return '${elapsed.inDays}d ago';
}
