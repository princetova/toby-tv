import { describe, expect, it, vi } from 'vitest';

import { SeriesAdminService } from '../src/admin/application/series-admin.service.js';
import type { AdminIdentity } from '../src/admin/domain/admin.models.js';
import type { PrismaService } from '../src/prisma/prisma.service.js';

const actor: AdminIdentity = {
  id: '10000000-0000-4000-8000-000000000001',
  userId: '20000000-0000-4000-8000-000000000001',
  role: 'CONTENT_ADMIN',
};
const titleId = '30000000-0000-4000-8000-000000000001';
const seasonId = '40000000-0000-4000-8000-000000000001';
const episodeId = '50000000-0000-4000-8000-000000000001';

describe('SeriesAdminService', () => {
  it('cannot create a season for a movie', async () => {
    const tx = {
      catalogueTitle: { findFirst: vi.fn().mockResolvedValue(null) },
      adminAuditEvent: { create: vi.fn() },
    };
    const service = new SeriesAdminService({
      $transaction: (operation: (value: unknown) => unknown) => operation(tx),
    } as unknown as PrismaService);

    await expect(
      service.createSeason(actor, titleId, {
        seasonNumber: 1,
        title: 'Season 1',
      }),
    ).rejects.toMatchObject({ status: 404 });
    expect(tx.adminAuditEvent.create).not.toHaveBeenCalled();
  });

  it('creates a unique season inside the requested series and audits it', async () => {
    const create = vi.fn().mockResolvedValue({ id: seasonId, seriesId: titleId, seasonNumber: 1 });
    const audit = vi.fn().mockResolvedValue({});
    const tx = {
      catalogueTitle: { findFirst: vi.fn().mockResolvedValue({ id: titleId }) },
      catalogueSeason: { create },
      adminAuditEvent: { create: audit },
    };
    const service = new SeriesAdminService({
      $transaction: (operation: (value: unknown) => unknown) => operation(tx),
    } as unknown as PrismaService);

    await service.createSeason(actor, titleId, {
      seasonNumber: 1,
      title: 'Season 1',
    });

    expect(create).toHaveBeenCalledWith(expect.objectContaining({
      data: expect.objectContaining({ seriesId: titleId, seasonNumber: 1 }),
    }));
    expect(audit).toHaveBeenCalledWith(expect.objectContaining({
      data: expect.objectContaining({ action: 'SEASON_CREATED', entityId: titleId }),
    }));
  });

  it('rejects cross-series episode creation before mutation', async () => {
    const create = vi.fn();
    const tx = {
      catalogueSeason: { findFirst: vi.fn().mockResolvedValue(null) },
      catalogueEpisode: { create },
      adminAuditEvent: { create: vi.fn() },
    };
    const service = new SeriesAdminService({
      $transaction: (operation: (value: unknown) => unknown) => operation(tx),
    } as unknown as PrismaService);

    await expect(
      service.createEpisode(actor, titleId, seasonId, {
        episodeNumber: 1,
        title: 'Dream',
        synopsis: 'The first episode.',
        runtimeMinutes: 24,
      }),
    ).rejects.toMatchObject({ status: 404 });
    expect(create).not.toHaveBeenCalled();
  });

  it('creates a displayable episode under the requested season', async () => {
    const created = {
      id: episodeId,
      seasonId,
      episodeNumber: 1,
      title: 'Dream',
      synopsis: 'The first episode.',
      runtimeMinutes: 24,
      publicationState: 'DRAFT',
      availableFrom: new Date('2026-10-01T00:00:00.000Z'),
      availableUntil: null,
      publishedAt: null,
      playbackProvider: null,
      protectedPlaybackRef: null,
      mediaIngestionJobs: [],
    };
    const create = vi.fn().mockResolvedValue(created);
    const tx = {
      catalogueSeason: {
        findFirst: vi.fn().mockResolvedValue({ id: seasonId, publicationState: 'DRAFT' }),
      },
      catalogueEpisode: { create },
      adminAuditEvent: { create: vi.fn().mockResolvedValue({}) },
    };
    const service = new SeriesAdminService({
      $transaction: (operation: (value: unknown) => unknown) => operation(tx),
    } as unknown as PrismaService);

    await expect(
      service.createEpisode(actor, titleId, seasonId, {
        episodeNumber: 1,
        title: 'Dream',
        synopsis: 'The first episode.',
        runtimeMinutes: 24,
      }),
    ).resolves.toEqual(created);

    expect(create).toHaveBeenCalledWith(
      expect.objectContaining({
        data: expect.objectContaining({ seasonId, episodeNumber: 1 }),
        select: expect.objectContaining({
          seasonId: true,
          title: true,
          runtimeMinutes: true,
          publicationState: true,
        }),
      }),
    );
  });

  it('requires secure media before publishing an episode', async () => {
    const update = vi.fn();
    const tx = {
      catalogueEpisode: {
        findFirst: vi.fn().mockResolvedValue({
          id: episodeId,
          publicationState: 'DRAFT',
          playbackProvider: null,
          protectedPlaybackRef: null,
        }),
        update,
      },
      adminAuditEvent: { create: vi.fn() },
    };
    const service = new SeriesAdminService({
      $transaction: (operation: (value: unknown) => unknown) => operation(tx),
    } as unknown as PrismaService);

    await expect(
      service.episodeAction(actor, titleId, seasonId, episodeId, 'publish'),
    ).rejects.toMatchObject({ status: 409 });
    expect(update).not.toHaveBeenCalled();
  });

  it('requires a matching READY media job before publishing an episode', async () => {
    const update = vi.fn();
    const readyMedia = vi.fn().mockResolvedValue(null);
    const tx = {
      catalogueEpisode: {
        findFirst: vi.fn().mockResolvedValue({
          id: episodeId,
          publicationState: 'DRAFT',
          playbackProvider: 'MUX',
          protectedPlaybackRef: 'protected-playback-id',
        }),
        update,
      },
      mediaIngestionJob: { findFirst: readyMedia },
      adminAuditEvent: { create: vi.fn() },
    };
    const service = new SeriesAdminService({
      $transaction: (operation: (value: unknown) => unknown) => operation(tx),
    } as unknown as PrismaService);

    await expect(
      service.episodeAction(actor, titleId, seasonId, episodeId, 'publish'),
    ).rejects.toMatchObject({ status: 409 });

    expect(readyMedia).toHaveBeenCalledWith({
      where: {
        episodeId,
        state: 'READY',
        protectedPlaybackRef: 'protected-playback-id',
      },
      select: { id: true },
    });
    expect(update).not.toHaveBeenCalled();
  });

  it('publishes a season only after it has a playable published episode', async () => {
    const update = vi.fn().mockResolvedValue({ id: seasonId, publicationState: 'PUBLISHED' });
    const tx = {
      catalogueSeason: {
        findFirst: vi.fn().mockResolvedValue({ id: seasonId, publicationState: 'DRAFT' }),
        update,
      },
      catalogueEpisode: { count: vi.fn().mockResolvedValue(1) },
      adminAuditEvent: { create: vi.fn().mockResolvedValue({}) },
    };
    const service = new SeriesAdminService({
      $transaction: (operation: (value: unknown) => unknown) => operation(tx),
    } as unknown as PrismaService);

    await service.seasonAction(actor, titleId, seasonId, 'publish');

    expect(update).toHaveBeenCalledWith(expect.objectContaining({
      where: { id: seasonId },
      data: expect.objectContaining({ publicationState: 'PUBLISHED' }),
    }));
    expect(tx.catalogueEpisode.count).toHaveBeenCalledWith(expect.objectContaining({
      where: expect.objectContaining({
        seasonId,
        publicationState: 'PUBLISHED',
        playbackProvider: 'MUX',
        protectedPlaybackRef: { not: null },
        mediaIngestionJobs: {
          some: { state: 'READY', protectedPlaybackRef: { not: null } },
        },
      }),
    }));
  });
});
