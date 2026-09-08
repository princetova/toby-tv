export type SocialMediaAssetType = "GIF" | "STICKER";
export type SocialMediaSource = "TENOR" | "TOBY_TV";

export type SocialMediaAsset = {
  readonly type: SocialMediaAssetType;
  readonly mediaId: string;
  readonly source: SocialMediaSource;
  readonly previewRef: string;
  readonly mediaRef: string;
  readonly width: number;
  readonly height: number;
  readonly altText?: string;
};

export type SocialMediaPage<T> = {
  readonly items: readonly T[];
  readonly nextCursor: string | null;
};

export type StickerPackPresentation = {
  readonly id: string;
  readonly name: string;
  readonly coverRef: string | null;
  readonly stickerCount: number;
};
