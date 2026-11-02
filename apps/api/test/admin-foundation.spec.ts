import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';

import { describe, expect, it, vi } from 'vitest';

import { AdminService } from '../src/admin/application/admin.service.js';
import {
  hasAdminCapability,
  mayPublish,
  maySubmitForReview,
  mayUnpublish,
  type AdminIdentity,
} from '../src/admin/domain/admin.models.js';
import { requireDevelopmentAdminBootstrap } from '../src/admin/development/admin-bootstrap.guard.js';
import { createDevelopmentAdministrator } from '../src/admin/development/bootstrap-development-admin.js';
import { AdminGuard } from '../src/admin/presentation/admin.guard.js';
import { ApiHttpException } from '../src/common/http/api-http.exception.js';
import { viewerTitleVisibility } from '../src/catalogue/infrastructure/catalogue-visibility.js';
import type { PrismaService } from '../src/prisma/prisma.service.js';

const actor: AdminIdentity = {
  id: '10000000-0000-4000-8000-000000000001',
  userId: '20000000-0000-4000-8000-000000000001',
  role: 'CONTENT_ADMIN',
};

describe('administrator authorization foundation', () => {
  it('separates rights approval from content editing and publishing', () => {
    expect(hasAdminCapability('CONTENT_ADMIN', 'EDIT_RIGHTS')).toBe(true);
    expect(hasAdminCapability('CONTENT_ADMIN', 'REVIEW_RIGHTS')).toBe(false);
    expect(hasAdminCapability('RIGHTS_REVIEWER', 'REVIEW_RIGHTS')).toBe(true);
    expect(hasAdminCapability('RIGHTS_REVIEWER', 'PUBLISH_CATALOGUE')).toBe(false);
    expect(hasAdminCapability('SUPER_ADMIN', 'REVIEW_RIGHTS')).toBe(true);
    expect(hasAdminCapability('SUPER_ADMIN', 'INGEST_MEDIA')).toBe(true);
    expect(hasAdminCapability('CONTENT_ADMIN', 'INGEST_MEDIA')).toBe(true);
    expect(hasAdminCapability('RIGHTS_REVIEWER', 'INGEST_MEDIA')).toBe(false);
    expect(hasAdminCapability('SUPER_ADMIN', 'MANAGE_ARTWORK')).toBe(true);
    expect(hasAdminCapability('CONTENT_ADMIN', 'MANAGE_ARTWORK')).toBe(true);
    expect(hasAdminCapability('RIGHTS_REVIEWER', 'MANAGE_ARTWORK')).toBe(false);
    expect(hasAdminCapability('SUPER_ADMIN', 'MANAGE_DISCOVERY_METADATA')).toBe(true);
    expect(hasAdminCapability('CONTENT_ADMIN', 'MANAGE_DISCOVERY_METADATA')).toBe(false);
  });

  it('permits only the intended lifecycle transitions', () => {
    expect(maySubmitForReview('DRAFT')).toBe(true);
    expect(maySubmitForReview('UNPUBLISHED')).toBe(true);
    expect(maySubmitForReview('PUBLISHED')).toBe(false);
    expect(mayPublish('APPROVED')).toBe(true);
    expect(mayPublish('IN_REVIEW')).toBe(false);
    expect(mayUnpublish('PUBLISHED')).toBe(true);
    expect(mayUnpublish('APPROVED')).toBe(false);
  });

  it('returns generic authorization failures and trusts only a server record', async () => {
    const findFirst = vi.fn().mockResolvedValue(null);
    const guard = new AdminGuard({ administrator: { findFirst } } as unknown as PrismaService);
    const request = { firebaseIdentity: { uid: 'firebase-user', email: 'viewer@example.com', emailVerified: true } };
    const context = { switchToHttp: () => ({ getRequest: () => request }) } as never;
    await expect(guard.canActivate(context)).rejects.toMatchObject({
      response: { code: 'FORBIDDEN', message: 'You do not have permission to perform this action.' },
      status: 403,
    });
    expect(findFirst).toHaveBeenCalledWith(expect.objectContaining({
      where: expect.objectContaining({ user: expect.objectContaining({ firebaseUid: 'firebase-user' }) }),
    }));
    expect(request).not.toHaveProperty('adminIdentity');
  });

  it('rejects an unverified Firebase identity before any administrator lookup', async () => {
    const findFirst = vi.fn();
    const guard = new AdminGuard({ administrator: { findFirst } } as unknown as PrismaService);
    const request = { firebaseIdentity: { uid: 'firebase-user', email: 'viewer@example.com', emailVerified: false } };
    const context = { switchToHttp: () => ({ getRequest: () => request }) } as never;
    await expect(guard.canActivate(context)).rejects.toMatchObject({ status: 403 });
    expect(findFirst).not.toHaveBeenCalled();
  });

  it('creates a private draft catalogue title with normalized genres and protected artwork markers', async () => {
    const createAudit = vi.fn().mockResolvedValue({ id: 'audit' });
    const createTitle = vi.fn().mockResolvedValue({
      id: '30000000-0000-4000-8000-000000000009',
      kind: 'MOVIE',
      title: 'Night Run',
      slug: 'night-run',
      releaseYear: 2026,
      publicationState: 'DRAFT',
      availableFrom: new Date(),
      createdAt: new Date(),
    });
    const createMany = vi.fn().mockResolvedValue({ count: 2 });
    const transaction = {
      catalogueTitle: {
        findUnique: vi.fn().mockResolvedValue(null),
        create: createTitle,
      },
      catalogueTitleGenre: {
        deleteMany: vi.fn().mockResolvedValue({ count: 0 }),
        createMany,
      },
      catalogueGenre: {
        upsert: vi
          .fn()
          .mockResolvedValueOnce({ id: 'genre-action' })
          .mockResolvedValueOnce({ id: 'genre-thriller' }),
      },
      adminAuditEvent: { create: createAudit },
    };
    const prisma = {
      $transaction: <T>(callback: (tx: typeof transaction) => Promise<T>) =>
        callback(transaction),
    };
    const service = new AdminService(prisma as unknown as PrismaService);

    const created = await service.createTitle(actor, {
      kind: 'MOVIE',
      title: 'Night Run',
      synopsis: 'A defence-demo movie.',
      releaseYear: 2026,
      maturityRating: 'PG-13',
      runtimeMinutes: 101,
      genres: ['Action', ' action ', 'Thriller'],
    });

    expect(created).toMatchObject({
      id: '30000000-0000-4000-8000-000000000009',
      publicationState: 'DRAFT',
      genres: ['Action', 'Thriller'],
    });
    expect(createTitle).toHaveBeenCalledWith(
      expect.objectContaining({
        data: expect.objectContaining({
          slug: 'night-run',
          publicationState: 'DRAFT',
          posterRef: 'mux-thumbnail://protected',
          backdropRef: 'mux-thumbnail://protected',
        }),
      }),
    );
    expect(createMany).toHaveBeenCalledWith(
      expect.objectContaining({
        data: [
          expect.objectContaining({ genreId: 'genre-action' }),
          expect.objectContaining({ genreId: 'genre-thriller' }),
        ],
      }),
    );
    expect(createAudit).toHaveBeenCalledWith(
      expect.objectContaining({
        data: expect.objectContaining({ action: 'CATALOGUE_TITLE_CREATED' }),
      }),
    );
  });

  it('does not allow rights reviewers to create catalogue titles', async () => {
    const transaction = vi.fn();
    const service = new AdminService(
      { $transaction: transaction } as unknown as PrismaService,
    );
    await expect(
      service.createTitle(
        { ...actor, role: 'RIGHTS_REVIEWER' },
        {
          kind: 'MOVIE',
          title: 'Blocked',
          synopsis: 'Should not be created.',
          releaseYear: 2026,
          maturityRating: 'PG',
          runtimeMinutes: 90,
        },
      ),
    ).rejects.toMatchObject({ status: 403 });
    expect(transaction).not.toHaveBeenCalled();
  });

  it('rejects an equivalent draft rights record without deleting prior evidence', async () => {
    const create = vi.fn();
    const transaction = {
      catalogueTitle: { findUnique: vi.fn().mockResolvedValue({ id: 'title-id' }) },
      rightsEvidence: {
        findFirst: vi.fn().mockResolvedValue({ id: 'existing-draft' }),
        create,
      },
      adminAuditEvent: { create: vi.fn() },
    };
    const service = new AdminService({
      $transaction: <T>(callback: (tx: typeof transaction) => Promise<T>) => callback(transaction),
    } as unknown as PrismaService);

    await expect(service.createEvidence(actor, 'title-id', {
      licensor: 'Example Licensor',
      licenceType: 'SVOD',
      permittedTerritories: ['WORLDWIDE'],
      validFrom: '2026-01-01T00:00:00.000Z',
      evidenceRef: 'internal-rights-record-1',
    })).rejects.toMatchObject({ status: 409 });
    expect(create).not.toHaveBeenCalled();
  });

  it('reports the exact series publication gates without treating the parent as a media target', async () => {
    const findUnique = vi.fn().mockResolvedValue({
      id: 'series-id',
      kind: 'SERIES',
      title: 'Blue Lock',
      synopsis: 'A football series.',
      releaseYear: 2022,
      maturityRating: '13+',
      runtimeMinutes: null,
      publicationState: 'DRAFT',
      availableFrom: new Date('2026-01-01T00:00:00.000Z'),
      availableUntil: null,
      playbackProvider: null,
      protectedPlaybackRef: null,
      customArtwork: [],
      genres: [],
      rightsEvidence: [],
    });
    const rightsCount = vi.fn().mockResolvedValue(0);
    const playableEpisode = vi.fn().mockResolvedValue(null);
    const service = new AdminService({
      catalogueTitle: { findUnique },
      rightsEvidence: { count: rightsCount },
      catalogueEpisode: { findFirst: playableEpisode },
    } as unknown as PrismaService);

    const result = await service.detail(actor, 'series-id');

    expect(result.publicationRequirements).toMatchObject({
      metadataComplete: true,
      availabilityValid: true,
      approvedRights: false,
      mediaReady: false,
      approved: false,
    });
    expect(result.publicationRequirements.blockers).toContain(
      'Publish a season with a playable published episode.',
    );
    expect(playableEpisode).toHaveBeenCalledWith(
      expect.objectContaining({
        where: expect.objectContaining({
          season: expect.objectContaining({ seriesId: 'series-id' }),
        }),
      }),
    );
  });

  it('treats any current approved rights row as sufficient despite older drafts', async () => {
    const playableEpisode = vi.fn().mockResolvedValue({ id: 'episode-id' });
    const service = new AdminService({
      catalogueTitle: {
        findUnique: vi.fn().mockResolvedValue({
          id: 'series-id',
          kind: 'SERIES',
          title: 'Blue Lock',
          synopsis: 'A football series.',
          releaseYear: 2022,
          maturityRating: '13+',
          runtimeMinutes: null,
          publicationState: 'APPROVED',
          availableFrom: new Date('2026-01-01T00:00:00.000Z'),
          availableUntil: null,
          playbackProvider: null,
          protectedPlaybackRef: null,
          customArtwork: [],
          genres: [],
          rightsEvidence: [
            { reviewStatus: 'DRAFT' },
            { reviewStatus: 'DRAFT' },
            { reviewStatus: 'APPROVED' },
          ],
        }),
      },
      rightsEvidence: { count: vi.fn().mockResolvedValue(1) },
      catalogueEpisode: { findFirst: playableEpisode },
    } as unknown as PrismaService);

    const result = await service.detail(actor, 'series-id');

    expect(result.publicationRequirements).toMatchObject({
      metadataComplete: true,
      availabilityValid: true,
      approvedRights: true,
      mediaReady: true,
      approved: true,
      blockers: [],
    });
    expect(result.publicationRequirements.approvedRights).toBe(true);
    expect(playableEpisode).toHaveBeenCalledWith(
      expect.objectContaining({
        where: expect.objectContaining({
          publicationState: 'PUBLISHED',
          playbackProvider: 'MUX',
          protectedPlaybackRef: { not: null },
          mediaIngestionJobs: {
            some: { state: 'READY', protectedPlaybackRef: { not: null } },
          },
          season: expect.objectContaining({
            seriesId: 'series-id',
            publicationState: 'PUBLISHED',
          }),
        }),
      }),
    );
  });

  it('keeps a published series internally consistent in publication requirements', async () => {
    const service = new AdminService({
      catalogueTitle: {
        findUnique: vi.fn().mockResolvedValue({
          id: 'series-id',
          kind: 'SERIES',
          title: 'Blue Lock',
          synopsis: 'A football series.',
          releaseYear: 2022,
          maturityRating: '13+',
          runtimeMinutes: null,
          publicationState: 'PUBLISHED',
          availableFrom: new Date('2026-01-01T00:00:00.000Z'),
          availableUntil: null,
          playbackProvider: null,
          protectedPlaybackRef: null,
          customArtwork: [],
          genres: [],
          rightsEvidence: [],
        }),
      },
      rightsEvidence: { count: vi.fn().mockResolvedValue(1) },
      catalogueEpisode: { findFirst: vi.fn().mockResolvedValue({ id: 'episode-id' }) },
    } as unknown as PrismaService);

    const result = await service.detail(actor, 'series-id');

    expect(result.publicationRequirements).toMatchObject({
      metadataComplete: true,
      availabilityValid: true,
      approvedRights: true,
      mediaReady: true,
      approved: true,
      blockers: [],
    });
  });

  it('recognizes a Crown-shaped published season with one ready protected episode', async () => {
    const playableEpisode = vi.fn().mockResolvedValue({ id: 'wolferton-splash-id' });
    const service = new AdminService({
      catalogueTitle: {
        findUnique: vi.fn().mockResolvedValue({
          id: 'crown-series-id',
          kind: 'SERIES',
          title: 'The Crown (Season 1)',
          synopsis: 'A historical drama.',
          releaseYear: 2016,
          maturityRating: 'TV-MA',
          runtimeMinutes: null,
          publicationState: 'APPROVED',
          availableFrom: new Date('2026-01-01T00:00:00.000Z'),
          availableUntil: null,
          playbackProvider: null,
          protectedPlaybackRef: null,
          customArtwork: [],
          genres: [],
          rightsEvidence: [],
        }),
      },
      rightsEvidence: { count: vi.fn().mockResolvedValue(1) },
      catalogueEpisode: { findFirst: playableEpisode },
    } as unknown as PrismaService);

    const result = await service.detail(actor, 'crown-series-id');

    expect(result.publicationRequirements.mediaReady).toBe(true);
    expect(playableEpisode).toHaveBeenCalledWith(
      expect.objectContaining({
        where: expect.objectContaining({
          publicationState: 'PUBLISHED',
          playbackProvider: 'MUX',
          protectedPlaybackRef: { not: null },
          mediaIngestionJobs: {
            some: { state: 'READY', protectedPlaybackRef: { not: null } },
          },
          season: expect.objectContaining({
            seriesId: 'crown-series-id',
            publicationState: 'PUBLISHED',
          }),
        }),
      }),
    );
  });

  it.each([
    ['the season is still DRAFT', ['season', 'publicationState'], 'PUBLISHED'],
    ['the episode is still DRAFT', ['publicationState'], 'PUBLISHED'],
    ['the authoritative episode media is not READY', ['mediaIngestionJobs', 'some', 'state'], 'READY'],
  ])(
    'does not count an episode as playable when %s',
    async (_caseName, path, expectedValue) => {
      const playableEpisode = vi.fn().mockResolvedValue(null);
      const service = new AdminService({
        catalogueTitle: {
          findUnique: vi.fn().mockResolvedValue({
            id: 'series-id',
            kind: 'SERIES',
            title: 'Blue Lock',
            synopsis: 'A football series.',
            releaseYear: 2022,
            maturityRating: '13+',
            runtimeMinutes: null,
            publicationState: 'APPROVED',
            availableFrom: new Date('2026-01-01T00:00:00.000Z'),
            availableUntil: null,
            playbackProvider: null,
            protectedPlaybackRef: null,
            customArtwork: [],
            genres: [],
            rightsEvidence: [],
          }),
        },
        rightsEvidence: { count: vi.fn().mockResolvedValue(1) },
        catalogueEpisode: { findFirst: playableEpisode },
      } as unknown as PrismaService);

      const result = await service.detail(actor, 'series-id');
      const where = playableEpisode.mock.calls[0]?.[0]?.where;
      let actualValue = where;
      for (const segment of path) actualValue = actualValue?.[segment];

      expect(result.publicationRequirements.mediaReady).toBe(false);
      expect(actualValue).toBe(expectedValue);
    },
  );

  it('does not treat expired approved rights as current publication evidence', async () => {
    const service = new AdminService({
      catalogueTitle: {
        findUnique: vi.fn().mockResolvedValue({
          id: 'series-id',
          kind: 'SERIES',
          title: 'Blue Lock',
          synopsis: 'A football series.',
          releaseYear: 2022,
          maturityRating: '13+',
          runtimeMinutes: null,
          publicationState: 'APPROVED',
          availableFrom: new Date('2026-01-01T00:00:00.000Z'),
          availableUntil: null,
          playbackProvider: null,
          protectedPlaybackRef: null,
          customArtwork: [],
          genres: [],
          rightsEvidence: [{ reviewStatus: 'APPROVED' }],
        }),
      },
      // The production query applies validFrom <= now and validUntil > now;
      // an expired APPROVED record therefore contributes zero.
      rightsEvidence: { count: vi.fn().mockResolvedValue(0) },
      catalogueEpisode: { findFirst: vi.fn().mockResolvedValue({ id: 'episode-id' }) },
    } as unknown as PrismaService);

    const result = await service.detail(actor, 'series-id');

    expect(result.publicationRequirements).toMatchObject({
      approved: true,
      approvedRights: false,
      mediaReady: true,
    });
  });

  it('does not allow expired or missing evidence to publish', async () => {
    const update = vi.fn();
    const createAudit = vi.fn();
    const transaction = {
      catalogueTitle: {
        findUnique: vi.fn().mockResolvedValue({
          publicationState: 'APPROVED',
          kind: 'MOVIE',
          title: 'Big Buck Bunny',
          synopsis: 'A licensed open movie demonstration.',
          releaseYear: 2008,
          maturityRating: 'G',
          runtimeMinutes: 10,
          availableFrom: new Date('2026-01-01T00:00:00.000Z'),
          availableUntil: null,
          playbackProvider: 'MUX',
          protectedPlaybackRef: 'signed-playback-id',
        }),
        update,
      },
      rightsEvidence: { count: vi.fn().mockResolvedValue(0) },
      adminAuditEvent: { create: createAudit },
    };
    const prisma = { $transaction: (callback: (tx: unknown) => unknown) => callback(transaction) };
    const service = new AdminService(prisma as unknown as PrismaService);
    await expect(service.publish(actor, '30000000-0000-4000-8000-000000000001')).rejects.toBeInstanceOf(ApiHttpException);
    expect(update).not.toHaveBeenCalled();
    expect(createAudit).not.toHaveBeenCalled();
  });

  it('fails publication closed when ready secure media is missing', async () => {
    const update = vi.fn();
    const createAudit = vi.fn();
    const transaction = {
      catalogueTitle: {
        findUnique: vi.fn().mockResolvedValue({
          publicationState: 'APPROVED',
          kind: 'MOVIE',
          title: 'Draft movie',
          synopsis: 'Complete metadata but no media.',
          releaseYear: 2026,
          maturityRating: 'PG',
          runtimeMinutes: 90,
          availableFrom: new Date('2026-01-01T00:00:00.000Z'),
          availableUntil: null,
          playbackProvider: null,
          protectedPlaybackRef: null,
        }),
        update,
      },
      rightsEvidence: { count: vi.fn().mockResolvedValue(1) },
      adminAuditEvent: { create: createAudit },
    };
    const prisma = { $transaction: (callback: (tx: unknown) => unknown) => callback(transaction) };
    const service = new AdminService(prisma as unknown as PrismaService);
    await expect(service.publish(actor, '30000000-0000-4000-8000-000000000001')).rejects.toMatchObject({ status: 409 });
    expect(update).not.toHaveBeenCalled();
    expect(createAudit).not.toHaveBeenCalled();
  });

  it('publishes an APPROVED series when a PUBLISHED season contains a PUBLISHED episode with READY secure media', async () => {
    const update = vi.fn().mockResolvedValue({
      id: 'series',
      publicationState: 'PUBLISHED',
    });
    const transaction = {
      catalogueTitle: {
        findUnique: vi.fn().mockResolvedValue({
          publicationState: 'APPROVED',
          kind: 'SERIES',
          title: 'Blue Lock',
          synopsis: 'A complete series synopsis.',
          releaseYear: 2022,
          maturityRating: 'TV-14',
          runtimeMinutes: null,
          availableFrom: new Date('2026-01-01T00:00:00.000Z'),
          availableUntil: null,
          playbackProvider: null,
          protectedPlaybackRef: null,
        }),
        update,
      },
      rightsEvidence: { count: vi.fn().mockResolvedValue(1) },
      catalogueEpisode: {
        findFirst: vi.fn().mockResolvedValue({ id: 'episode' }),
      },
      adminAuditEvent: { create: vi.fn().mockResolvedValue({}) },
    };
    const service = new AdminService({
      $transaction: (callback: (tx: unknown) => unknown) => callback(transaction),
    } as unknown as PrismaService);

    await expect(
      service.publish(actor, '30000000-0000-4000-8000-000000000001'),
    ).resolves.toMatchObject({ publicationState: 'PUBLISHED' });
    expect(transaction.catalogueEpisode.findFirst).toHaveBeenCalledWith(
      expect.objectContaining({
        where: expect.objectContaining({
          publicationState: 'PUBLISHED',
          playbackProvider: 'MUX',
          protectedPlaybackRef: { not: null },
          mediaIngestionJobs: {
            some: { state: 'READY', protectedPlaybackRef: { not: null } },
          },
          season: expect.objectContaining({
            seriesId: '30000000-0000-4000-8000-000000000001',
            publicationState: 'PUBLISHED',
          }),
        }),
      }),
    );
  });

  it('rejects series publication when no playable published episode exists', async () => {
    const update = vi.fn();
    const transaction = {
      catalogueTitle: {
        findUnique: vi.fn().mockResolvedValue({
          publicationState: 'APPROVED',
          kind: 'SERIES',
          title: 'Series without media',
          synopsis: 'Complete metadata but no playable episode.',
          releaseYear: 2026,
          maturityRating: 'TV-14',
          runtimeMinutes: null,
          availableFrom: new Date('2026-01-01T00:00:00.000Z'),
          availableUntil: null,
          playbackProvider: null,
          protectedPlaybackRef: null,
        }),
        update,
      },
      rightsEvidence: { count: vi.fn().mockResolvedValue(1) },
      catalogueEpisode: { findFirst: vi.fn().mockResolvedValue(null) },
      adminAuditEvent: { create: vi.fn() },
    };
    const service = new AdminService({
      $transaction: (callback: (tx: unknown) => unknown) => callback(transaction),
    } as unknown as PrismaService);

    await expect(
      service.publish(actor, '30000000-0000-4000-8000-000000000001'),
    ).rejects.toMatchObject({ status: 409 });
    expect(update).not.toHaveBeenCalled();
  });

  it('publishes with currently valid approved evidence and appends an audit event', async () => {
    const update = vi.fn().mockResolvedValue({ id: 'title', publicationState: 'PUBLISHED' });
    const createAudit = vi.fn().mockResolvedValue({ id: 'audit' });
    const transaction = {
      catalogueTitle: {
        findUnique: vi.fn().mockResolvedValue({
          publicationState: 'APPROVED',
          kind: 'MOVIE',
          title: 'Big Buck Bunny',
          synopsis: 'A licensed open movie demonstration.',
          releaseYear: 2008,
          maturityRating: 'G',
          runtimeMinutes: 10,
          availableFrom: new Date('2026-01-01T00:00:00.000Z'),
          availableUntil: null,
          playbackProvider: 'MUX',
          protectedPlaybackRef: 'signed-playback-id',
        }),
        update,
      },
      rightsEvidence: { count: vi.fn().mockResolvedValue(1) },
      adminAuditEvent: { create: createAudit },
    };
    const prisma = { $transaction: (callback: (tx: unknown) => unknown) => callback(transaction) };
    const service = new AdminService(prisma as unknown as PrismaService);
    await service.publish(actor, '30000000-0000-4000-8000-000000000001');
    expect(update).toHaveBeenCalledWith(expect.objectContaining({ data: expect.objectContaining({ publicationState: 'PUBLISHED' }) }));
    expect(createAudit).toHaveBeenCalledWith(expect.objectContaining({ data: expect.objectContaining({ action: 'CATALOGUE_PUBLISHED' }) }));
  });
});

