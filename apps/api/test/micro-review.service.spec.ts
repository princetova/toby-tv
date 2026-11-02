import 'reflect-metadata';
import { randomUUID } from 'node:crypto';
import { describe, expect, it, vi } from 'vitest';

import type { AdminIdentity } from '../src/admin/domain/admin.models.js';
import type { FirebaseIdentity } from '../src/auth/domain/auth.models.js';
import { ApiHttpException } from '../src/common/http/api-http.exception.js';
import { MicroReviewService } from '../src/micro-reviews/application/micro-review.service.js';
import type { PrismaService } from '../src/prisma/prisma.service.js';

const profileId = randomUUID();
const titleId = randomUUID();
const episodeId = randomUUID();
const anotherEpisodeId = randomUUID();
const tagIds = [randomUUID(), randomUUID(), randomUUID(), randomUUID()];
const identity: FirebaseIdentity = {
  uid: 'micro-review-viewer',
  email: 'viewer@example.test',
  emailVerified: true,
};
const admin: AdminIdentity = {
  id: randomUUID(),
  userId: randomUUID(),
  role: 'SUPER_ADMIN',
};

function tag(id = tagIds[0]!, overrides: Record<string, unknown> = {}) {
  return {
    id,
    emoji: '🍿',
    label: 'Absolute Cinema',
    enabled: true,
    displayOrder: 10,
    ...overrides,
  };
}

function fixture(options: {
  eligible?: boolean;
  aggregates?: unknown[];
  episodeVisible?: boolean;
} = {}) {
  const executeRaw = vi.fn().mockResolvedValue(1);
  const deleteMany = vi.fn().mockResolvedValue({ count: 0 });
  const createMany = vi.fn().mockResolvedValue({ count: 1 });
  const episodeDeleteMany = vi.fn().mockResolvedValue({ count: 0 });
  const episodeCreateMany = vi.fn().mockResolvedValue({ count: 1 });
  const tx = {
    $executeRaw: executeRaw,
    microReviewTag: {
      count: vi.fn().mockImplementation(async (query) => query.where.id.in.length),
      create: vi.fn().mockResolvedValue(tag()),
      findUnique: vi.fn().mockResolvedValue(tag()),
      update: vi.fn().mockResolvedValue(tag()),
    },
    movieMicroReviewSelection: { deleteMany, createMany },
    episodeMicroReviewSelection: {
      deleteMany: episodeDeleteMany,
      createMany: episodeCreateMany,
    },
    adminAuditEvent: { create: vi.fn().mockResolvedValue({}) },
  };
  const prisma = {
    viewingProfile: { findFirst: vi.fn().mockResolvedValue({ id: profileId }) },
    catalogueTitle: { count: vi.fn().mockResolvedValue(1) },
    catalogueEpisode: {
      count: vi.fn().mockResolvedValue(options.episodeVisible === false ? 0 : 1),
    },
    watchProgress: {
      findUnique: vi.fn().mockResolvedValue(
        options.eligible === false
          ? { positionSeconds: 30, durationSeconds: 7200 }
          : { positionSeconds: 600, durationSeconds: 7200 },
      ),
    },
    microReviewTag: {
      findMany: vi.fn().mockResolvedValue([tag()]),
      count: vi.fn().mockResolvedValue(1),
      findFirst: vi.fn().mockResolvedValue({ displayOrder: 10 }),
    },
    movieMicroReviewSelection: { findMany: vi.fn().mockResolvedValue([]) },
    episodeMicroReviewSelection: { findMany: vi.fn().mockResolvedValue([]) },
    $queryRaw: vi.fn().mockResolvedValue(options.aggregates ?? []),
    $transaction: vi.fn(async (callback: (client: typeof tx) => unknown) =>
      callback(tx),
    ),
  };
  return {
    service: new MicroReviewService(prisma as unknown as PrismaService),
    prisma,
    tx,
    executeRaw,
    deleteMany,
    createMany,
    episodeDeleteMany,
    episodeCreateMany,
  };
}

