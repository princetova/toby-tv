import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../auth/application/auth_controller.dart';
import '../../auth/domain/auth_models.dart';
import '../../profile/application/viewing_profile_controller.dart';
import '../data/chat_request_repository.dart';
import '../domain/chat_request_models.dart';

final chatRequestsOwnerProvider = Provider<String?>((ref) {
  final account = ref.watch(
    authControllerProvider.select(
      (s) => s.value?.isAuthenticated == true ? s.value?.user?.id : null,
    ),
  );
  final profile = ref.watch(
    viewingProfileControllerProvider.select((s) => s.value?.id),
  );
  return account == null || profile == null ? null : '$account:$profile';
});
final chatRequestRepositoryProvider = Provider<ChatRequestRepository>(
  (ref) => HttpChatRequestRepository(
    ref.watch(authApiClientProvider),
    ref.watch(firebaseAuthGatewayProvider),
  ),
);
final chatRequestsProvider =
    NotifierProvider.autoDispose<ChatRequestsController, ChatRequestsState>(
      ChatRequestsController.new,
    );

class RelationshipView {
  const RelationshipView({
    this.value,
    this.loading = false,
    this.pending = false,
    this.error,
  });
  final ChatRelationship? value;
  final bool loading;
  final bool pending;
  final String? error;
}

class ChatRequestsState {
  const ChatRequestsState({
    this.relationships = const {},
    this.incoming,
    this.loading = false,
    this.loadingMore = false,
    this.error,
  });
  final Map<String, RelationshipView> relationships;
  final IncomingChatPage? incoming;
  final bool loading;
  final bool loadingMore;
  final String? error;
  ChatRequestsState copyWith({
    Map<String, RelationshipView>? relationships,
    IncomingChatPage? incoming,
    bool? loading,
    bool? loadingMore,
    String? error,
  }) => ChatRequestsState(
    relationships: relationships ?? this.relationships,
    incoming: incoming ?? this.incoming,
    loading: loading ?? this.loading,
    loadingMore: loadingMore ?? this.loadingMore,
    error: error,
  );
}

class ChatRequestsController extends Notifier<ChatRequestsState> {
  ChatRequestRepository? _repository;
  var _generation = 0;
  var _listVersion = 0;
  var _listRequestSerial = 0;
  final _versions = <String, int>{};
  final _loads = <String, Future<void>>{};
  final _mutations = <String, Future<void>>{};
  Future<void>? _listLoad;
  Future<void>? _moreLoad;
  @override
  ChatRequestsState build() {
    final owner = ref.watch(chatRequestsOwnerProvider);
    _generation++;
    _listVersion++;
    _loads.clear();
    _mutations.clear();
    _versions.clear();
    _listLoad = null;
    _moreLoad = null;
    _repository = owner == null
        ? null
        : ref.read(chatRequestRepositoryProvider);
    ref.onDispose(() => _generation++);
    return const ChatRequestsState();
  }

  bool _current(int generation) => ref.mounted && generation == _generation;
  void _put(String id, RelationshipView value) {
    state = state.copyWith(
      relationships: {...state.relationships, id: value},
      error: state.error,
    );
  }

  void applyServerRelationship(ChatRelationship relationship) {
    final id = relationship.publicProfileId;
    _versions[id] = (_versions[id] ?? 0) + 1;
    _listVersion++;
    _put(id, RelationshipView(value: relationship));
    if (relationship.kind != RelationshipKind.incomingPending) {
      final page = state.incoming;
      if (page != null) {
        state = state.copyWith(
          incoming: IncomingChatPage(
            items: page.items
                .where((item) => item.publicProfileId != id)
                .toList(growable: false),
            nextCursor: page.nextCursor,
          ),
        );
      }
    }
  }

  String _message(Object error) =>
      error is AuthApiException && error.code == 'CHAT_REQUEST_COOLDOWN'
      ? 'Please wait before sending another request.'
      : error is AuthApiException && error.statusCode == 429
      ? 'Please wait before trying again.'
      : error is AuthApiException && error.statusCode == 409
      ? 'This request has changed. Refresh and try again.'
      : 'Unable to update chat requests. Check your connection and try again.';

