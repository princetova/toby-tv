import 'dart:async';
import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/application/auth_controller.dart';
import '../../auth/domain/auth_models.dart';
import '../../profile/application/viewing_profile_controller.dart';
import '../../social_media/domain/social_media_asset.dart';
import '../data/message_repository.dart';
import '../data/message_send_timing.dart';
import '../domain/message_models.dart';

final messagingOwnerProvider = Provider<String?>((ref) {
  final account = ref.watch(
    authControllerProvider.select(
      (state) =>
          state.value?.isAuthenticated == true ? state.value?.user?.id : null,
    ),
  );
  final profile = ref.watch(
    viewingProfileControllerProvider.select((state) => state.value?.id),
  );
  return account == null || profile == null ? null : '$account:$profile';
});

final messageRepositoryProvider = Provider<MessageRepository>(
  (ref) => HttpMessageRepository(
    ref.watch(authApiClientProvider),
    ref.watch(firebaseAuthGatewayProvider),
  ),
);

class MessageRealtimeState {
  const MessageRealtimeState({
    this.connected = false,
    this.totalUnreadCount = 0,
    this.sequence = 0,
    this.notificationSequence = 0,
    this.reconciliationSequence = 0,
    this.event,
  });

  final bool connected;
  final int totalUnreadCount;
  final int sequence;
  final int notificationSequence;
  final int reconciliationSequence;
  final MessageRealtimeEvent? event;

  MessageRealtimeState copyWith({
    bool? connected,
    int? totalUnreadCount,
    int? sequence,
    int? notificationSequence,
    int? reconciliationSequence,
    MessageRealtimeEvent? event,
  }) => MessageRealtimeState(
    connected: connected ?? this.connected,
    totalUnreadCount: totalUnreadCount ?? this.totalUnreadCount,
    sequence: sequence ?? this.sequence,
    notificationSequence: notificationSequence ?? this.notificationSequence,
    reconciliationSequence:
        reconciliationSequence ?? this.reconciliationSequence,
    event: event ?? this.event,
  );
}

final messageRealtimeProvider =
    NotifierProvider.autoDispose<
      MessageRealtimeController,
      MessageRealtimeState
    >(MessageRealtimeController.new);

class MessageRealtimeController extends Notifier<MessageRealtimeState> {
  StreamSubscription<MessageRealtimeEvent>? _subscription;
  Future<void>? _connectionRequest;
  Future<void>? _reconcileRequest;
  Timer? _reconnectTimer;
  MessageRepository? _repository;
  String? _owner;
  String? _activeConversation;
  var _generation = 0;
  var _reconnectAttempt = 0;
  var _paused = false;
  var _hasConnected = false;
  final _queuedDelivery = <String, PrivateTextMessage>{};
  final _deliveryRequests = <String, Future<void>>{};

  @override
  MessageRealtimeState build() {
    _subscription?.cancel();
    _subscription = null;
    _connectionRequest = null;
    _reconcileRequest = null;
    _reconnectTimer?.cancel();
    _reconnectAttempt = 0;
    _hasConnected = false;
    _queuedDelivery.clear();
    _deliveryRequests.clear();
    _generation++;
    _owner = ref.watch(messagingOwnerProvider);
    _repository = _owner == null ? null : ref.read(messageRepositoryProvider);
    ref.onDispose(() {
      _generation++;
      _reconnectTimer?.cancel();
      unawaited(_subscription?.cancel());
    });
    if (_repository != null) {
      scheduleMicrotask(() {
        if (ref.mounted) {
          unawaited(_connectAndReconcile());
        }
      });
    }
    return const MessageRealtimeState();
  }

  Future<void> _connect() => _connectionRequest ??= _openConnection()
      .whenComplete(() => _connectionRequest = null);

  Future<void> _connectAndReconcile() async {
    await _connect();
    await reconcile();
  }

