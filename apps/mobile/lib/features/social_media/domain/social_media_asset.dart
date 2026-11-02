enum SocialMediaAssetType { gif, sticker }

enum SocialMediaSource { tenor, tobyTv }

class SocialMediaAsset {
  const SocialMediaAsset({
    required this.type,
    required this.source,
    required this.mediaId,
    required this.previewRef,
    required this.mediaRef,
    required this.width,
    required this.height,
    this.altText,
  });

  factory SocialMediaAsset.fromJson(Map<String, dynamic> json) =>
      SocialMediaAsset(
        type: switch (json['type']) {
          'GIF' => SocialMediaAssetType.gif,
          'STICKER' => SocialMediaAssetType.sticker,
          _ => throw const FormatException('Unsupported social media type.'),
        },
        source: switch (json['source']) {
          'TENOR' => SocialMediaSource.tenor,
          'TOBY_TV' => SocialMediaSource.tobyTv,
          _ => throw const FormatException('Unsupported social media source.'),
        },
        mediaId: json['mediaId'] as String,
        previewRef: json['previewRef'] as String,
        mediaRef: json['mediaRef'] as String,
        width: json['width'] as int,
        height: json['height'] as int,
        altText: json['altText'] as String?,
      );

  final SocialMediaAssetType type;
  final SocialMediaSource source;
  final String mediaId;
  final String previewRef;
  final String mediaRef;
  final int width;
  final int height;
  final String? altText;
}

class SocialMediaPage<T> {
  const SocialMediaPage({required this.items, this.nextCursor});
  final List<T> items;
  final String? nextCursor;
}

class StickerPack {
  const StickerPack({
    required this.id,
    required this.name,
    required this.stickerCount,
    this.coverRef,
  });

  factory StickerPack.fromJson(Map<String, dynamic> json) => StickerPack(
    id: json['id'] as String,
    name: json['name'] as String,
    coverRef: json['coverRef'] as String?,
    stickerCount: json['stickerCount'] as int,
  );

  final String id;
  final String name;
  final String? coverRef;
  final int stickerCount;
}