  Future<void> loadRelationship(String id) {
    final active = _loads[id];
    if (active != null) return active;
    late final Future<void> operation;
    operation = _loadRelationship(id).whenComplete(() {
      if (identical(_loads[id], operation)) _loads.remove(id);
    });
    return _loads[id] = operation;
  }

  Future<void> _loadRelationship(String id) async {
    final generation = _generation;
    if (_mutations[id] case final pending?) await pending;
    if (!_current(generation)) return;
    final version = _versions[id] ?? 0;
    final before = state.relationships[id]?.value;
    _put(id, RelationshipView(value: before, loading: true));
    try {
      final repository = _repository;
      if (repository == null) throw StateError('No active profile');
      final value = await repository.relationship(id);
      if (!_current(generation) || version != (_versions[id] ?? 0)) return;
      _put(id, RelationshipView(value: value));
    } catch (error) {
      if (_current(generation) && version == (_versions[id] ?? 0)) {
        _put(id, RelationshipView(value: before, error: _message(error)));
      }
    }
  }

  Future<void> mutate(
    String id,
    ChatRequestAction action, {
    String? requestId,
  }) {
    final active = _mutations[id];
    if (active != null) return active;
    late final Future<void> operation;
    operation = _mutate(id, action, requestId).whenComplete(() {
      if (identical(_mutations[id], operation)) _mutations.remove(id);
    });
    return _mutations[id] = operation;
  }

  Future<void> _mutate(
    String id,
    ChatRequestAction action,
    String? requestId,
  ) async {
    final generation = _generation;
    final before = state.relationships[id]?.value;
    _versions[id] = (_versions[id] ?? 0) + 1;
    _listVersion++;
    _put(id, RelationshipView(value: before, pending: true));
    try {
      final repository = _repository;
      if (repository == null) throw StateError('No active profile');
      final confirmed = await repository.mutate(
        id,
        action,
        requestId: requestId ?? before?.requestId,
      );
      if (!_current(generation)) return;
      applyServerRelationship(confirmed);
    } catch (error) {
      if (_current(generation)) {
        _put(id, RelationshipView(value: before, error: _message(error)));
      }
    }
  }

  Future<void> refreshIncoming() {
    if (_listLoad != null) return _listLoad!;
    late final Future<void> operation;
    operation = _loadIncoming(false).whenComplete(() {
      if (identical(_listLoad, operation)) _listLoad = null;
    });
    return _listLoad = operation;
  }

  Future<void> loadMore() {
    if (_moreLoad != null) return _moreLoad!;
    late final Future<void> operation;
    operation = _loadIncoming(true).whenComplete(() {
      if (identical(_moreLoad, operation)) _moreLoad = null;
    });
    return _moreLoad = operation;
  }

  Future<void> _loadIncoming(bool more) async {
    final generation = _generation;
    await Future.wait(_mutations.values.toList());
    if (!_current(generation)) return;
    if (more && (state.loading || state.incoming?.nextCursor == null)) return;
    final version = more ? _listVersion : ++_listVersion;
    final serial = ++_listRequestSerial;
    final cursor = more ? state.incoming?.nextCursor : null;
    state = state.copyWith(loading: !more, loadingMore: more);
    try {
      final repository = _repository;
      if (repository == null) throw StateError('No active profile');
      final page = await repository.incoming(cursor: cursor);
      if (!_current(generation) || version != _listVersion) return;
      final items = <String, IncomingChatRequest>{
        if (more)
          for (final item in state.incoming!.items) item.requestId: item,
        for (final item in page.items) item.requestId: item,
      };
      state = state.copyWith(
        incoming: IncomingChatPage(
          items: items.values.toList(),
          nextCursor: page.nextCursor,
        ),
        loading: false,
        loadingMore: false,
      );
    } catch (error) {
      if (_current(generation) && version == _listVersion) {
        state = state.copyWith(
          loading: false,
          loadingMore: false,
          error: _message(error),
        );
      }
    } finally {
      if (_current(generation) &&
          version != _listVersion &&
          serial == _listRequestSerial) {
        state = state.copyWith(
          loading: false,
          loadingMore: false,
          error:
              state.error ??
              'Requests changed. Refresh to see the latest list.',
        );
      }
    }
  }
}
