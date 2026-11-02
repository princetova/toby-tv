import type {
  SocialMediaAsset,
  SocialMediaPage,
} from "./social-media.models.js";

export const GIF_PROVIDER = Symbol("GIF_PROVIDER");

export interface GifProvider {
  trending(input: {
    limit: number;
    cursor?: string;
  }): Promise<SocialMediaPage<SocialMediaAsset>>;
  search(input: {
    query: string;
    limit: number;
    cursor?: string;
  }): Promise<SocialMediaPage<SocialMediaAsset>>;
  resolve(mediaId: string): Promise<SocialMediaAsset>;
}