describe('rights fail-closed and bootstrap safety', () => {
  it('requires approved rights inside the current validity window for viewers', () => {
    const now = new Date('2026-08-11T12:00:00.000Z');
    expect(viewerTitleVisibility(now)).toEqual(expect.objectContaining({
      publicationState: 'PUBLISHED',
      rightsEvidence: {
        some: expect.objectContaining({
          reviewStatus: 'APPROVED',
          validFrom: { lte: now },
          OR: [{ validUntil: null }, { validUntil: { gt: now } }],
        }),
      },
    }));
  });

  it('accepts bootstrap only with every explicit development guard', () => {
    const approved = {
      NODE_ENV: 'development',
      DATABASE_URL: 'postgresql://runtime:private@runtime.invalid:6543/toby_tv',
      DIRECT_URL: 'postgresql://maintenance:private@direct.invalid:5432/toby_tv',
      ADMIN_BOOTSTRAP_TARGET: 'development',
      ALLOW_DEVELOPMENT_ADMIN_BOOTSTRAP: 'true',
      ADMIN_BOOTSTRAP_FIREBASE_UID: 'firebase-development-user',
      ALLOW_TEST_DATABASE_RESET: 'false',
    };
    expect(requireDevelopmentAdminBootstrap(approved)).toMatchObject({
      directDatabaseUrl: approved.DIRECT_URL,
      firebaseUid: 'firebase-development-user',
    });
    for (const change of [
      { NODE_ENV: 'production' },
      { ADMIN_BOOTSTRAP_TARGET: 'not-confirmed' },
      { ALLOW_DEVELOPMENT_ADMIN_BOOTSTRAP: 'false' },
      { ADMIN_BOOTSTRAP_FIREBASE_UID: '' },
      { ALLOW_TEST_DATABASE_RESET: 'true' },
      { DIRECT_URL: '' },
    ]) {
      expect(() => requireDevelopmentAdminBootstrap({ ...approved, ...change })).toThrow('not authorized');
    }
  });

  it.each([
    undefined,
    'not-a-postgresql-url',
    'postgresql://maintenance:private@pooler.invalid:6543/toby_tv',
    'postgresql://maintenance:private@pooler.invalid:5432/toby_tv?pgbouncer=true',
    'postgresql://maintenance:private@pooler.invalid:5432/toby_tv?pool_mode=transaction',
  ])('fails closed for an absent, malformed, or transaction-pooled direct connection', (directUrl) => {
    const secret = 'must-not-appear-in-errors';
    const environment = {
      NODE_ENV: 'development',
      DATABASE_URL: `postgresql://runtime:${secret}@runtime.invalid:6543/toby_tv`,
      DIRECT_URL: directUrl?.replace('private', secret),
      ADMIN_BOOTSTRAP_TARGET: 'development',
      ALLOW_DEVELOPMENT_ADMIN_BOOTSTRAP: 'true',
      ADMIN_BOOTSTRAP_FIREBASE_UID: 'firebase-development-user',
      ALLOW_TEST_DATABASE_RESET: 'false',
    };
    expect(() => requireDevelopmentAdminBootstrap(environment)).toThrow();
    try {
      requireDevelopmentAdminBootstrap(environment);
    } catch (error) {
      expect(String(error)).not.toContain(secret);
    }
  });

  it('refuses an existing administrator before looking up or creating a user', async () => {
    const findFirst = vi.fn();
    const create = vi.fn();
    const transaction = {
      administrator: { count: vi.fn().mockResolvedValue(1), create },
      user: { findFirst },
      adminAuditEvent: { create: vi.fn() },
    };
    const prisma = {
      $transaction: <T>(callback: (tx: typeof transaction) => Promise<T>) =>
        callback(transaction),
    };
    await expect(
      createDevelopmentAdministrator(prisma, 'firebase-development-user'),
    ).rejects.toThrow('An administrator already exists; bootstrap is disabled.');
    expect(findFirst).not.toHaveBeenCalled();
    expect(create).not.toHaveBeenCalled();
  });

  it('uses an additive migration and enforces audit immutability in PostgreSQL', () => {
    const migration = readFileSync(
      fileURLToPath(new URL('../prisma/migrations/20260811000100_admin_legal_content_pipeline/migration.sql', import.meta.url)),
      'utf8',
    );
    expect(migration).toContain('BEFORE UPDATE OR DELETE ON "admin_audit_events"');
    expect(migration).toContain('admin audit events are immutable');
    expect(migration).not.toMatch(/\b(?:DROP TABLE|TRUNCATE|DELETE FROM)\b/i);

    const ingestionMigration = readFileSync(
      fileURLToPath(new URL('../prisma/migrations/20260812000100_secure_media_ingestion/migration.sql', import.meta.url)),
      'utf8',
    );
    expect(ingestionMigration).toContain('media_ingestion_jobs_one_active_per_title_idx');
    expect(ingestionMigration).toContain('WHERE "state" IN (\'CREATED\', \'UPLOADING\', \'PROCESSING\')');
    expect(ingestionMigration).toContain('mux_webhook_events_mux_event_id_key');
    expect(ingestionMigration).not.toMatch(/\b(?:DROP TABLE|TRUNCATE|DELETE FROM)\b/i);
  });
});
