import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toby_tv/features/social_media/application/social_media_picker_controller.dart';
import 'package:toby_tv/features/social_media/data/social_media_repository.dart';
import 'package:toby_tv/features/social_media/domain/social_media_asset.dart';
import 'package:toby_tv/features/social_media/presentation/social_media_picker.dart';

void main() {
  test(
    'trending request is bounded and identical requests deduplicate',
    () async {
      final gate = Completer<SocialMediaPage<SocialMediaAsset>>();
      final repository = FakeSocialMediaRepository()..trendingGate = gate;
      final container = configuredContainer(repository);
      addTearDown(container.dispose);
      final controller = container.read(socialMediaPickerProvider.notifier);
      final first = controller.loadTrending();
      final second = controller.loadTrending();
      expect(repository.trendingCalls, 1);
      gate.complete(SocialMediaPage(items: [gif('trend')]));
      await Future.wait([first, second]);
      expect(
        container.read(socialMediaPickerProvider).gifs.single.mediaId,
        'trend',
      );
    },
  );

  test('search refinement preserves results while refreshing', () async {
    final repository = FakeSocialMediaRepository()
      ..trending = SocialMediaPage(items: [gif('old')]);
    final container = configuredContainer(repository);
    addTearDown(container.dispose);
    final controller = container.read(socialMediaPickerProvider.notifier);
    await controller.loadTrending();
    final gate = Completer<SocialMediaPage<SocialMediaAsset>>();
    repository.searchGates['funny'] = gate;
    final request = controller.searchNow('  Funny  ');
    final refreshing = container.read(socialMediaPickerProvider);
    expect(refreshing.gifs.single.mediaId, 'old');
    expect(refreshing.gifRefreshing, true);
    gate.complete(SocialMediaPage(items: [gif('new')]));
    await request;
    expect(
      container.read(socialMediaPickerProvider).gifs.single.mediaId,
      'new',
    );
  });

  test('latest GIF query wins when responses complete out of order', () async {
    final repository = FakeSocialMediaRepository();
    final first = Completer<SocialMediaPage<SocialMediaAsset>>();
    final second = Completer<SocialMediaPage<SocialMediaAsset>>();
    repository.searchGates.addAll({'first': first, 'second': second});
    final container = configuredContainer(repository);
    addTearDown(container.dispose);
    final controller = container.read(socialMediaPickerProvider.notifier);
    final old = controller.searchNow('first');
    final current = controller.searchNow('second');
    second.complete(SocialMediaPage(items: [gif('second')]));
    await current;
    first.complete(SocialMediaPage(items: [gif('first')]));
    await old;
    expect(
      container.read(socialMediaPickerProvider).gifs.single.mediaId,
      'second',
    );
  });

  test('failed refinement retains usable GIFs and Retry recovers', () async {
    final repository = FakeSocialMediaRepository()
      ..trending = SocialMediaPage(items: [gif('old')]);
    final container = configuredContainer(repository);
    addTearDown(container.dispose);
    final controller = container.read(socialMediaPickerProvider.notifier);
    await controller.loadTrending();
    repository.failSearch = true;
    await controller.searchNow('retry');
    var state = container.read(socialMediaPickerProvider);
    expect(state.gifs.single.mediaId, 'old');
    expect(state.gifError, isNotNull);
    repository.failSearch = false;
    repository.searchResults['retry'] = SocialMediaPage(items: [gif('fixed')]);
    await controller.retryGifs();
    state = container.read(socialMediaPickerProvider);
    expect(state.gifs.single.mediaId, 'fixed');
    expect(state.gifError, isNull);
  });

  test('GIF pagination preserves items and deduplicates overlap', () async {
    final repository = FakeSocialMediaRepository()
      ..trending = SocialMediaPage(items: [gif('one')], nextCursor: 'next')
      ..trendingPages['next'] = SocialMediaPage(
        items: [gif('one'), gif('two')],
      );
    final container = configuredContainer(repository);
    addTearDown(container.dispose);
    final controller = container.read(socialMediaPickerProvider.notifier);
    await controller.loadTrending();
    await controller.loadMoreGifs();
    expect(
      container
          .read(socialMediaPickerProvider)
          .gifs
          .map((item) => item.mediaId),
      ['one', 'two'],
    );
  });

  testWidgets('picker opens, loads trending and returns a normalized GIF', (
    tester,
  ) async {
    final repository = FakeSocialMediaRepository()
      ..trending = SocialMediaPage(items: [gif('picked')]);
    SocialMediaAsset? selected;
    await tester.pumpWidget(
      app(
        repository,
        Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              selected = await showSocialMediaPicker(context);
            },
            child: const Text('Open picker'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open picker'));
    await tester.pumpAndSettle();
    expect(find.text('Choose media'), findsOneWidget);
    expect(find.byKey(const ValueKey('gif-search-field')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('social-media-picked')));
    await tester.pumpAndSettle();
    expect(selected?.mediaId, 'picked');
    expect(selected?.source, SocialMediaSource.tenor);
  });

  testWidgets('GIF search is debounced and Cancel returns no selection', (
    tester,
  ) async {
    final repository = FakeSocialMediaRepository();
    SocialMediaAsset? selected = gif('unchanged');
    await tester.pumpWidget(
      app(
        repository,
        Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              selected = await showSocialMediaPicker(context);
            },
            child: const Text('Open picker'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open picker'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('gif-search-field')),
      'fun',
    );
    await tester.pump(const Duration(milliseconds: 200));
    expect(repository.searchCalls, 0);
    await tester.pump(const Duration(milliseconds: 200));
    expect(repository.searchCalls, 1);
    await tester.tap(find.byKey(const ValueKey('social-media-cancel')));
    await tester.pumpAndSettle();
    expect(selected, isNull);
  });

  testWidgets('Stickers tab loads packs lazily and returns a sticker', (
    tester,
  ) async {
    final repository = FakeSocialMediaRepository()
      ..packs = SocialMediaPage(items: [pack('movie-night')])
      ..stickerResults['movie-night'] = SocialMediaPage(
        items: [sticker('peak')],
      );
    SocialMediaAsset? selected;
    await tester.pumpWidget(
      app(
        repository,
        Builder(
          builder: (context) => TextButton(
            onPressed: () async =>
                selected = await showSocialMediaPicker(context),
            child: const Text('Open picker'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open picker'));
    await tester.pumpAndSettle();
    expect(repository.packCalls, 0);
    await tester.tap(find.text('Stickers'));
    await tester.pumpAndSettle();
    expect(repository.packCalls, 1);
    expect(repository.stickerCalls, 1);
    expect(find.text('Movie Night'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('social-media-peak')));
    await tester.pumpAndSettle();
    expect(selected?.mediaId, 'peak');
    expect(selected?.source, SocialMediaSource.tobyTv);
  });

  testWidgets('GIF errors expose Retry and recover without closing picker', (
    tester,
  ) async {
    final repository = FakeSocialMediaRepository()..failTrending = true;
    await tester.pumpWidget(app(repository, const SocialMediaPicker()));
    await tester.pumpAndSettle();
    expect(find.text('Retry'), findsOneWidget);
    repository.failTrending = false;
    repository.trending = SocialMediaPage(items: [gif('recovered')]);
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('social-media-recovered')),
      findsOneWidget,
    );
  });

  testWidgets('failed media rendering uses a bounded fallback', (tester) async {
    await tester.pumpWidget(
      MaterialApp(home: SocialMediaPreview(asset: gif('broken'))),
    );
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('social-media-image-fallback')),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });
}

ProviderContainer configuredContainer(FakeSocialMediaRepository repository) =>
    ProviderContainer(
      overrides: [socialMediaRepositoryProvider.overrideWithValue(repository)],
    )..listen(socialMediaPickerProvider, (_, _) {});

Widget app(FakeSocialMediaRepository repository, Widget child) => ProviderScope(
  overrides: [socialMediaRepositoryProvider.overrideWithValue(repository)],
  child: MaterialApp(home: Scaffold(body: child)),
);

SocialMediaAsset gif(String id) => SocialMediaAsset(
  type: SocialMediaAssetType.gif,
  source: SocialMediaSource.tenor,
  mediaId: id,
  previewRef: 'https://invalid.example.test/$id.gif',
  mediaRef: 'https://invalid.example.test/$id-full.gif',
  width: 320,
  height: 180,
  altText: 'GIF $id',
);

SocialMediaAsset sticker(String id) => SocialMediaAsset(
  type: SocialMediaAssetType.sticker,
  source: SocialMediaSource.tobyTv,
  mediaId: id,
  previewRef: 'https://invalid.example.test/$id.webp',
  mediaRef: 'https://invalid.example.test/$id.webp',
  width: 512,
  height: 512,
  altText: 'Sticker $id',
);

StickerPack pack(String id) =>
    StickerPack(id: id, name: 'Movie Night', stickerCount: 1);

class FakeSocialMediaRepository implements SocialMediaRepository {
  SocialMediaPage<SocialMediaAsset> trending = const SocialMediaPage(items: []);
  SocialMediaPage<StickerPack> packs = const SocialMediaPage(items: []);
  final trendingPages = <String, SocialMediaPage<SocialMediaAsset>>{};
  final searchResults = <String, SocialMediaPage<SocialMediaAsset>>{};
  final stickerResults = <String, SocialMediaPage<SocialMediaAsset>>{};
  final searchGates = <String, Completer<SocialMediaPage<SocialMediaAsset>>>{};
  Completer<SocialMediaPage<SocialMediaAsset>>? trendingGate;
  bool failTrending = false;
  bool failSearch = false;
  int trendingCalls = 0;
  int searchCalls = 0;
  int packCalls = 0;
  int stickerCalls = 0;

  @override
  Future<SocialMediaPage<SocialMediaAsset>> trendingGifs({
    String? cursor,
  }) async {
    trendingCalls++;
    final gate = trendingGate;
    if (gate != null) return gate.future;
    if (failTrending) throw Exception('unavailable');
    return cursor == null ? trending : trendingPages[cursor] ?? trending;
  }

  @override
  Future<SocialMediaPage<SocialMediaAsset>> searchGifs(
    String query, {
    String? cursor,
  }) async {
    searchCalls++;
    if (failSearch) throw Exception('unavailable');
    final gate = searchGates[query];
    if (gate != null) return gate.future;
    return searchResults[query] ?? const SocialMediaPage(items: []);
  }

  @override
  Future<SocialMediaPage<StickerPack>> stickerPacks({String? cursor}) async {
    packCalls++;
    return packs;
  }

  @override
  Future<SocialMediaPage<SocialMediaAsset>> stickers(
    String packId, {
    String? cursor,
  }) async {
    stickerCalls++;
    return stickerResults[packId] ?? const SocialMediaPage(items: []);
  }
}
