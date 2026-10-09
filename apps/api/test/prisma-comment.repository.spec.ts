import { randomUUID } from "node:crypto";
import { describe, expect, it, vi } from "vitest";

import { PrismaCommentRepository } from "../src/comments/infrastructure/prisma-comment.repository.js";
import type { PrismaService } from "../src/prisma/prisma.service.js";

describe("PrismaCommentRepository episode visibility", () => {
  it("requires a published, available episode and season beneath a visible series", async () => {
    const count = vi.fn(async () => 1);
    const repository = new PrismaCommentRepository(
      { catalogueEpisode: { count } } as unknown as PrismaService,
    );
    const now = new Date("2026-10-09T12:00:00Z");

    await expect(repository.isVisibleEpisode(randomUUID(), now)).resolves.toBe(
      true,
    );

    const where = count.mock.calls[0]![0].where;
    expect(where).toEqual(
      expect.objectContaining({
        id: expect.any(String),
        AND: [
          expect.objectContaining({
            publicationState: "PUBLISHED",
            season: expect.objectContaining({
              is: expect.objectContaining({
                publicationState: "PUBLISHED",
                series: expect.objectContaining({
                  is: expect.objectContaining({
                    kind: "SERIES",
                    publicationState: "PUBLISHED",
                    rightsEvidence: expect.objectContaining({ some: expect.anything() }),
                  }),
                }),
              }),
            }),
          }),
        ],
      }),
    );
  });

  it("fails closed when the episode visibility predicate finds no row", async () => {
    const repository = new PrismaCommentRepository(
      { catalogueEpisode: { count: vi.fn(async () => 0) } } as unknown as PrismaService,
    );

    await expect(
      repository.isVisibleEpisode(randomUUID(), new Date("2026-10-09T12:00:00Z")),
    ).resolves.toBe(false);
  });
});
