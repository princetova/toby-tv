import "reflect-metadata";
import { randomUUID } from "node:crypto";
import { describe, expect, it, vi } from "vitest";

import { ApiHttpException } from "../src/common/http/api-http.exception.js";
import { AccessTokenGuard } from "../src/auth/presentation/access-token.guard.js";
import { NoStoreInterceptor } from "../src/common/http/no-store.interceptor.js";
import { SocialMediaService } from "../src/social-media/application/social-media.service.js";
import type { GifProvider } from "../src/social-media/domain/gif-provider.port.js";
import type { SocialMediaAsset } from "../src/social-media/domain/social-media.models.js";
import {
  normalizeTenorPage,
  TenorGifProvider,
  UnavailableGifProvider,
} from "../src/social-media/infrastructure/tenor-gif.provider.js";
import { SocialMediaController } from "../src/social-media/presentation/social-media.controller.js";

const packId = randomUUID();
const stickerId = randomUUID();
const config = {
  artworkStorage: { publicBaseUrl: "https://cdn.example.test" },
};
const gif: SocialMediaAsset = {
  type: "GIF",
  source: "TENOR",
  mediaId: "tenor-1",
  previewRef: "https://media.tenor.com/preview.gif",
  mediaRef: "https://media.tenor.com/full.gif",
  width: 480,
  height: 270,
  altText: "Movie night",
};

function setup() {
  const gifs: GifProvider = {
    trending: vi.fn(async () => ({ items: [gif], nextCursor: "next" })),
    search: vi.fn(async () => ({ items: [gif], nextCursor: null })),
    resolve: vi.fn(async () => gif),
  };
  const prisma = {
    socialStickerPack: {
      findMany: vi.fn(async () => [
        {
          publicId: packId,
          name: "Movie Night",
          coverMediaRef: "https://cdn.example.test/social/stickers/cover.webp",
          sortOrder: 1,
          _count: { stickers: 2 },
        },
      ]),
      findFirst: vi.fn(async () => ({ id: "internal-pack" })),
    },
    socialSticker: {
      findMany: vi.fn(async () => [stickerRow()]),
      findFirst: vi.fn(async () => stickerRow()),
    },
  };
  return {
    service: new SocialMediaService(prisma as never, gifs, config as never),
    prisma,
    gifs,
  };
}

function stickerRow() {
  return {
    publicId: stickerId,
    mediaRef: "https://cdn.example.test/social/stickers/movie-night/peak.webp",
    previewRef: null,
    width: 512,
    height: 512,
    altText: "Peak cinema",
    sortOrder: 1,
  };
}

