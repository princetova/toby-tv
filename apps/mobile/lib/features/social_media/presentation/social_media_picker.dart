import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_theme.dart';
import '../../../design_system/tokens/app_spacing.dart';
import '../application/social_media_picker_controller.dart';
import '../domain/social_media_asset.dart';

Future<SocialMediaAsset?> showSocialMediaPicker(BuildContext context) =>
    showModalBottomSheet<SocialMediaAsset>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => const FractionallySizedBox(
        heightFactor: 0.86,
        child: SocialMediaPicker(),
      ),
    );

class SocialMediaPicker extends ConsumerStatefulWidget {
  const SocialMediaPicker({super.key});

  @override
  ConsumerState<SocialMediaPicker> createState() => _SocialMediaPickerState();
}

class _SocialMediaPickerState extends ConsumerState<SocialMediaPicker> {
  final _search = TextEditingController();

  @override
  void initState() {
    super.initState();
    scheduleMicrotask(() {
      if (mounted) {
        unawaited(ref.read(socialMediaPickerProvider.notifier).loadTrending());
      }
    });
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(socialMediaPickerProvider);
    final controller = ref.read(socialMediaPickerProvider.notifier);
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.large,
            0,
            AppSpacing.large,
            AppSpacing.small,
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  'Choose media',
                  style: Theme.of(
                    context,
                  ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
                ),
              ),
              TextButton(
                key: const ValueKey('social-media-cancel'),
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('Cancel'),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.large),
          child: SegmentedButton<SocialMediaPickerTab>(
            segments: const [
              ButtonSegment(
                value: SocialMediaPickerTab.gifs,
                label: Text('GIFs'),
                icon: Icon(Icons.gif_box_outlined),
              ),
              ButtonSegment(
                value: SocialMediaPickerTab.stickers,
                label: Text('Stickers'),
                icon: Icon(Icons.emoji_emotions_outlined),
              ),
            ],
            selected: {state.tab},
            onSelectionChanged: (selection) =>
                controller.selectTab(selection.single),
          ),
        ),
        const SizedBox(height: AppSpacing.medium),
        Expanded(
          child: switch (state.tab) {
            SocialMediaPickerTab.gifs => _GifPickerBody(
              search: _search,
              state: state,
              controller: controller,
              onSelected: (asset) => Navigator.of(context).pop(asset),
            ),
            SocialMediaPickerTab.stickers => _StickerPickerBody(
              state: state,
              controller: controller,
              onSelected: (asset) => Navigator.of(context).pop(asset),
            ),
          },
        ),
      ],
    );
  }
}

class _GifPickerBody extends StatelessWidget {
  const _GifPickerBody({
    required this.search,
    required this.state,
    required this.controller,
    required this.onSelected,
  });

  final TextEditingController search;
  final SocialMediaPickerState state;
  final SocialMediaPickerController controller;
  final ValueChanged<SocialMediaAsset> onSelected;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.large),
        child: TextField(
          key: const ValueKey('gif-search-field'),
          controller: search,
          onChanged: controller.updateGifQuery,
          textInputAction: TextInputAction.search,
          decoration: const InputDecoration(
            prefixIcon: Icon(Icons.search),
            hintText: 'Search GIFs…',
          ),
        ),
      ),
      if (state.gifRefreshing) const LinearProgressIndicator(),
      Expanded(
        child: _MediaGrid(
          key: const ValueKey('gif-grid'),
          items: state.gifs,
          loading: state.gifLoading,
          loadingMore: state.gifLoadingMore,
          error: state.gifError,
          emptyLabel: state.gifQuery.isEmpty
              ? 'No trending GIFs are available.'
              : 'No GIFs matched your search.',
          retry: controller.retryGifs,
          loadMore: state.gifNextCursor == null
              ? null
              : controller.loadMoreGifs,
          onSelected: onSelected,
        ),
      ),
    ],
  );
}

class _StickerPickerBody extends StatelessWidget {
  const _StickerPickerBody({
    required this.state,
    required this.controller,
    required this.onSelected,
  });

  final SocialMediaPickerState state;
  final SocialMediaPickerController controller;
  final ValueChanged<SocialMediaAsset> onSelected;

