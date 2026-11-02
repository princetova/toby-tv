import { randomUUID } from "node:crypto";
import { describe, expect, it, vi } from "vitest";

import { PrismaCommentRepository } from "../src/comments/infrastructure/prisma-comment.repository.js";
import { viewerEpisodeVisibility } from "../src/catalogue/infrastructure/catalogue-visibility.js";
import type { Prisma } from "../src/generated/prisma/client.js";
import type { PrismaService } from "../src/prisma/prisma.service.js";

describe("PrismaCommentRepository episode visibility", () => {
  it("requires a published, available episode and season beneath a visible series", async () => {
    const count = vi.fn(
      async (_: { where: Prisma.CatalogueEpisodeWhereInput }) => 1,
    );
    const repository = new PrismaCommentRepository(
      { catalogueEpisode: { count } } as unknown as PrismaService,
    );
    const now = new Date("2026-10-09T12:00:00Z");

    await expect(repository.isVisibleEpisode(randomUUID(), now)).resolves.toBe(
      true,
    );

    const where = count.mock.calls[0]![0].where;
    expect(where).toEqual({
      id: expect.any(String),
      AND: [viewerEpisodeVisibility(now)],
    });
  });

  it.each([
    "a draft episode",
    "a draft season",
    "an unavailable episode",
    "an unpublished series",
  ])("fails closed for %s", async () => {
    const repository = new PrismaCommentRepository(
      { catalogueEpisode: { count: vi.fn(async () => 0) } } as unknown as PrismaService,
    );

    await expect(
      repository.isVisibleEpisode(randomUUID(), new Date("2026-10-09T12:00:00Z")),
    ).resolves.toBe(false);
  });
});
