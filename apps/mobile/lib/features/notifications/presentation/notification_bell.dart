import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../application/notification_controller.dart';
import 'notifications_screen.dart';

class HomeNotificationBell extends ConsumerStatefulWidget {
  const HomeNotificationBell({required this.profileId, super.key});

  final String profileId;

  @override
  ConsumerState<HomeNotificationBell> createState() =>
      _HomeNotificationBellState();
}

class _HomeNotificationBellState extends ConsumerState<HomeNotificationBell> {
  @override
  void initState() {
    super.initState();
    scheduleMicrotask(
      () => mounted
          ? unawaited(
              ref
                  .read(notificationCenterProvider(widget.profileId).notifier)
                  .refreshUnreadCount(),
            )
          : null,
    );
  }

  @override
  Widget build(BuildContext context) {
    final count = ref.watch(
      notificationCenterProvider(
        widget.profileId,
      ).select((state) => state.unreadCount),
    );
    return Semantics(
      button: true,
      label: count == 0 ? 'Notifications' : 'Notifications, $count unread',
      child: SizedBox.square(
        dimension: 48,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned.fill(
              child: IconButton(
                key: const ValueKey('home-notification-bell'),
                tooltip: 'Notifications',
                onPressed: () => Navigator.of(context).push<void>(
                  MaterialPageRoute(
                    builder: (_) =>
                        NotificationsScreen(profileId: widget.profileId),
                  ),
                ),
                icon: const Icon(Icons.notifications_none_rounded),
              ),
            ),
            if (count > 0)
              Positioned(
                right: 0,
                top: 0,
                child: Container(
                  key: const ValueKey('notification-unread-badge'),
                  constraints: const BoxConstraints(
                    minWidth: 20,
                    minHeight: 20,
                  ),
                  padding: const EdgeInsets.symmetric(horizontal: 5),
                  decoration: const BoxDecoration(
                    color: Colors.redAccent,
                    borderRadius: BorderRadius.all(Radius.circular(10)),
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    count > 99 ? '99+' : '$count',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