  @override
  Widget build(BuildContext context) {
    final selected = state.selectedPackId;
    final page = selected == null ? null : state.stickerPages[selected];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (state.packsLoading) const LinearProgressIndicator(),
        if (state.packError != null)
          _InlineError(message: state.packError!, retry: controller.loadPacks),
        if (!state.packsLoading &&
            state.packError == null &&
            state.packs.isEmpty)
          const Padding(
            padding: EdgeInsets.all(AppSpacing.large),
            child: Text(
              'No sticker packs are available yet.',
              textAlign: TextAlign.center,
            ),
          ),
        if (state.packs.isNotEmpty)
          SizedBox(
            height: 52,
            child: ListView.separated(
              key: const ValueKey('sticker-pack-list'),
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.large),
              scrollDirection: Axis.horizontal,
              itemCount: state.packs.length,
              separatorBuilder: (_, _) =>
                  const SizedBox(width: AppSpacing.small),
              itemBuilder: (context, index) {
                final pack = state.packs[index];
                return ChoiceChip(
                  key: ValueKey('sticker-pack-${pack.id}'),
                  label: Text(pack.name),
                  selected: pack.id == selected,
                  onSelected: (_) => controller.selectPack(pack.id),
                );
              },
            ),
          ),
        Expanded(
          child: _MediaGrid(
            key: ValueKey('sticker-grid-${selected ?? 'none'}'),
            items: page?.items ?? const [],
            loading: page?.loading ?? false,
            loadingMore: page?.loadingMore ?? false,
            error: page?.error,
            emptyLabel: selected == null
                ? 'Choose a sticker pack.'
                : 'This sticker pack is empty.',
            retry: selected == null
                ? controller.loadPacks
                : controller.retryStickers,
            loadMore: page?.nextCursor == null
                ? null
                : controller.loadMoreStickers,
            onSelected: onSelected,
          ),
        ),
      ],
    );
  }
}

class _MediaGrid extends StatelessWidget {
  const _MediaGrid({
    required this.items,
    required this.loading,
    required this.loadingMore,
    required this.emptyLabel,
    required this.retry,
    required this.loadMore,
    required this.onSelected,
    this.error,
    super.key,
  });

  final List<SocialMediaAsset> items;
  final bool loading;
  final bool loadingMore;
  final String? error;
  final String emptyLabel;
  final Future<void> Function() retry;
  final Future<void> Function()? loadMore;
  final ValueChanged<SocialMediaAsset> onSelected;

  @override
  Widget build(BuildContext context) {
    if (loading && items.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (error != null && items.isEmpty) {
      return Center(
        child: _InlineError(message: error!, retry: retry),
      );
    }
    if (items.isEmpty) return Center(child: Text(emptyLabel));
    return CustomScrollView(
      slivers: [
        if (error != null)
          SliverToBoxAdapter(
            child: _InlineError(message: error!, retry: retry),
          ),
        SliverPadding(
          padding: const EdgeInsets.all(AppSpacing.medium),
          sliver: SliverGrid.builder(
            gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
              maxCrossAxisExtent: 180,
              mainAxisSpacing: AppSpacing.small,
              crossAxisSpacing: AppSpacing.small,
            ),
            itemCount: items.length,
            itemBuilder: (context, index) {
              final asset = items[index];
              return InkWell(
                key: ValueKey('social-media-${asset.mediaId}'),
                onTap: () => onSelected(asset),
                borderRadius: BorderRadius.circular(12),
                child: SocialMediaPreview(asset: asset),
              );
            },
          ),
        ),
        if (loadMore != null)
          SliverToBoxAdapter(
            child: TextButton(
              key: const ValueKey('social-media-load-more'),
              onPressed: loadingMore ? null : loadMore,
              child: loadingMore
                  ? const SizedBox.square(
                      dimension: 24,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Load more'),
            ),
          ),
        const SliverToBoxAdapter(child: SizedBox(height: AppSpacing.large)),
      ],
    );
  }
}

class SocialMediaPreview extends StatelessWidget {
  const SocialMediaPreview({required this.asset, super.key});

  final SocialMediaAsset asset;

  @override
  Widget build(BuildContext context) => Semantics(
    image: true,
    label:
        asset.altText ??
        (asset.type == SocialMediaAssetType.gif ? 'GIF' : 'Sticker'),
    child: AspectRatio(
      aspectRatio: asset.width / asset.height,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: Image.network(
          asset.previewRef,
          fit: BoxFit.contain,
          frameBuilder: (context, child, frame, _) => frame == null
              ? ColoredBox(
                  color: context.tobyColors.elevatedSurface,
                  child: const Center(child: CircularProgressIndicator()),
                )
              : child,
          errorBuilder: (_, _, _) => ColoredBox(
            key: const ValueKey('social-media-image-fallback'),
            color: context.tobyColors.elevatedSurface,
            child: const Center(child: Icon(Icons.broken_image_outlined)),
          ),
        ),
      ),
    ),
  );
}

class _InlineError extends StatelessWidget {
  const _InlineError({required this.message, required this.retry});

  final String message;
  final Future<void> Function() retry;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(AppSpacing.medium),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(message, textAlign: TextAlign.center),
        TextButton(onPressed: retry, child: const Text('Retry')),
      ],
    ),
  );
}
