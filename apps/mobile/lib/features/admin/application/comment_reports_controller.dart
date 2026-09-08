import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../auth/application/auth_controller.dart';
import '../../auth/domain/auth_models.dart';
import '../data/comment_reports_repository.dart';
import '../domain/comment_report_models.dart';
import 'admin_controller.dart';

final commentReportsRepositoryProvider = Provider<CommentReportsRepository>(
  (ref) => HttpCommentReportsRepository(
    ref.watch(authApiClientProvider),
    ref.watch(firebaseAuthGatewayProvider),
  ),
);
final commentReportsProvider =
    NotifierProvider.autoDispose<CommentReportsController, CommentReportsState>(
      CommentReportsController.new,
    );

class CommentReportsState {
  const CommentReportsState({
    this.filter = ReportFilter.pending,
    this.items = const [],
    this.loaded = false,
    this.refreshing = false,
    this.loadingMore = false,
    this.nextCursor,
    this.pendingCount,
    this.pendingCountCapped = false,
    this.error,
    this.forbidden = false,
    this.busy = const {},
  });
  final ReportFilter filter;
  final List<AdminCommentReport> items;
  final bool loaded, refreshing, loadingMore, pendingCountCapped, forbidden;
  final String? nextCursor, error;
  final int? pendingCount;
  final Set<String> busy;
  CommentReportsState copyWith({
    ReportFilter? filter,
    List<AdminCommentReport>? items,
    bool? loaded,
    bool? refreshing,
    bool? loadingMore,
    String? nextCursor,
    bool clearCursor = false,
    int? pendingCount,
    bool? pendingCountCapped,
    String? error,
    bool clearError = false,
    Set<String>? busy,
  }) => CommentReportsState(
    filter: filter ?? this.filter,
    items: items ?? this.items,
    loaded: loaded ?? this.loaded,
    refreshing: refreshing ?? this.refreshing,
    loadingMore: loadingMore ?? this.loadingMore,
    nextCursor: clearCursor ? null : nextCursor ?? this.nextCursor,
    pendingCount: pendingCount ?? this.pendingCount,
    pendingCountCapped: pendingCountCapped ?? this.pendingCountCapped,
    error: clearError ? null : error ?? this.error,
    busy: busy ?? this.busy,
    forbidden: forbidden,
  );
}

class CommentReportsController extends Notifier<CommentReportsState> {
  int _generation = 0;
  int _ownerEpoch = 0;
  Future<void>? _refresh, _more;
  ReportFilter? _refreshFilter;
  final Map<String, Future<void>> _mutations = {};
  @override
  CommentReportsState build() {
    final session = ref.watch(adminAccessSessionProvider);
    _ownerEpoch++;
    final generation = ++_generation;
    _refresh = null;
    _more = null;
    _mutations.clear();
    ref.onDispose(() => _generation++);
    if (session == null) return const CommentReportsState(forbidden: true);
    scheduleMicrotask(() {
      if (ref.mounted && generation == _generation) unawaited(refresh());
    });
    return const CommentReportsState();
  }

  bool _current(int generation) => ref.mounted && _generation == generation;
  Future<void> refresh([ReportFilter? filter]) {
    if (_mutations.isNotEmpty) return Future.value();
    final selected = filter ?? state.filter;
    if (_refresh != null && _refreshFilter == selected) return _refresh!;
    final generation = ++_generation;
    _more = null;
    _refreshFilter = selected;
    state = selected == state.filter
        ? state.copyWith(refreshing: true, loadingMore: false, clearError: true)
        : CommentReportsState(
            filter: selected,
            refreshing: true,
            pendingCount: state.pendingCount,
            pendingCountCapped: state.pendingCountCapped,
          );
    late final Future<void> operation;
    operation = _load(generation, selected).whenComplete(() {
      if (identical(_refresh, operation)) _refresh = null;
    });
    return _refresh = operation;
  }

