import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/application/auth_controller.dart';
import '../../messaging/application/message_controller.dart';
import '../../messaging/domain/message_models.dart';
import '../data/notification_repository.dart';
import '../domain/notification_models.dart';

final notificationRepositoryProvider = Provider<NotificationRepository>(
  (ref) => HttpNotificationRepository(
    ref.watch(authApiClientProvider),
    ref.watch(firebaseAuthGatewayProvider),
  ),
);

class NotificationCenterState {
  const NotificationCenterState({
    this.items = const [],
    this.unreadCount = 0,
    this.nextCursor,
    this.loading = false,
    this.loadingMore = false,
    this.error,
    this.markingAll = false,
  });
  final List<TobyNotification> items;
  final int unreadCount;
  final String? nextCursor;
  final bool loading;
  final bool loadingMore;
  final String? error;
  final bool markingAll;

  NotificationCenterState copyWith({
    List<TobyNotification>? items,
    int? unreadCount,
    String? nextCursor,
    bool clearCursor = false,
    bool? loading,
    bool? loadingMore,
    String? error,
    bool clearError = false,
    bool? markingAll,
  }) => NotificationCenterState(
    items: items ?? this.items,
    unreadCount: unreadCount ?? this.unreadCount,
    nextCursor: clearCursor ? null : nextCursor ?? this.nextCursor,
    loading: loading ?? this.loading,
    loadingMore: loadingMore ?? this.loadingMore,
    error: clearError ? null : error ?? this.error,
    markingAll: markingAll ?? this.markingAll,
  );
}

final notificationCenterProvider = NotifierProvider.autoDispose
    .family<NotificationCenterController, NotificationCenterState, String>(
      NotificationCenterController.new,
    );

class NotificationCenterController extends Notifier<NotificationCenterState> {
  NotificationCenterController(this.ownerKey);

  final String ownerKey;
  Future<void>? _countRequest;
  Future<void>? _feedRequest;
  Future<void>? _moreRequest;
  final _readRequests = <String, Future<void>>{};
  var _generation = 0;

  @override
  NotificationCenterState build() {
    _generation++;
    _countRequest = null;
    _feedRequest = null;
    _moreRequest = null;
    _readRequests.clear();
    ref.listen(messageRealtimeProvider, (previous, next) {
      if (next.notificationSequence != previous?.notificationSequence &&
          next.event?.type == MessageRealtimeEventType.messageCreated) {
        mergeRealtime(TobyNotification.fromJson(next.event!.notification));
      }
    });
    ref.onDispose(() => _generation++);
    return const NotificationCenterState();
  }

  Future<void> refreshUnreadCount() => _countRequest ??= _refreshCount()
      .whenComplete(() => _countRequest = null);

  Future<void> _refreshCount() async {
    final generation = _generation;
    final realtimeSequence = ref
        .read(messageRealtimeProvider)
        .notificationSequence;
    try {
      final count = await ref
          .read(notificationRepositoryProvider)
          .unreadCount();
      if (_current(generation)) {
        final realtimeAdvanced =
            ref.read(messageRealtimeProvider).notificationSequence !=
            realtimeSequence;
        state = state.copyWith(
          unreadCount: realtimeAdvanced && state.unreadCount > count
              ? state.unreadCount
              : count,
        );
      }
    } catch (_) {
      // The Home bell is non-blocking; the feed provides explicit Retry feedback.
    }
  }

  Future<void> refresh() =>
      _feedRequest ??= _refresh().whenComplete(() => _feedRequest = null);

  Future<void> _refresh() async {
    final generation = ++_generation;
    state = state.copyWith(loading: true, clearError: true);
    try {
      final page = await ref.read(notificationRepositoryProvider).list();
      if (!_current(generation)) return;
      state = state.copyWith(
        items: page.items,
        nextCursor: page.nextCursor,
        clearCursor: page.nextCursor == null,
        loading: false,
        clearError: true,
      );
      unawaited(refreshUnreadCount());
    } catch (_) {
      if (_current(generation)) {
        state = state.copyWith(
          loading: false,
          error: 'Notifications could not be loaded. Try again.',
        );
      }
    }
  }

  Future<void> loadMore() =>
      _moreRequest ??= _loadMore().whenComplete(() => _moreRequest = null);

  Future<void> _loadMore() async {
    final cursor = state.nextCursor;
    if (cursor == null) return;
    final generation = _generation;
    state = state.copyWith(loadingMore: true, clearError: true);
    try {
      final page = await ref
          .read(notificationRepositoryProvider)
          .list(cursor: cursor);
      if (!_current(generation)) return;
      final byId = {for (final item in state.items) item.id: item};
      for (final item in page.items) {
        byId[item.id] = item;
      }
      state = state.copyWith(
        items: byId.values.toList(growable: false),
        nextCursor: page.nextCursor,
        clearCursor: page.nextCursor == null,
        loadingMore: false,
      );
    } catch (_) {
      if (_current(generation)) {
        state = state.copyWith(
          loadingMore: false,
          error: 'More notifications could not be loaded.',
        );
      }
    }
  }

  Future<void> markRead(String id) {
    return _readRequests[id] ??= _markRead(id).whenComplete(() {
      _readRequests.remove(id);
    });
  }

  Future<void> _markRead(String id) async {
    final index = state.items.indexWhere((item) => item.id == id);
    if (index < 0 || state.items[index].read) return;
    final generation = _generation;
    final previous = state;
    final items = [...state.items]
      ..[index] = state.items[index].copyWith(read: true);
    state = state.copyWith(
      items: items,
      unreadCount: state.unreadCount > 0 ? state.unreadCount - 1 : 0,
    );
    try {
      await ref.read(notificationRepositoryProvider).markRead(id);
    } catch (_) {
      if (_current(generation)) {
        state = previous.copyWith(
          error: 'The notification could not be marked read.',
        );
      }
    }
  }

  Future<void> markAllRead() async {
    if (state.markingAll) return;
    final generation = _generation;
    final previous = state;
    state = state.copyWith(
      items: [for (final item in state.items) item.copyWith(read: true)],
      unreadCount: 0,
      markingAll: true,
      clearError: true,
    );
    try {
      await ref.read(notificationRepositoryProvider).markAllRead();
      if (_current(generation)) state = state.copyWith(markingAll: false);
    } catch (_) {
      if (_current(generation)) {
        state = previous.copyWith(
          error: 'Notifications could not be marked read.',
        );
      }
    }
  }

  void reconcileRestrictedActor(String publicProfileId) {
    var unreadRemoved = 0;
    final items = [
      for (final item in state.items)
        if (item.actor?.publicProfileId == publicProfileId &&
            (item.type == TobyNotificationType.chatRequestReceived ||
                item.type == TobyNotificationType.chatRequestAccepted))
          (() {
            if (!item.read) unreadRemoved++;
            return item.copyWith(read: true, clearAction: true);
          })()
        else
          item,
    ];
    final nextCount = state.unreadCount - unreadRemoved;
    state = state.copyWith(
      items: items,
      unreadCount: nextCount > 0 ? nextCount : 0,
    );
  }

  void mergeRealtime(TobyNotification notification) {
    if (state.items.any((item) => item.id == notification.id)) return;
    state = state.copyWith(
      items: [notification, ...state.items],
      unreadCount: notification.read
          ? state.unreadCount
          : state.unreadCount + 1,
    );
  }

  bool _current(int generation) => ref.mounted && generation == _generation;
}
