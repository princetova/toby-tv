import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/application/auth_controller.dart';
import '../data/social_media_repository.dart';
import '../domain/social_media_asset.dart';

final socialMediaRepositoryProvider = Provider<SocialMediaRepository>(
  (ref) => HttpSocialMediaRepository(
    ref.watch(authApiClientProvider),
    ref.watch(firebaseAuthGatewayProvider),
  ),
);

enum SocialMediaPickerTab { gifs, stickers }

class StickerPageState {
  const StickerPageState({
    this.items = const [],
    this.nextCursor,
    this.loading = false,
    this.loadingMore = false,
    this.error,
  });

  final List<SocialMediaAsset> items;
  final String? nextCursor;
  final bool loading;
  final bool loadingMore;
  final String? error;

  StickerPageState copyWith({
    List<SocialMediaAsset>? items,
    String? nextCursor,
    bool clearCursor = false,
    bool? loading,
    bool? loadingMore,
    String? error,
    bool clearError = false,
  }) => StickerPageState(
    items: items ?? this.items,
    nextCursor: clearCursor ? null : nextCursor ?? this.nextCursor,
    loading: loading ?? this.loading,
    loadingMore: loadingMore ?? this.loadingMore,
    error: clearError ? null : error ?? this.error,
  );
}

class SocialMediaPickerState {
  const SocialMediaPickerState({
    this.tab = SocialMediaPickerTab.gifs,
    this.gifQuery = '',
    this.gifs = const [],
    this.gifNextCursor,
    this.gifLoading = false,
    this.gifRefreshing = false,
    this.gifLoadingMore = false,
    this.gifError,
    this.packs = const [],
    this.packsLoading = false,
    this.packError,
    this.selectedPackId,
    this.stickerPages = const {},
  });

  final SocialMediaPickerTab tab;
  final String gifQuery;
  final List<SocialMediaAsset> gifs;
  final String? gifNextCursor;
  final bool gifLoading;
  final bool gifRefreshing;
  final bool gifLoadingMore;
  final String? gifError;
  final List<StickerPack> packs;
  final bool packsLoading;
  final String? packError;
  final String? selectedPackId;
  final Map<String, StickerPageState> stickerPages;

  SocialMediaPickerState copyWith({
    SocialMediaPickerTab? tab,
    String? gifQuery,
    List<SocialMediaAsset>? gifs,
    String? gifNextCursor,
    bool clearGifCursor = false,
    bool? gifLoading,
    bool? gifRefreshing,
    bool? gifLoadingMore,
    String? gifError,
    bool clearGifError = false,
    List<StickerPack>? packs,
    bool? packsLoading,
    String? packError,
    bool clearPackError = false,
    String? selectedPackId,
    Map<String, StickerPageState>? stickerPages,
  }) => SocialMediaPickerState(
    tab: tab ?? this.tab,
    gifQuery: gifQuery ?? this.gifQuery,
    gifs: gifs ?? this.gifs,
    gifNextCursor: clearGifCursor ? null : gifNextCursor ?? this.gifNextCursor,
    gifLoading: gifLoading ?? this.gifLoading,
    gifRefreshing: gifRefreshing ?? this.gifRefreshing,
    gifLoadingMore: gifLoadingMore ?? this.gifLoadingMore,
    gifError: clearGifError ? null : gifError ?? this.gifError,
    packs: packs ?? this.packs,
    packsLoading: packsLoading ?? this.packsLoading,
    packError: clearPackError ? null : packError ?? this.packError,
    selectedPackId: selectedPackId ?? this.selectedPackId,
    stickerPages: stickerPages ?? this.stickerPages,
  );
}

final socialMediaPickerProvider =
    NotifierProvider.autoDispose<
      SocialMediaPickerController,
      SocialMediaPickerState
    >(SocialMediaPickerController.new);