  Future<void> _openConnection() async {
    if (_paused || _repository == null || _subscription != null) return;
    final generation = _generation;
    try {
      final stream = await _repository!.events();
      if (!_current(generation) || _paused) return;
      final reconnecting = _hasConnected;
      _hasConnected = true;
      _reconnectAttempt = 0;
      state = state.copyWith(
        connected: true,
        reconciliationSequence: reconnecting
            ? state.reconciliationSequence + 1
            : state.reconciliationSequence,
      );
      _subscription = stream.listen(
        (event) {
          if (!_current(generation)) return;
          final message = event.message;
          final visible =
              event.type == MessageRealtimeEventType.messageCreated &&
              _activeConversation == event.peer.publicProfileId;
          state = state.copyWith(
            connected: true,
            totalUnreadCount:
                event.type == MessageRealtimeEventType.messageCreated &&
                    !visible
                ? max(state.totalUnreadCount, event.totalUnreadCount)
                : state.totalUnreadCount,
            sequence: state.sequence + 1,
            notificationSequence:
                event.type == MessageRealtimeEventType.messageCreated
                ? state.notificationSequence + 1
                : state.notificationSequence,
            event: event,
          );
          if (!visible && message != null) {
            unawaited(
              acknowledgeDelivered(event.peer.publicProfileId, message),
            );
          }
        },
        onError: (_) {
          if (!_current(generation)) return;
          _subscription = null;
          state = state.copyWith(connected: false);
          _scheduleReconnect(generation);
        },
        onDone: () {
          if (!_current(generation)) return;
          _subscription = null;
          state = state.copyWith(connected: false);
          _scheduleReconnect(generation);
        },
      );
    } catch (_) {
      if (!_current(generation)) return;
      state = state.copyWith(connected: false);
      _scheduleReconnect(generation);
    }
  }

  void _scheduleReconnect(int generation) {
    if (_paused || _reconnectTimer != null) return;
    final seconds = min(30, 2 << min(_reconnectAttempt, 4));
    _reconnectAttempt++;
    _reconnectTimer = Timer(Duration(seconds: seconds), () {
      _reconnectTimer = null;
      if (_current(generation)) {
        unawaited(_connectAndReconcile());
      }
    });
  }

  Future<void> reconcile() {
    final activeRequest = _reconcileRequest;
    if (activeRequest != null) return activeRequest;

    late final Future<void> request;
    request = _reconcileUnread().whenComplete(() {
      if (identical(_reconcileRequest, request)) {
        _reconcileRequest = null;
      }
    });
    _reconcileRequest = request;
    return request;
  }

  Future<void> _reconcileUnread() async {
    final generation = _generation;
    final sequence = state.sequence;
    try {
      final count = await _repository?.unreadCount();
      if (count != null && _current(generation)) {
        state = state.copyWith(
          totalUnreadCount: state.sequence != sequence
              ? max(state.totalUnreadCount, count)
              : count,
        );
      }
    } catch (_) {
      // Realtime/unread state is non-blocking; authoritative screens expose Retry.
    }
  }

  void setActiveConversation(String? publicProfileId) {
    _activeConversation = publicProfileId;
  }

  void reconcileRead(MessageReadState read) {
    state = state.copyWith(totalUnreadCount: read.totalUnreadCount);
  }

  Future<void> acknowledgeDelivered(
    String publicProfileId,
    PrivateTextMessage message,
  ) {
    final queued = _queuedDelivery[publicProfileId];
    if (queued == null || _isAfter(message, queued)) {
      _queuedDelivery[publicProfileId] = message;
    }
    return _deliveryRequests[publicProfileId] ??= _drainDelivery(
      publicProfileId,
    ).whenComplete(() => _deliveryRequests.remove(publicProfileId));
  }

  Future<void> _drainDelivery(String publicProfileId) async {
    while (_queuedDelivery.containsKey(publicProfileId)) {
      final message = _queuedDelivery.remove(publicProfileId)!;
      final generation = _generation;
      try {
        await _repository?.markDelivered(
          publicProfileId: publicProfileId,
          throughMessageId: message.id,
        );
      } catch (_) {
        // Reconnect/list reconciliation safely retries the monotonic cursor.
      }
      if (!_current(generation)) return;
    }
  }

  bool _isAfter(PrivateTextMessage candidate, PrivateTextMessage current) =>
      candidate.createdAt.isAfter(current.createdAt) ||
      (candidate.createdAt == current.createdAt &&
          candidate.id.compareTo(current.id) > 0);

  void pause() {
    _paused = true;
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    unawaited(_subscription?.cancel());
    _subscription = null;
    state = state.copyWith(connected: false);
  }

  void resume() {
    if (!_paused) return;
    _paused = false;
    unawaited(_connectAndReconcile());
  }

  bool _current(int generation) =>
      ref.mounted && generation == _generation && _owner != null;
}

