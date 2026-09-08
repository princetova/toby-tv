import { ApiHttpException } from "../../common/http/api-http.exception.js";
import type { GifProvider } from "../domain/gif-provider.port.js";
import type {
  SocialMediaAsset,
  SocialMediaPage,
} from "../domain/social-media.models.js";

const endpoint = "https://tenor.googleapis.com/v2";
const clientKey = "toby_tv";

export class UnavailableGifProvider implements GifProvider {
  trending(): Promise<never> {
    return Promise.reject(unavailable());
  }

  search(): Promise<never> {
    return Promise.reject(unavailable());
  }

  resolve(): Promise<never> {
    return Promise.reject(unavailable());
  }
}

export class TenorGifProvider implements GifProvider {
  constructor(
    private readonly apiKey: string,
    private readonly fetchJson: (url: URL) => Promise<unknown> = requestJson,
  ) {}

  trending(input: {
    limit: number;
    cursor?: string;
  }): Promise<SocialMediaPage<SocialMediaAsset>> {
    return this.page("featured", input);
  }

  search(input: {
    query: string;
    limit: number;
    cursor?: string;
  }): Promise<SocialMediaPage<SocialMediaAsset>> {
    return this.page("search", input);
  }

  async resolve(mediaId: string): Promise<SocialMediaAsset> {
    if (!/^[A-Za-z0-9_-]{1,128}$/.test(mediaId)) throw invalidMedia();
    const response = await this.fetchJson(
      this.url("posts", { ids: mediaId, limit: "1" }),
    );
    const page = normalizeTenorPage(response);
    const asset = page.items.find((item) => item.mediaId === mediaId);
    if (!asset) throw invalidMedia();
    return asset;
  }

  private async page(
    resource: "featured" | "search",
    input: { limit: number; cursor?: string; query?: string },
  ): Promise<SocialMediaPage<SocialMediaAsset>> {
    const response = await this.fetchJson(
      this.url(resource, {
        ...(resource === "search" ? { q: input.query ?? "" } : {}),
        limit: String(input.limit),
        ...(input.cursor ? { pos: input.cursor } : {}),
      }),
    );
    return normalizeTenorPage(response);
  }

  private url(resource: string, values: Record<string, string>): URL {
    const url = new URL(`${endpoint}/${resource}`);
    url.search = new URLSearchParams({
      key: this.apiKey,
      client_key: clientKey,
      contentfilter: "medium",
      media_filter: "gif,tinygif",
      ...values,
    }).toString();
    return url;
  }
}

export function normalizeTenorPage(
  value: unknown,
): SocialMediaPage<SocialMediaAsset> {
  const object = record(value);
  const rawItems = Array.isArray(object.results) ? object.results : [];
  const items = rawItems
    .map(normalizeTenorResult)
    .filter((item): item is SocialMediaAsset => item !== null);
  return {
    items,
    nextCursor:
      typeof object.next === "string" && object.next.length <= 512
        ? object.next || null
        : null,
  };
}

export function normalizeTenorResult(value: unknown): SocialMediaAsset | null {
  const item = record(value);
  const formats = record(item.media_formats);
  const preview = mediaFormat(formats.tinygif);
  const media = mediaFormat(formats.gif);
  const id = typeof item.id === "string" ? item.id : "";
  if (!preview || !media || !/^[A-Za-z0-9_-]{1,128}$/.test(id)) return null;
  return {
    type: "GIF",
    mediaId: id,
    source: "TENOR",
    previewRef: preview.url,
    mediaRef: media.url,
    width: media.width,
    height: media.height,
    ...(typeof item.content_description === "string" &&
    item.content_description.trim()
      ? { altText: item.content_description.trim().slice(0, 160) }
      : {}),
  };
}

function mediaFormat(value: unknown) {
  const media = record(value);
  const dimensions = Array.isArray(media.dims) ? media.dims : [];
  const width = Number(dimensions[0]);
  const height = Number(dimensions[1]);
  const url = typeof media.url === "string" ? safeTenorUrl(media.url) : null;
  return url && validDimension(width) && validDimension(height)
    ? { url, width, height }
    : null;
}

function safeTenorUrl(value: string): string | null {
  try {
    const url = new URL(value);
    return url.protocol === "https:" && url.hostname === "media.tenor.com"
      ? url.toString()
      : null;
  } catch {
    return null;
  }
}

function validDimension(value: number) {
  return Number.isSafeInteger(value) && value > 0 && value <= 8192;
}

function record(value: unknown): Record<string, unknown> {
  return value !== null && typeof value === "object"
    ? (value as Record<string, unknown>)
    : {};
}

async function requestJson(url: URL): Promise<unknown> {
  try {
    const response = await fetch(url, {
      headers: { accept: "application/json" },
      signal: AbortSignal.timeout(8_000),
    });
    if (!response.ok) throw unavailable();
    return response.json();
  } catch (error) {
    if (error instanceof ApiHttpException) throw error;
    throw unavailable();
  }
}

function unavailable() {
  return new ApiHttpException(
    "GIF_PROVIDER_UNAVAILABLE",
    "GIFs are temporarily unavailable. Try again later.",
    503,
  );
}

function invalidMedia() {
  return new ApiHttpException(
    "SOCIAL_MEDIA_UNAVAILABLE",
    "This media item is unavailable.",
    404,
  );
}