class SocialMediaPickerController extends Notifier<SocialMediaPickerState> {
  late SocialMediaRepository _repository;
  final _gifRequests = <String, Future<SocialMediaPage<SocialMediaAsset>>>{};
  final _stickerRequests =
      <String, Future<SocialMediaPage<SocialMediaAsset>>>{};
  Future<SocialMediaPage<StickerPack>>? _packRequest;
  Timer? _debounce;
  var _gifGeneration = 0;
  var _packGeneration = 0;

  @override
  SocialMediaPickerState build() {
    _repository = ref.read(socialMediaRepositoryProvider);
    ref.onDispose(() {
      _debounce?.cancel();
      _gifGeneration++;
      _packGeneration++;
    });
    return const SocialMediaPickerState();
  }

  Future<void> selectTab(SocialMediaPickerTab tab) async {
    state = state.copyWith(tab: tab);
    if (tab == SocialMediaPickerTab.gifs && state.gifs.isEmpty) {
      await loadTrending();
    } else if (tab == SocialMediaPickerTab.stickers && state.packs.isEmpty) {
      await loadPacks();
    }
  }

  void updateGifQuery(String value) {
    final query = _normalize(value);
    state = state.copyWith(gifQuery: query, clearGifError: true);
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () {
      unawaited(searchNow(query));
    });
  }

  Future<void> retryGifs() => searchNow(state.gifQuery);

  Future<void> loadTrending() => searchNow('');

  Future<void> searchNow(String value) async {
    final query = _normalize(value);
    final generation = ++_gifGeneration;
    final hasItems = state.gifs.isNotEmpty;
    state = state.copyWith(
      gifQuery: query,
      gifLoading: !hasItems,
      gifRefreshing: hasItems,
      gifLoadingMore: false,
      clearGifError: true,
    );
    try {
      final page = await _gifPage(query);
      if (!ref.mounted || generation != _gifGeneration) return;
      state = state.copyWith(
        gifs: page.items,
        gifNextCursor: page.nextCursor,
        clearGifCursor: page.nextCursor == null,
        gifLoading: false,
        gifRefreshing: false,
        gifLoadingMore: false,
        clearGifError: true,
      );
    } catch (_) {
      if (!ref.mounted || generation != _gifGeneration) return;
      state = state.copyWith(
        gifLoading: false,
        gifRefreshing: false,
        gifError: 'GIFs could not be loaded. Try again.',
      );
    }
  }

  Future<void> loadMoreGifs() async {
    final cursor = state.gifNextCursor;
    if (cursor == null || state.gifLoadingMore) return;
    final query = state.gifQuery;
    final generation = _gifGeneration;
    state = state.copyWith(gifLoadingMore: true, clearGifError: true);
    try {
      final page = await _gifPage(query, cursor: cursor);
      if (!ref.mounted || generation != _gifGeneration) return;
      state = state.copyWith(
        gifs: _merge(state.gifs, page.items),
        gifNextCursor: page.nextCursor,
        clearGifCursor: page.nextCursor == null,
        gifLoadingMore: false,
      );
    } catch (_) {
      if (!ref.mounted || generation != _gifGeneration) return;
      state = state.copyWith(
        gifLoadingMore: false,
        gifError: 'More GIFs could not be loaded.',
      );
    }
  }

  Future<void> loadPacks() async {
    if (state.packsLoading) return;
    final generation = ++_packGeneration;
    state = state.copyWith(packsLoading: true, clearPackError: true);
    try {
      final page = await (_packRequest ??= _repository
          .stickerPacks()
          .whenComplete(() => _packRequest = null));
      if (!ref.mounted || generation != _packGeneration) return;
      final selected = state.selectedPackId ?? page.items.firstOrNull?.id;
      state = state.copyWith(
        packs: page.items,
        packsLoading: false,
        selectedPackId: selected,
        clearPackError: true,
      );
      if (selected != null) await selectPack(selected);
    } catch (_) {
      if (!ref.mounted || generation != _packGeneration) return;
      state = state.copyWith(
        packsLoading: false,
        packError: 'Sticker packs could not be loaded. Try again.',
      );
    }
  }

  Future<void> selectPack(String packId) async {
    state = state.copyWith(selectedPackId: packId);
    final existing = state.stickerPages[packId];
    if (existing != null &&
        existing.items.isNotEmpty &&
        !existing.error.isPresent) {
      return;
    }
    await _loadStickerPage(packId);
  }

  Future<void> retryStickers() async {
    final packId = state.selectedPackId;
    if (packId != null) await _loadStickerPage(packId, force: true);
  }

  Future<void> loadMoreStickers() async {
    final packId = state.selectedPackId;
    if (packId == null) return;
    final current = state.stickerPages[packId];
    if (current?.nextCursor == null || current!.loadingMore) return;
    await _loadStickerPage(packId, cursor: current.nextCursor);
  }

  Future<void> _loadStickerPage(
    String packId, {
    String? cursor,
    bool force = false,
  }) async {
    final current = state.stickerPages[packId] ?? const StickerPageState();
    if (!force && cursor == null && current.loading) return;
    _setSticker(
      packId,
      current.copyWith(
        loading: cursor == null && current.items.isEmpty,
        loadingMore: cursor != null,
        clearError: true,
      ),
    );
    try {
      final page = await _stickerPage(packId, cursor: cursor);
      if (!ref.mounted) return;
      final latest = state.stickerPages[packId] ?? current;
      _setSticker(
        packId,
        latest.copyWith(
          items: cursor == null ? page.items : _merge(latest.items, page.items),
          nextCursor: page.nextCursor,
          clearCursor: page.nextCursor == null,
          loading: false,
          loadingMore: false,
          clearError: true,
        ),
      );
    } catch (_) {
      if (!ref.mounted) return;
      final latest = state.stickerPages[packId] ?? current;
      _setSticker(
        packId,
        latest.copyWith(
          loading: false,
          loadingMore: false,
          error: 'Stickers could not be loaded. Try again.',
        ),
      );
    }
  }

  Future<SocialMediaPage<SocialMediaAsset>> _gifPage(
    String query, {
    String? cursor,
  }) {
    final key = '$query|${cursor ?? 'first'}';
    final active = _gifRequests[key];
    if (active != null) return active;
    late final Future<SocialMediaPage<SocialMediaAsset>> request;
    request =
        (query.isEmpty
                ? _repository.trendingGifs(cursor: cursor)
                : _repository.searchGifs(query, cursor: cursor))
            .whenComplete(() {
              if (identical(_gifRequests[key], request)) {
                _gifRequests.remove(key);
              }
            });
    _gifRequests[key] = request;
    return request;
  }

  Future<SocialMediaPage<SocialMediaAsset>> _stickerPage(
    String packId, {
    String? cursor,
  }) {
    final key = '$packId|${cursor ?? 'first'}';
    final active = _stickerRequests[key];
    if (active != null) return active;
    late final Future<SocialMediaPage<SocialMediaAsset>> request;
    request = _repository.stickers(packId, cursor: cursor).whenComplete(() {
      if (identical(_stickerRequests[key], request)) {
        _stickerRequests.remove(key);
      }
    });
    _stickerRequests[key] = request;
    return request;
  }

  void _setSticker(String packId, StickerPageState page) {
    state = state.copyWith(stickerPages: {...state.stickerPages, packId: page});
  }
}

String _normalize(String value) =>
    value.trim().replaceAll(RegExp(r'\s+'), ' ').toLowerCase();

List<SocialMediaAsset> _merge(
  Iterable<SocialMediaAsset> current,
  Iterable<SocialMediaAsset> incoming,
) {
  final byId = <String, SocialMediaAsset>{};
  for (final item in [...current, ...incoming]) {
    byId[item.mediaId] = item;
  }
  return List.unmodifiable(byId.values);
}

extension on String? {
  bool get isPresent => this != null && this!.isNotEmpty;
}