final messagesProvider =
    NotifierProvider.autoDispose<MessagesController, MessagesState>(
      MessagesController.new,
    );

final privateConversationProvider = NotifierProvider.autoDispose
    .family<PrivateConversationController, PrivateConversationState, String>(
      PrivateConversationController.new,
    );

class MessagesState {
  const MessagesState({
    this.items = const [],
    this.nextCursor,
    this.loaded = false,
    this.loading = false,
    this.loadingMore = false,
    this.error,
  });

  final List<ConversationSummary> items;
  final String? nextCursor;
  final bool loaded;
  final bool loading;
  final bool loadingMore;
  final String? error;

  MessagesState copyWith({
    List<ConversationSummary>? items,
    String? nextCursor,
    bool clearCursor = false,
    bool? loaded,
    bool? loading,
    bool? loadingMore,
    String? error,
    bool clearError = false,
  }) => MessagesState(
    items: items ?? this.items,
    nextCursor: clearCursor ? null : nextCursor ?? this.nextCursor,
    loaded: loaded ?? this.loaded,
    loading: loading ?? this.loading,
    loadingMore: loadingMore ?? this.loadingMore,
    error: clearError ? null : error ?? this.error,
  );
}

class MessagesController extends Notifier<MessagesState> {
  MessageRepository? _repository;
  var _generation = 0;
  Future<void>? _refreshRequest;
  Future<void>? _moreRequest;

  @override
  MessagesState build() {
    final owner = ref.watch(messagingOwnerProvider);
    _generation++;
    _refreshRequest = null;
    _moreRequest = null;
    _repository = owner == null ? null : ref.read(messageRepositoryProvider);
    ref.listen(messageRealtimeProvider, (previous, next) {
      if (next.reconciliationSequence != previous?.reconciliationSequence) {
        unawaited(refresh());
      }
      if (next.sequence != previous?.sequence &&
          next.event?.type == MessageRealtimeEventType.messageCreated) {
        mergeRealtime(next.event!);
      }
    });
    ref.onDispose(() => _generation++);
    return const MessagesState();
  }

  Future<void> refresh() => _refreshRequest ??= _load(
    false,
  ).whenComplete(() => _refreshRequest = null);

  Future<void> loadMore() =>
      _moreRequest ??= _load(true).whenComplete(() => _moreRequest = null);

  Future<void> _load(bool more) async {
    if (more && (state.loading || state.nextCursor == null)) return;
    final generation = _generation;
    state = state.copyWith(loading: !more, loadingMore: more, clearError: true);
    try {
      final repository = _repository;
      if (repository == null) throw StateError('No active profile');
      final page = await repository.conversations(
        cursor: more ? state.nextCursor : null,
      );
      if (!_current(generation)) return;
      final byId = <String, ConversationSummary>{
        if (more)
          for (final item in state.items) item.id: item,
        for (final item in page.items) item.id: item,
      };
      state = state.copyWith(
        items: byId.values.toList(growable: false),
        nextCursor: page.nextCursor,
        clearCursor: page.nextCursor == null,
        loaded: true,
        loading: false,
        loadingMore: false,
      );
      for (final item in page.items) {
        if (item.deliveryCandidateMessageId == item.latestMessage.id) {
          unawaited(
            ref
                .read(messageRealtimeProvider.notifier)
                .acknowledgeDelivered(
                  item.peer.publicProfileId,
                  item.latestMessage,
                ),
          );
        }
      }
    } catch (_) {
      if (_current(generation)) {
        state = state.copyWith(
          loading: false,
          loadingMore: false,
          error: 'Messages could not be loaded. Check your connection.',
        );
      }
    }
  }

  void mergeSent(String publicProfileId, PrivateTextMessage message) {
    final index = state.items.indexWhere(
      (item) => item.peer.publicProfileId == publicProfileId,
    );
    if (index < 0) return;
    final previous = state.items[index];
    final updated = previous.copyWith(
      latestMessage: message,
      updatedAt: message.createdAt,
    );
    state = state.copyWith(
      items: [
        updated,
        for (var i = 0; i < state.items.length; i++)
          if (i != index) state.items[i],
      ],
    );
  }

