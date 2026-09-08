import { Inject, Injectable } from "@nestjs/common";

import { ApiHttpException } from "../../common/http/api-http.exception.js";
import { APP_CONFIG, type AppConfig } from "../../config/app-config.js";
import { PrismaService } from "../../prisma/prisma.service.js";
import { GIF_PROVIDER, type GifProvider } from "../domain/gif-provider.port.js";
import type { SocialMediaAsset } from "../domain/social-media.models.js";

type PageInput = { limit: number; cursor?: string };
type StickerCursor = { order: number; id: string };

@Injectable()
export class SocialMediaService {
  constructor(
    private readonly prisma: PrismaService,
    @Inject(GIF_PROVIDER) private readonly gifs: GifProvider,
    @Inject(APP_CONFIG) private readonly config: AppConfig,
  ) {}

  trending(input: PageInput) {
    this.page(input);
    return this.gifs.trending(input);
  }

  search(query: string, input: PageInput) {
    this.page(input);
    const normalized = query.trim();
    if (!normalized || normalized.length > 80) {
      throw new ApiHttpException(
        "INVALID_GIF_QUERY",
        "Enter a GIF search up to 80 characters.",
        400,
      );
    }
    return this.gifs.search({ ...input, query: normalized });
  }

  async stickerPacks(input: PageInput) {
    this.page(input);
    const after = input.cursor ? this.cursor(input.cursor) : null;
    const rows = await this.prisma.socialStickerPack.findMany({
      where: {
        enabled: true,
        ...(after
          ? {
              OR: [
                { sortOrder: { gt: after.order } },
                { sortOrder: after.order, publicId: { gt: after.id } },
              ],
            }
          : {}),
      },
      orderBy: [{ sortOrder: "asc" }, { publicId: "asc" }],
      take: input.limit + 1,
      select: {
        publicId: true,
        name: true,
        coverMediaRef: true,
        sortOrder: true,
        _count: { select: { stickers: { where: { enabled: true } } } },
      },
    });
    const items = rows.slice(0, input.limit);
    const last = items.at(-1);
    return {
      items: items.map((row) => ({
        id: row.publicId,
        name: row.name,
        coverRef: this.safeStickerRef(row.coverMediaRef),
        stickerCount: row._count.stickers,
      })),
      nextCursor:
        rows.length > input.limit && last
          ? this.encode({ order: last.sortOrder, id: last.publicId })
          : null,
    };
  }

  async stickers(packPublicId: string, input: PageInput) {
    this.page(input);
    const after = input.cursor ? this.cursor(input.cursor) : null;
    const pack = await this.prisma.socialStickerPack.findFirst({
      where: { publicId: packPublicId, enabled: true },
      select: { id: true },
    });
    if (!pack) throw unavailable();
    const rows = await this.prisma.socialSticker.findMany({
      where: {
        packId: pack.id,
        enabled: true,
        ...(after
          ? {
              OR: [
                { sortOrder: { gt: after.order } },
                { sortOrder: after.order, publicId: { gt: after.id } },
              ],
            }
          : {}),
      },
      orderBy: [{ sortOrder: "asc" }, { publicId: "asc" }],
      take: input.limit + 1,
      select: {
        publicId: true,
        mediaRef: true,
        previewRef: true,
        width: true,
        height: true,
        altText: true,
        sortOrder: true,
      },
    });
    const items = rows.slice(0, input.limit);
    const last = items.at(-1);
    return {
      items: items.map((row) => this.sticker(row)),
      nextCursor:
        rows.length > input.limit && last
          ? this.encode({ order: last.sortOrder, id: last.publicId })
          : null,
    };
  }

  async resolve(input: {
    type: string;
    provider?: string;
    mediaId: string;
  }): Promise<SocialMediaAsset> {
    if (input.type === "GIF") {
      if (input.provider !== "TENOR") throw unavailable();
      return this.gifs.resolve(input.mediaId);
    }
    if (input.type !== "STICKER" || input.provider !== "TOBY_TV") {
      throw unavailable();
    }
    const row = await this.prisma.socialSticker.findFirst({
      where: {
        publicId: input.mediaId,
        enabled: true,
        pack: { enabled: true },
      },
      select: {
        publicId: true,
        mediaRef: true,
        previewRef: true,
        width: true,
        height: true,
        altText: true,
        sortOrder: true,
      },
    });
    if (!row) throw unavailable();
    return this.sticker(row);
  }

  private sticker(row: {
    publicId: string;
    mediaRef: string;
    previewRef: string | null;
    width: number;
    height: number;
    altText: string | null;
  }): SocialMediaAsset {
    const mediaRef = this.safeStickerRef(row.mediaRef);
    const previewRef = this.safeStickerRef(row.previewRef) ?? mediaRef;
    if (
      !mediaRef ||
      !previewRef ||
      !validDimension(row.width) ||
      !validDimension(row.height)
    ) {
      throw unavailable();
    }
    return {
      type: "STICKER",
      source: "TOBY_TV",
      mediaId: row.publicId,
      mediaRef,
      previewRef,
      width: row.width,
      height: row.height,
      ...(row.altText ? { altText: row.altText } : {}),
    };
  }

  private safeStickerRef(value: string | null): string | null {
    const base = this.config.artworkStorage.publicBaseUrl.trim();
    if (!value || !base) return null;
    try {
      const url = new URL(value);
      const prefix = new URL(`${base.replace(/\/$/, "")}/social/stickers/`);
      return url.protocol === "https:" &&
        !url.username &&
        !url.password &&
        url.origin === prefix.origin &&
        url.pathname.startsWith(prefix.pathname)
        ? url.toString()
        : null;
    } catch {
      return null;
    }
  }

  private page(input: PageInput) {
    if (!Number.isInteger(input.limit) || input.limit < 1 || input.limit > 50) {
      throw new ApiHttpException(
        "INVALID_SOCIAL_MEDIA_PAGE",
        "Invalid media page.",
        400,
      );
    }
  }

  private cursor(value: string): StickerCursor {
    try {
      const decoded = JSON.parse(
        Buffer.from(value, "base64url").toString("utf8"),
      ) as Partial<StickerCursor>;
      if (
        value.length > 512 ||
        !Number.isSafeInteger(decoded.order) ||
        typeof decoded.id !== "string" ||
        !/^[0-9a-f-]{36}$/i.test(decoded.id)
      ) {
        throw new Error("invalid");
      }
      return decoded as StickerCursor;
    } catch {
      throw new ApiHttpException(
        "INVALID_SOCIAL_MEDIA_PAGE",
        "Invalid media page.",
        400,
      );
    }
  }

  private encode(value: StickerCursor) {
    return Buffer.from(JSON.stringify(value), "utf8").toString("base64url");
  }
}

function validDimension(value: number) {
  return Number.isSafeInteger(value) && value > 0 && value <= 8192;
}

function unavailable() {
  return new ApiHttpException(
    "SOCIAL_MEDIA_UNAVAILABLE",
    "This media item is unavailable.",
    404,
  );
}