describe("SocialMediaService", () => {
  it("protects social media metadata with authentication and no-store", () => {
    expect(Reflect.getMetadata("__guards__", SocialMediaController)).toEqual([
      AccessTokenGuard,
    ]);
    expect(
      Reflect.getMetadata("__interceptors__", SocialMediaController),
    ).toEqual([NoStoreInterceptor]);
  });

  it("normalizes only safe bounded Tenor media references", () => {
    const page = normalizeTenorPage({
      next: "cursor",
      results: [
        {
          id: "safe-id",
          content_description: "Reaction",
          media_formats: {
            tinygif: {
              url: "https://media.tenor.com/preview.gif",
              dims: [220, 124],
            },
            gif: {
              url: "https://media.tenor.com/full.gif",
              dims: [640, 360],
            },
          },
        },
        {
          id: "unsafe-id",
          media_formats: {
            tinygif: {
              url: "https://malicious.example/preview.gif",
              dims: [1, 1],
            },
            gif: { url: "https://malicious.example/full.gif", dims: [1, 1] },
          },
        },
      ],
    });
    expect(page.items).toHaveLength(1);
    expect(page.items[0]).toMatchObject({
      type: "GIF",
      source: "TENOR",
      mediaId: "safe-id",
      width: 640,
      height: 360,
    });
    expect(page.nextCursor).toBe("cursor");
  });

  it("keeps the Tenor key server-side while returning normalized metadata", async () => {
    let requested: URL | undefined;
    const provider = new TenorGifProvider("server-secret", async (url) => {
      requested = url;
      return {
        results: [
          {
            id: "tenor-1",
            media_formats: {
              tinygif: { url: gif.previewRef, dims: [220, 124] },
              gif: { url: gif.mediaRef, dims: [gif.width, gif.height] },
            },
          },
        ],
      };
    });
    const page = await provider.search({ query: "cinema", limit: 12 });
    expect(requested?.pathname).toBe("/v2/search");
    expect(requested?.searchParams.get("contentfilter")).toBe("medium");
    expect(JSON.stringify(page)).not.toContain("server-secret");
  });

  it("fails safely without a configured GIF provider", async () => {
    await expect(new UnavailableGifProvider().trending()).rejects.toMatchObject(
      {
        code: "GIF_PROVIDER_UNAVAILABLE",
        status: 503,
      },
    );
  });

  it("provides bounded trending and trimmed search through the abstraction", async () => {
    const { service, gifs } = setup();
    await expect(service.trending({ limit: 20 })).resolves.toMatchObject({
      items: [gif],
    });
    await service.search("  movie night  ", { limit: 20 });
    expect(gifs.search).toHaveBeenCalledWith({
      query: "movie night",
      limit: 20,
    });
    expect(() => service.trending({ limit: 51 })).toThrow(ApiHttpException);
  });

  it("lists enabled sticker packs with bounded metadata and counts", async () => {
    const { service, prisma } = setup();
    const page = await service.stickerPacks({ limit: 20 });
    expect(page.items).toEqual([
      {
        id: packId,
        name: "Movie Night",
        coverRef: "https://cdn.example.test/social/stickers/cover.webp",
        stickerCount: 2,
      },
    ]);
    expect(prisma.socialStickerPack.findMany).toHaveBeenCalledWith(
      expect.objectContaining({ where: { enabled: true }, take: 21 }),
    );
  });

  it("cursor-paginates sticker packs without an unbounded read", async () => {
    const { service, prisma } = setup();
    const secondPackId = randomUUID();
    prisma.socialStickerPack.findMany.mockResolvedValueOnce([
      {
        publicId: packId,
        name: "Movie Night",
        coverMediaRef: null,
        sortOrder: 1,
        _count: { stickers: 1 },
      },
      {
        publicId: secondPackId,
        name: "Reactions",
        coverMediaRef: null,
        sortOrder: 2,
        _count: { stickers: 1 },
      },
    ] as never);
    const first = await service.stickerPacks({ limit: 1 });
    expect(first.items).toHaveLength(1);
    expect(first.nextCursor).toEqual(expect.any(String));
    prisma.socialStickerPack.findMany.mockResolvedValueOnce([]);
    await service.stickerPacks({ limit: 1, cursor: first.nextCursor! });
    expect(prisma.socialStickerPack.findMany).toHaveBeenLastCalledWith(
      expect.objectContaining({
        where: expect.objectContaining({
          enabled: true,
          OR: expect.any(Array),
        }),
        take: 2,
      }),
    );
  });

  it("loads only enabled stickers from an enabled requested pack", async () => {
    const { service, prisma } = setup();
    const page = await service.stickers(packId, { limit: 20 });
    expect(page.items[0]).toMatchObject({
      type: "STICKER",
      source: "TOBY_TV",
      mediaId: stickerId,
    });
    expect(prisma.socialSticker.findMany).toHaveBeenCalledWith(
      expect.objectContaining({
        where: expect.objectContaining({
          packId: "internal-pack",
          enabled: true,
        }),
        take: 21,
      }),
    );
  });

  it("rejects disabled or unavailable sticker packs", async () => {
    const { service, prisma } = setup();
    prisma.socialStickerPack.findFirst.mockResolvedValueOnce(null as never);
    await expect(service.stickers(packId, { limit: 20 })).rejects.toMatchObject(
      {
        code: "SOCIAL_MEDIA_UNAVAILABLE",
        status: 404,
      },
    );
  });

  it("resolves known stickers and never trusts arbitrary client media URLs", async () => {
    const { service, prisma } = setup();
    await expect(
      service.resolve({
        type: "STICKER",
        provider: "TOBY_TV",
        mediaId: stickerId,
      }),
    ).resolves.toMatchObject({ mediaId: stickerId, source: "TOBY_TV" });
    expect(prisma.socialSticker.findFirst).toHaveBeenCalledWith(
      expect.objectContaining({
        where: expect.objectContaining({
          publicId: stickerId,
          enabled: true,
          pack: { enabled: true },
        }),
      }),
    );
    await expect(
      service.resolve({ type: "GIF", provider: "MALICIOUS", mediaId: "x" }),
    ).rejects.toMatchObject({ code: "SOCIAL_MEDIA_UNAVAILABLE" });
    prisma.socialSticker.findFirst.mockResolvedValueOnce({
      ...stickerRow(),
      mediaRef: "https://malicious.example/sticker.webp",
    });
    await expect(
      service.resolve({
        type: "STICKER",
        provider: "TOBY_TV",
        mediaId: stickerId,
      }),
    ).rejects.toMatchObject({ code: "SOCIAL_MEDIA_UNAVAILABLE" });
  });

  it("resolves GIF identity through the configured provider, not a client URL", async () => {
    const { service, gifs } = setup();
    await expect(
      service.resolve({ type: "GIF", provider: "TENOR", mediaId: "tenor-1" }),
    ).resolves.toEqual(gif);
    expect(gifs.resolve).toHaveBeenCalledWith("tenor-1");
  });

  it("does not return provider credentials or internal sticker IDs", async () => {
    const { service } = setup();
    const output = await service.stickerPacks({ limit: 20 });
    expect(JSON.stringify(output)).not.toContain("internal-pack");
    expect(JSON.stringify(output)).not.toMatch(/secret|credential|apiKey/i);
  });
});