  void mergeRealtime(MessageRealtimeEvent event) {
    if (!state.loaded) return;
    final message = event.message;
    if (message == null) return;
    final index = state.items.indexWhere(
      (item) => item.id == event.conversationId,
    );
    final previous = index < 0 ? null : state.items[index];
    final incomingIsLatest =
        previous == null ||
        message.createdAt.isAfter(previous.updatedAt) ||
        (message.createdAt == previous.updatedAt &&
            message.id.compareTo(previous.latestMessage.id) > 0);
    final updated = previous == null
        ? ConversationSummary(
            id: event.conversationId,
            peer: event.peer,
            latestMessage: message,
            updatedAt: message.createdAt,
            unreadCount: event.conversationUnreadCount,
          )
        : previous.copyWith(
            latestMessage: incomingIsLatest ? message : null,
            updatedAt: incomingIsLatest ? message.createdAt : null,
            unreadCount: max(
              previous.unreadCount,
              event.conversationUnreadCount,
            ),
          );
    final items =
        [
          updated,
          for (var i = 0; i < state.items.length; i++)
            if (i != index) state.items[i],
        ]..sort(
          (a, b) => b.updatedAt.compareTo(a.updatedAt) != 0
              ? b.updatedAt.compareTo(a.updatedAt)
              : b.id.compareTo(a.id),
        );
    state = state.copyWith(items: items);
  }

  void reconcileRead(String conversationId, int unreadCount) {
    state = state.copyWith(
      items: [
        for (final item in state.items)
          if (item.id == conversationId)
            item.copyWith(unreadCount: unreadCount)
          else
            item,
      ],
    );
  }

  bool _current(int generation) => ref.mounted && generation == _generation;
}

class PrivateConversationState {
  const PrivateConversationState({
    this.peer,
    this.items = const [],
    this.nextCursor,
    this.loaded = false,
    this.loading = false,
    this.loadingMore = false,
    this.sending = false,
    this.canSend = false,
    this.peerReceipt = const ConversationReceiptState(),
    this.actingMessageIds = const {},
    this.error,
  });

  final MessagePeer? peer;
  final List<PrivateTextMessage> items;
  final String? nextCursor;
  final bool loaded;
  final bool loading;
  final bool loadingMore;
  final bool sending;
  final bool canSend;
  final ConversationReceiptState peerReceipt;
  final Set<String> actingMessageIds;
  final String? error;

  PrivateConversationState copyWith({
    MessagePeer? peer,
    List<PrivateTextMessage>? items,
    String? nextCursor,
    bool clearCursor = false,
    bool? loaded,
    bool? loading,
    bool? loadingMore,
    bool? sending,
    bool? canSend,
    ConversationReceiptState? peerReceipt,
    Set<String>? actingMessageIds,
    String? error,
    bool clearError = false,
  }) => PrivateConversationState(
    peer: peer ?? this.peer,
    items: items ?? this.items,
    nextCursor: clearCursor ? null : nextCursor ?? this.nextCursor,
    loaded: loaded ?? this.loaded,
    loading: loading ?? this.loading,
    loadingMore: loadingMore ?? this.loadingMore,
    sending: sending ?? this.sending,
    canSend: canSend ?? this.canSend,
    peerReceipt: peerReceipt ?? this.peerReceipt,
    actingMessageIds: actingMessageIds ?? this.actingMessageIds,
    error: clearError ? null : error ?? this.error,
  );
}

class PrivateConversationController extends Notifier<PrivateConversationState> {
  PrivateConversationController(this.publicProfileId);

  final String publicProfileId;
  MessageRepository? _repository;
  var _generation = 0;
  Future<void>? _refreshRequest;
  Future<void>? _moreRequest;
  Future<PrivateTextMessage?>? _sendRequest;
  final _textRequests = <String, Future<PrivateTextMessage?>>{};
  var _pendingSends = 0;
  final _actionRequests = <String, Future<Object?>>{};
  final _forwardOperationIds = <String, String>{};
  Future<void>? _readRequest;
  PrivateTextMessage? _queuedReadMessage;
  String? _operationKey;
  String? _operationId;