  Future<void> _load(int generation, ReportFilter filter) async {
    try {
      final page = await ref
          .read(commentReportsRepositoryProvider)
          .list(filter);
      if (!_current(generation)) return;
      state = CommentReportsState(
        filter: filter,
        loaded: true,
        items: _dedup(page.items),
        nextCursor: page.nextCursor,
        pendingCount: page.pendingCount,
        pendingCountCapped: page.pendingCountCapped,
        busy: state.busy,
      );
    } catch (error) {
      if (_current(generation)) _error(error);
    }
  }

  Future<void> loadMore() {
    if (_more != null) return _more!;
    if (state.nextCursor == null || state.refreshing || _mutations.isNotEmpty) {
      return Future.value();
    }
    final generation = _generation;
    final filter = state.filter, cursor = state.nextCursor;
    state = state.copyWith(loadingMore: true, clearError: true);
    late final Future<void> operation;
    operation =
        (() async {
          try {
            final page = await ref
                .read(commentReportsRepositoryProvider)
                .list(filter, cursor: cursor);
            if (!_current(generation)) return;
            state = state.copyWith(
              items: _dedup([...state.items, ...page.items]),
              loadingMore: false,
              nextCursor: page.nextCursor,
              clearCursor: page.nextCursor == null,
              pendingCount: page.pendingCount,
              pendingCountCapped: page.pendingCountCapped,
            );
          } catch (error) {
            if (_current(generation)) _error(error);
          }
        })().whenComplete(() {
          if (identical(_more, operation)) _more = null;
        });
    return _more = operation;
  }

  Future<void> act(String commentId, ReportAction action) {
    if (_mutations[commentId] case final pending?) return pending;
    if (_mutations.isNotEmpty) return Future.value();
    if (state.forbidden ||
        !state.items.any((item) => item.commentId == commentId)) {
      return Future.value();
    }
    final owner = ref.read(adminAccessSessionProvider);
    final ownerEpoch = _ownerEpoch;
    bool currentOwner() =>
        ref.mounted &&
        ownerEpoch == _ownerEpoch &&
        ref.read(adminAccessSessionProvider) == owner;
    state = state.copyWith(busy: {...state.busy, commentId}, clearError: true);
    late final Future<void> operation;
    operation =
        (() async {
          try {
            final result = await ref
                .read(commentReportsRepositoryProvider)
                .act(commentId, action);
            if (!currentOwner()) return;
            _generation++;
            _refresh = null;
            _more = null;
            state = state.copyWith(
              items: [
                for (final item in state.items)
                  if (item.commentId != commentId)
                    item
                  else if (state.filter != ReportFilter.pending ||
                      action == ReportAction.restore)
                    item.withModeration(result.moderationState),
              ],
              refreshing: false,
              loadingMore: false,
              pendingCount: result.pendingCount,
              pendingCountCapped: result.pendingCountCapped,
            );
          } catch (error) {
            if (currentOwner()) _error(error);
          } finally {
            if (currentOwner()) {
              state = state.copyWith(busy: {...state.busy}..remove(commentId));
            }
          }
        })().whenComplete(() {
          if (identical(_mutations[commentId], operation)) {
            _mutations.remove(commentId);
          }
        });
    return _mutations[commentId] = operation;
  }

  void _error(Object error) {
    if (error is AuthApiException &&
        const [401, 403].contains(error.statusCode)) {
      _generation++;
      _ownerEpoch++;
      state = const CommentReportsState(forbidden: true);
    } else {
      state = state.copyWith(
        refreshing: false,
        loadingMore: false,
        error:
            error is AuthApiException &&
                const [404, 409].contains(error.statusCode)
            ? 'This comment has changed or is unavailable. Refresh reports and try again.'
            : 'Reports could not be updated. Try again.',
      );
    }
  }

  List<AdminCommentReport> _dedup(List<AdminCommentReport> items) =>
      {for (final item in items) item.commentId: item}.values.toList();
}