describe('MicroReviewService', () => {
  it('returns active vocabulary only through the bounded ordered query', async () => {
    const { service, prisma } = fixture();
    await expect(service.activeTags(identity)).resolves.toHaveLength(1);
    expect(prisma.microReviewTag.findMany).toHaveBeenCalledWith(
      expect.objectContaining({ where: { enabled: true }, take: 100 }),
    );
  });

  it('allows an eligible viewer to replace selections transactionally', async () => {
    const { service, executeRaw, deleteMany, createMany } = fixture();
    await service.replaceSelections(identity, titleId, tagIds.slice(0, 2));
    expect(executeRaw).toHaveBeenCalledOnce();
    expect(deleteMany).toHaveBeenCalledWith({ where: { profileId, titleId } });
    expect(createMany).toHaveBeenCalledWith(
      expect.objectContaining({ data: expect.arrayContaining([
        { profileId, titleId, tagId: tagIds[0] },
        { profileId, titleId, tagId: tagIds[1] },
      ]) }),
    );
  });

  it('rejects an ineligible viewer before mutation', async () => {
    const { service, prisma } = fixture({ eligible: false });
    await expect(
      service.replaceSelections(identity, titleId, [tagIds[0]!]),
    ).rejects.toMatchObject({ code: 'MICRO_REVIEW_NOT_ELIGIBLE' });
    expect(prisma.$transaction).not.toHaveBeenCalled();
  });

  it('allows clearing historical selections without fabricating eligibility', async () => {
    const { service, deleteMany, createMany } = fixture({ eligible: false });
    await service.replaceSelections(identity, titleId, []);
    expect(deleteMany).toHaveBeenCalledOnce();
    expect(createMany).not.toHaveBeenCalled();
  });

  it('enforces three distinct tags server-side', async () => {
    const { service } = fixture();
    await expect(
      service.replaceSelections(identity, titleId, tagIds),
    ).rejects.toMatchObject({ code: 'MICRO_REVIEW_SELECTION_LIMIT' });
    await expect(
      service.replaceSelections(identity, titleId, [tagIds[0]!, tagIds[0]!]),
    ).rejects.toMatchObject({ code: 'MICRO_REVIEW_DUPLICATE_TAG' });
  });

  it('rejects disabled or unknown tags atomically', async () => {
    const current = fixture();
    current.tx.microReviewTag.count.mockResolvedValue(0);
    await expect(
      current.service.replaceSelections(identity, titleId, [tagIds[0]!]),
    ).rejects.toMatchObject({ code: 'MICRO_REVIEW_TAG_UNAVAILABLE' });
    expect(current.deleteMany).not.toHaveBeenCalled();
  });

  it('uses distinct-reviewer denominator and exposes percentages after three reviewers', async () => {
    const { service } = fixture({
      aggregates: [
        {
          ...tag(),
          voteCount: 3,
          reviewerCount: 4,
        },
        {
          ...tag(tagIds[1]!, { label: 'Peak' }),
          voteCount: 2,
          reviewerCount: 4,
        },
      ],
    });
    const result = await service.summary(identity, titleId);
    expect(result.reviewerCount).toBe(4);
    expect(result.topTags.map((item) => item.percentage)).toEqual([75, 50]);
  });

  it('suppresses percentages for samples smaller than three viewers', async () => {
    const { service } = fixture({
      aggregates: [{ ...tag(), voteCount: 1, reviewerCount: 1 }],
    });
    const result = await service.summary(identity, titleId);
    expect(result.showPercentages).toBe(false);
    expect(result.topTags[0]?.percentage).toBeNull();
  });

  it('keeps title and profile identity in every personal/aggregate query', async () => {
    const { service, prisma } = fixture();
    await service.summary(identity, titleId);
    expect(prisma.movieMicroReviewSelection.findMany).toHaveBeenCalledWith(
      expect.objectContaining({ where: expect.objectContaining({ profileId, titleId }) }),
    );
    expect(prisma.$queryRaw).toHaveBeenCalledOnce();
  });

  it('allows only SUPER_ADMIN to manage the vocabulary and audit changes', async () => {
    const { service, tx } = fixture();
    await expect(
      service.createTag({ ...admin, role: 'CONTENT_ADMIN' }, {
        emoji: '🔥', label: 'Peak', displayOrder: 20,
      }),
    ).rejects.toBeInstanceOf(ApiHttpException);
    await service.createTag(admin, {
      emoji: '🔥', label: 'Peak', displayOrder: 20,
    });
    expect(tx.adminAuditEvent.create).toHaveBeenCalledWith(
      expect.objectContaining({ data: expect.objectContaining({
        action: 'MICRO_REVIEW_TAG_CREATED',
        entityType: 'MICRO_REVIEW_TAG',
      }) }),
    );
  });

  it('edits enablement and order without deleting historical selections', async () => {
    const { service, tx } = fixture();
    await service.updateTag(admin, tagIds[0]!, {
      enabled: false,
      displayOrder: 90,
    });
    expect(tx.microReviewTag.update).toHaveBeenCalledWith(
      expect.objectContaining({
        where: { id: tagIds[0] },
        data: expect.objectContaining({ enabled: false, displayOrder: 90 }),
      }),
    );
  });

  it('rejects unavailable movies without leaking their catalogue state', async () => {
    const { service, prisma } = fixture();
    prisma.catalogueTitle.count.mockResolvedValue(0);
    await expect(service.summary(identity, titleId)).rejects.toMatchObject({
      code: 'CONTENT_NOT_AVAILABLE',
    });
  });

  it('uses the shared viewer-visible episode gate for episode summaries', async () => {
    const { service, prisma } = fixture();
    await expect(service.episodeSummary(identity, episodeId)).resolves.toMatchObject({
      eligible: true,
    });
    expect(prisma.catalogueEpisode.count).toHaveBeenCalledWith(
      expect.objectContaining({ where: expect.objectContaining({ id: episodeId }) }),
    );
    expect(prisma.episodeMicroReviewSelection.findMany).toHaveBeenCalledWith(
      expect.objectContaining({ where: expect.objectContaining({ profileId, episodeId }) }),
    );
  });

  it('rejects a hidden episode before exposing or mutating its reactions', async () => {
    const { service, prisma } = fixture({ episodeVisible: false });
    await expect(service.episodeSummary(identity, episodeId)).rejects.toMatchObject({
      code: 'CONTENT_NOT_AVAILABLE',
    });
    await expect(
      service.replaceEpisodeSelections(identity, episodeId, [tagIds[0]!]),
    ).rejects.toMatchObject({ code: 'CONTENT_NOT_AVAILABLE' });
    expect(prisma.$transaction).not.toHaveBeenCalled();
  });

  it('stores episode selections against only the reviewed episode', async () => {
    const { service, episodeDeleteMany, episodeCreateMany } = fixture();
    await service.replaceEpisodeSelections(identity, episodeId, tagIds.slice(0, 2));
    expect(episodeDeleteMany).toHaveBeenCalledWith({
      where: { profileId, episodeId },
    });
    expect(episodeCreateMany).toHaveBeenCalledWith(
      expect.objectContaining({
        data: expect.arrayContaining([
          { profileId, episodeId, tagId: tagIds[0] },
          { profileId, episodeId, tagId: tagIds[1] },
        ]),
      }),
    );

    await service.replaceEpisodeSelections(identity, anotherEpisodeId, [tagIds[0]!]);
    expect(episodeDeleteMany).toHaveBeenLastCalledWith({
      where: { profileId, episodeId: anotherEpisodeId },
    });
  });

  it('requires episode watch progress before creating selections', async () => {
    const { service, episodeCreateMany } = fixture({ eligible: false });
    await expect(
      service.replaceEpisodeSelections(identity, episodeId, [tagIds[0]!]),
    ).rejects.toMatchObject({ code: 'MICRO_REVIEW_NOT_ELIGIBLE' });
    expect(episodeCreateMany).not.toHaveBeenCalled();
  });
});