  @override
  PrivateConversationState build() {
    final owner = ref.watch(messagingOwnerProvider);
    _generation++;
    _refreshRequest = null;
    _moreRequest = null;
    _sendRequest = null;
    _textRequests.clear();
    _pendingSends = 0;
    _actionRequests.clear();
    _forwardOperationIds.clear();
    _readRequest = null;
    _queuedReadMessage = null;
    _operationKey = null;
    _operationId = null;
    _repository = owner == null ? null : ref.read(messageRepositoryProvider);
    ref.listen(messageRealtimeProvider, (previous, next) {
      if (next.reconciliationSequence != previous?.reconciliationSequence) {
        unawaited(refresh());
      }
      if (next.sequence != previous?.sequence &&
          next.event?.peer.publicProfileId == publicProfileId) {
        final event = next.event!;
        switch (event.type) {
          case MessageRealtimeEventType.messageCreated:
            _mergeRealtime(event);
          case MessageRealtimeEventType.receiptUpdated:
            _mergeReceipt(event.receipt);
          case MessageRealtimeEventType.messageUpdated:
          case MessageRealtimeEventType.messageDeleted:
            _mergeMutation(event);
          case MessageRealtimeEventType.reactionUpdated:
            _mergeReaction(event);
        }
      }
    });
    ref.onDispose(() => _generation++);
    return const PrivateConversationState();
  }

  Future<void> refresh() => _refreshRequest ??= _load(
    false,
  ).whenComplete(() => _refreshRequest = null);

  Future<void> loadOlder() =>
      _moreRequest ??= _load(true).whenComplete(() => _moreRequest = null);

  Future<void> _load(bool more) async {
    if (more && (state.loading || state.nextCursor == null)) return;
    final generation = _generation;
    state = state.copyWith(loading: !more, loadingMore: more, clearError: true);
    try {
      final repository = _repository;
      if (repository == null) throw StateError('No active profile');
      final page = await repository.history(
        publicProfileId,
        cursor: more ? state.nextCursor : null,
      );
      if (!_current(generation)) return;
      final byId = <String, PrivateTextMessage>{
        if (more)
          for (final item in state.items) item.id: item,
        for (final item in page.items) item.id: item,
      };
      state = state.copyWith(
        peer: page.peer,
        items: byId.values.toList(growable: false),
        nextCursor: page.nextCursor,
        clearCursor: page.nextCursor == null,
        loaded: true,
        loading: false,
        loadingMore: false,
        canSend: page.canSend,
        peerReceipt: state.peerReceipt.merge(page.receipt),
      );
      if (!more) {
        PrivateTextMessage? incoming;
        for (final item in page.items) {
          if (!item.isMine) {
            incoming = item;
            break;
          }
        }
        if (incoming != null) unawaited(acknowledgeVisible(incoming));
      }
    } catch (_) {
      if (_current(generation)) {
        state = state.copyWith(
          loading: false,
          loadingMore: false,
          error: 'This conversation could not be loaded. Try again.',
        );
      }
    }
  }

  Future<PrivateTextMessage?> send(String value, {String? replyToMessageId}) {
    final body = value.trim();
    if (body.isEmpty || body.length > 2000) return Future.value(null);
    final key = 'TEXT:$body:${replyToMessageId ?? ''}';
    final active = _textRequests[key];
    if (active != null) return active;
    String? retryId;
    for (final item in state.items) {
      if (item.deliveryState == PrivateMessageDeliveryState.failed &&
          item.body == body &&
          item.replyTo?.id == replyToMessageId) {
        retryId = item.clientOperationId;
        break;
      }
    }
    late final Future<PrivateTextMessage?> operation;
    operation =
        _sendContent(
          key,
          (repository, operationId) => repository.send(
            recipientPublicProfileId: publicProfileId,
            clientOperationId: operationId,
            body: body,
            replyToMessageId: replyToMessageId,
          ),
          optimistic: (operationId) =>
              _optimisticText(operationId, body, replyToMessageId),
          fixedOperationId: retryId ?? _uuidV4(),
        ).whenComplete(() {
          if (identical(_textRequests[key], operation)) {
            _textRequests.remove(key);
          }
        });
    return _textRequests[key] = operation;
  }

  Future<PrivateTextMessage?> sendMedia(
    SocialMediaAsset media, {
    String? replyToMessageId,
  }) {
    final active = _sendRequest;
    if (active != null) return active;
    final key =
        '${media.type.name}:${media.source.name}:${media.mediaId}:${replyToMessageId ?? ''}';
    late final Future<PrivateTextMessage?> operation;
    operation =
        _sendContent(
          key,
          (repository, operationId) => repository.sendMedia(
            recipientPublicProfileId: publicProfileId,
            clientOperationId: operationId,
            media: media,
            replyToMessageId: replyToMessageId,
          ),
        ).whenComplete(() {
          if (identical(_sendRequest, operation)) _sendRequest = null;
        });
    return _sendRequest = operation;
  }

