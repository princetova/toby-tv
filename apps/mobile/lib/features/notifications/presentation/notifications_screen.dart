import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_theme.dart';
import '../../catalogue/presentation/movie_details_screen.dart';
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
              Expanded(child: Text(state.error!)),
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
          child: Text(
            'You have no notifications yet.',
            textAlign: TextAlign.center,
          ),
        ),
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
            itemCount: leading.length + state.items.length + trailing.length,
            itemBuilder: (context, index) {
              if (index < leading.length) return leading[index];
              final itemIndex = index - leading.length;
              if (itemIndex < state.items.length) {
                final item = state.items[itemIndex];
                return _NotificationTile(
                  key: ValueKey(item.id),
                  item: item,
                  onTap: () => _open(item),
                );
              }
              return trailing[itemIndex - state.items.length];
            },
          ),
        ),
      ),
    );
  }

  void _open(TobyNotification item) {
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
      NotificationActionKind.privateConversation
          when action.publicProfileId != null =>
        MaterialPageRoute<void>(
          builder: (_) => PrivateConversationScreen(
            publicProfileId: action.publicProfileId!,
          ),
        ),
      _ => null,
    };
    if (route != null) Navigator.of(context).push<void>(route);
  }
}

class _NotificationTile extends StatelessWidget {
  const _NotificationTile({required this.item, required this.onTap, super.key});
  final TobyNotification item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final actor = item.actor;
    final system = item.type == TobyNotificationType.systemAnnouncement;
    return Material(
      color: item.read
          ? Colors.transparent
          : context.tobyColors.layeredSurface.withValues(alpha: 0.65),
      child: ListTile(
        onTap: onTap,
        minLeadingWidth: 48,
        leading: system
            ? Image.asset(
                'assets/branding/toby_tv_monogram.png',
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
              ),
        title: Text(
          actor == null || system
              ? item.title
              : '${actor.displayName} ${item.body}',
          style: TextStyle(
            fontWeight: item.read ? FontWeight.w500 : FontWeight.w800,
          ),
        ),
        subtitle: Text(
          system ? item.body : _relativeTime(item.createdAt),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        trailing: item.read
            ? null
            : const Icon(Icons.circle, size: 9, color: Colors.redAccent),
      ),
    );
  }
}

String _relativeTime(DateTime value) {
  final elapsed = DateTime.now().toUtc().difference(value.toUtc());
  if (elapsed.inMinutes < 1) return 'Just now';
  if (elapsed.inHours < 1) return '${elapsed.inMinutes}m ago';
  if (elapsed.inDays < 1) return '${elapsed.inHours}h ago';
  return '${elapsed.inDays}d ago';
}