  Future<PrivateTextMessage?> sendImage(
    String imageUploadId, {
    String? replyToMessageId,
  }) {
    final active = _sendRequest;
    if (active != null) return active;
    final key = 'IMAGE:$imageUploadId:${replyToMessageId ?? ''}';
    late final Future<PrivateTextMessage?> operation;
    operation =
        _sendContent(
          key,
          (repository, operationId) => repository.sendImage(
            recipientPublicProfileId: publicProfileId,
            clientOperationId: operationId,
            imageUploadId: imageUploadId,
            replyToMessageId: replyToMessageId,
          ),
        ).whenComplete(() {
          if (identical(_sendRequest, operation)) _sendRequest = null;
        });
    return _sendRequest = operation;
  }

  Future<PrivateTextMessage?> sendImages(
    List<String> imageUploadIds, {
    String? replyToMessageId,
  }) {
    final active = _sendRequest;
    if (active != null) return active;
    if (imageUploadIds.isEmpty || imageUploadIds.length > 10) {
      return Future.value(null);
    }
    final key = 'IMAGES:${imageUploadIds.join(',')}:${replyToMessageId ?? ''}';
    late final Future<PrivateTextMessage?> operation;
    operation =
        _sendContent(
          key,
          (repository, operationId) => repository.sendImages(
            recipientPublicProfileId: publicProfileId,
            clientOperationId: operationId,
            imageUploadIds: imageUploadIds,
            replyToMessageId: replyToMessageId,
          ),
        ).whenComplete(() {
          if (identical(_sendRequest, operation)) _sendRequest = null;
        });
    return _sendRequest = operation;
  }

  Future<PrivateTextMessage?> edit(String messageId, String body) =>
      _messageAction(
        'edit:$messageId',
        () => _repository!.edit(messageId: messageId, body: body.trim()),
      );

  Future<PrivateTextMessage?> react(String messageId, String? reaction) =>
      _messageAction(
        'reaction:$messageId',
        () => _repository!.react(messageId: messageId, reaction: reaction),
      );

  Future<PrivateTextMessage?> setStar(String messageId, bool enabled) =>
      _messageAction(
        'star:$messageId',
        () => _repository!.setPreference(
          messageId: messageId,
          kind: 'STAR',
          enabled: enabled,
        ),
      );

  Future<PrivateTextMessage?> setPin(String messageId, bool enabled) =>
      _messageAction(
        'pin:$messageId',
        () => _repository!.setPreference(
          messageId: messageId,
          kind: 'PIN',
          enabled: enabled,
        ),
      );

  Future<bool> deleteMessage(String messageId, String scope) async {
    final result = await _messageAction(
      'delete:$messageId',
      () => _repository!.deleteMessage(messageId: messageId, scope: scope),
      remove: scope == 'ME',
    );
    return result != null;
  }

  Future<PrivateMessageInfo?> info(String messageId) async {
    try {
      return await _repository?.info(messageId);
    } catch (_) {
      state = state.copyWith(error: 'Message info could not be loaded.');
      return null;
    }
  }

  Future<List<MessagePeer>> forwardTargets() async {
    try {
      return await _repository?.forwardTargets() ?? const [];
    } catch (_) {
      state = state.copyWith(error: 'Forwarding is unavailable right now.');
      return const [];
    }
  }

  Future<bool> forward(
    String messageId,
    String recipientPublicProfileId,
  ) async {
    final key = 'forward:$messageId:$recipientPublicProfileId';
    if (_actionRequests[key] case final Future<Object?> active) {
      return (await active) != null;
    }
    final generation = _generation;
    final operationId = _forwardOperationIds.putIfAbsent(key, _uuidV4);
    final operation = _repository!
        .forward(
          messageId: messageId,
          recipientPublicProfileId: recipientPublicProfileId,
          clientOperationId: operationId,
        )
        .then<Object?>((value) {
          _forwardOperationIds.remove(key);
          return value;
        })
        .catchError((Object _) {
          if (_current(generation)) {
            state = state.copyWith(error: 'Message could not be forwarded.');
          }
          return null;
        });
    _actionRequests[key] = operation;
    try {
      return (await operation) != null;
    } finally {
      _actionRequests.remove(key);
    }
  }

  Future<PrivateTextMessage?> _messageAction(
    String key,
    Future<PrivateTextMessage> Function() request, {
    bool remove = false,
  }) async {
    if (_actionRequests[key] case final Future<Object?> active) {
      return await active as PrivateTextMessage?;
    }
    final generation = _generation;
    final messageId = key.split(':')[1];
    state = state.copyWith(
      actingMessageIds: {...state.actingMessageIds, messageId},
      clearError: true,
    );
    final operation = request()
        .then<Object?>((message) {
          if (_current(generation)) {
            state = state.copyWith(
              items: remove
                  ? state.items.where((item) => item.id != message.id).toList()
                  : [
                      for (final item in state.items)
                        if (item.id == message.id) message else item,
                    ],
            );
          }
          return message;
        })
        .catchError((Object _) {
          if (_current(generation)) {
            state = state.copyWith(error: 'Message action failed. Try again.');
          }
          return null;
        });
    _actionRequests[key] = operation;
    try {
      return await operation as PrivateTextMessage?;
    } finally {
      _actionRequests.remove(key);
      if (_current(generation)) {
        state = state.copyWith(
          actingMessageIds: {...state.actingMessageIds}..remove(messageId),
        );
      }
    }
  }

  Future<PrivateTextMessage?> _sendContent(
    String operationKey,
    Future<PrivateTextMessage> Function(MessageRepository, String) request, {
    PrivateTextMessage Function(String operationId)? optimistic,
    String? fixedOperationId,
  }) async {
    final generation = _generation;
    if (fixedOperationId == null &&
        (_operationKey != operationKey || _operationId == null)) {
      _operationKey = operationKey;
      _operationId = _uuidV4();
    }
    final operationId = fixedOperationId ?? _operationId!;
    _pendingSends++;
    final optimisticMessage = optimistic?.call(operationId);
    state = state.copyWith(
      sending: true,
      clearError: true,
      items: optimisticMessage == null
          ? state.items
          : [
              optimisticMessage,
              for (final item in state.items)
                if (item.clientOperationId != operationId) item,
            ],
    );
    if (optimisticMessage != null) {
      MessageSendTiming.current?.mark('T1 pending state published');
    }
    try {
      final repository = _repository;
      if (repository == null || !state.canSend) {
        throw StateError('Messaging unavailable');
      }
      final confirmed = await request(repository, operationId);
      if (!_current(generation)) return null;
      final replacementIndex = state.items.indexWhere(
        (item) => item.clientOperationId == operationId,
      );
      state = state.copyWith(
        items: [
          if (replacementIndex < 0) confirmed,
          for (var index = 0; index < state.items.length; index++)
            if (index == replacementIndex)
              confirmed
            else if (state.items[index].id != confirmed.id &&
                state.items[index].clientOperationId != operationId)
              state.items[index],
        ],
        sending: _pendingSends > 1,
      );
      if (fixedOperationId == null) {
        _operationKey = null;
        _operationId = null;
      }
      MessageSendTiming.current?.mark('T9 canonical reconciled');
      return confirmed;
    } on AuthApiException catch (error) {
      if (_current(generation)) {
        state = state.copyWith(
          sending: _pendingSends > 1,
          canSend: error.code == 'MESSAGING_UNAVAILABLE'
              ? false
              : state.canSend,
          items: _markOperationFailed(operationId),
          error: error.code == 'MESSAGING_UNAVAILABLE'
              ? 'Messaging is unavailable for this profile.'
              : 'Message not sent. Check your connection and try again.',
        );
      }
      return null;
    } catch (_) {
      if (_current(generation)) {
        state = state.copyWith(
          sending: _pendingSends > 1,
          items: _markOperationFailed(operationId),
          error: 'Message not sent. Check your connection and try again.',
        );
      }
      return null;
    } finally {
      if (_current(generation)) _pendingSends--;
    }
  }

  PrivateTextMessage _optimisticText(
    String operationId,
    String body,
    String? replyToMessageId,
  ) {
    PrivateMessageReplyPreview? reply;
    if (replyToMessageId != null) {
      for (final item in state.items) {
        if (item.id == replyToMessageId) {
          reply = PrivateMessageReplyPreview(
            id: item.id,
            type: item.type,
            body: item.type == PrivateMessageType.text ? item.body : '',
            isMine: item.isMine,
            unavailable: item.deletedForEveryone,
          );
          break;
        }
      }
    }
    return PrivateTextMessage(
      id: 'local-$operationId',
      clientOperationId: operationId,
      body: body,
      replyTo: reply,
      createdAt: DateTime.now().toUtc(),
      isMine: true,
      deliveryState: PrivateMessageDeliveryState.pending,
    );
  }

  List<PrivateTextMessage> _markOperationFailed(String operationId) => [
    for (final item in state.items)
      if (item.clientOperationId == operationId &&
          item.deliveryState == PrivateMessageDeliveryState.pending)
        item.copyWith(deliveryState: PrivateMessageDeliveryState.failed)
      else
        item,
  ];

  void restrict() => state = state.copyWith(
    canSend: false,
    error: 'Messaging is unavailable for this profile.',
  );

  void _mergeRealtime(MessageRealtimeEvent event) {
    final message = event.message;
    if (message == null) return;
    final byId = <String, PrivateTextMessage>{
      for (final item in state.items)
        if (item.clientOperationId == null ||
            item.clientOperationId != message.clientOperationId)
          item.id: item,
      message.id: message,
    };
    final items = byId.values.toList(growable: false)
      ..sort(
        (a, b) => b.createdAt.compareTo(a.createdAt) != 0
            ? b.createdAt.compareTo(a.createdAt)
            : b.id.compareTo(a.id),
      );
    state = state.copyWith(peer: event.peer, items: items, loaded: true);
    unawaited(acknowledgeVisible(message));
  }

  void _mergeReceipt(ConversationReceiptState receipt) {
    state = state.copyWith(peerReceipt: state.peerReceipt.merge(receipt));
  }

  void _mergeMutation(MessageRealtimeEvent event) {
    final message = event.message;
    if (message == null) return;
    state = state.copyWith(
      items: [
        for (final item in state.items)
          if (item.id == message.id)
            message.copyWith(
              starred: item.starred,
              pinned: item.pinned,
              myReaction: item.myReaction,
            )
          else
            item,
      ],
    );
  }

  void _mergeReaction(MessageRealtimeEvent event) {
    if (event.messageId == null) return;
    state = state.copyWith(
      items: [
        for (final item in state.items)
          if (item.id == event.messageId)
            item.copyWith(reactions: event.reactions)
          else
            item,
      ],
    );
  }

  Future<void> acknowledgeVisible(PrivateTextMessage message) {
    final queued = _queuedReadMessage;
    if (queued == null || _isAfter(message, queued)) {
      _queuedReadMessage = message;
    }
    return _readRequest ??= _drainReadQueue().whenComplete(
      () => _readRequest = null,
    );
  }

  Future<void> _drainReadQueue() async {
    while (_queuedReadMessage != null) {
      final message = _queuedReadMessage!;
      _queuedReadMessage = null;
      await _acknowledge(message.id);
    }
  }

  Future<void> _acknowledge(String throughMessageId) async {
    final generation = _generation;
    try {
      final repository = _repository;
      if (repository == null) return;
      final read = await repository.markRead(
        publicProfileId: publicProfileId,
        throughMessageId: throughMessageId,
      );
      if (!_current(generation)) return;
      ref.read(messageRealtimeProvider.notifier).reconcileRead(read);
      ref
          .read(messagesProvider.notifier)
          .reconcileRead(read.conversationId, read.unreadCount);
    } catch (_) {
      // A later open/reconnect reconciliation retries this acknowledgement.
    }
  }

  bool _current(int generation) => ref.mounted && generation == _generation;

  bool _isAfter(PrivateTextMessage candidate, PrivateTextMessage current) =>
      candidate.createdAt.isAfter(current.createdAt) ||
      (candidate.createdAt == current.createdAt &&
          candidate.id.compareTo(current.id) > 0);
}

String _uuidV4() {
  final random = Random.secure();
  final bytes = List<int>.generate(16, (_) => random.nextInt(256));
  bytes[6] = (bytes[6] & 0x0f) | 0x40;
  bytes[8] = (bytes[8] & 0x3f) | 0x80;
  final value = bytes
      .map((byte) => byte.toRadixString(16).padLeft(2, '0'))
      .join();
  return '${value.substring(0, 8)}-${value.substring(8, 12)}-'
      '${value.substring(12, 16)}-${value.substring(16, 20)}-'
      '${value.substring(20)}';
}
