import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';

import { plainToInstance } from 'class-transformer';
import { validate } from 'class-validator';
import { describe, expect, it, vi } from 'vitest';

import type { FirebaseIdentity } from '../src/auth/domain/auth.models.js';
import type { AdminIdentity } from '../src/admin/domain/admin.models.js';
import type { AppConfig } from '../src/config/app-config.js';
import { MoodVibeService } from '../src/mood-vibes/application/mood-vibe.service.js';
import { seededMoodVibeIds } from '../src/mood-vibes/domain/seeded-mood-vibe-identities.js';
import type { MuxPlaybackSigner } from '../src/playback/domain/playback.ports.js';
import type { PrismaService } from '../src/prisma/prisma.service.js';
import { BrowseMoodVibeTitlesDto } from '../src/mood-vibes/presentation/mood-vibe.dto.js';

const identity: FirebaseIdentity = {
  uid: 'firebase-viewer',
  email: 'viewer@example.com',
  emailVerified: true,
};
const admin: AdminIdentity = {
  id: '10000000-0000-4000-8000-000000000001',
  userId: '20000000-0000-4000-8000-000000000001',
  role: 'SUPER_ADMIN',
};
const titleId = '30000000-0000-4000-8000-000000000001';
const vibeA = 'b1000000-0000-4000-8000-000000000001';
const vibeB = 'b1000000-0000-4000-8000-000000000002';
const movieA = '40000000-0000-4000-8000-000000000001';
const movieB = '40000000-0000-4000-8000-000000000002';

const row = (id = vibeA, overrides: Record<string, unknown> = {}) => ({
  id,
  emoji: '🌧️',
  label: 'Rainy Night',
  description: 'Moody stories.',
  enabled: true,
  displayOrder: 10,
  createdAt: new Date('2026-09-10T10:00:00.000Z'),
  updatedAt: new Date('2026-09-10T10:00:00.000Z'),
  ...overrides,
});

function fixture() {
  const executeRaw = vi.fn().mockResolvedValue(1);
  const auditCreate = vi.fn().mockResolvedValue({ id: 'audit' });
  const tx = {
    $executeRaw: executeRaw,
    catalogueTitle: { count: vi.fn().mockResolvedValue(1) },
    moodVibe: {
      count: vi.fn().mockResolvedValue(2),
      findFirst: vi.fn().mockResolvedValue({ displayOrder: 20 }),
      findUnique: vi.fn().mockResolvedValue(row()),
      create: vi.fn().mockResolvedValue(row()),
      update: vi.fn().mockResolvedValue(row()),
    },
    titleMoodVibe: {
      findMany: vi.fn().mockResolvedValue([{ vibeId: vibeA }]),
      deleteMany: vi.fn().mockResolvedValue({ count: 0 }),
      createMany: vi.fn().mockResolvedValue({ count: 0 }),
    },
    adminAuditEvent: { create: auditCreate },
  };
  const prisma = {
    viewingProfile: {
      findFirst: vi.fn().mockResolvedValue({ id: 'profile-1' }),
    },
    catalogueTitle: {
      count: vi.fn().mockResolvedValue(1),
      findMany: vi.fn().mockResolvedValue([]),
    },
    moodVibe: {
      findMany: vi.fn().mockResolvedValue([row()]),
      findFirst: vi.fn().mockResolvedValue(row()),
    },
    titleMoodVibe: {
      findMany: vi.fn().mockResolvedValue([{ vibeId: vibeA, vibe: row() }]),
    },
    $transaction: <T>(callback: (value: typeof tx) => Promise<T>) => callback(tx),
  };
  return {
    service: new MoodVibeService(
      prisma as unknown as PrismaService,
      { createArtwork: vi.fn() } as unknown as MuxPlaybackSigner,
      { mux: { artworkTokenTtlSeconds: 300 } } as AppConfig,
    ),
    prisma,
    tx,
    executeRaw,
    auditCreate,
  };
}

const movie = (id: string, releaseYear: number) => ({
  id,
  kind: 'MOVIE' as const,
  title: id === movieA ? 'Movie A' : 'Movie B',
  slug: id === movieA ? 'movie-a' : 'movie-b',
  synopsis: 'A safe synopsis.',
  releaseYear,
  maturityRating: 'PG',
  runtimeMinutes: 100,
  posterRef: null,
  backdropRef: null,
  playbackProvider: 'MUX' as const,
  protectedPlaybackRef: `playback-${id}`,
  licenceName: null,
  attributionText: null,
  rightsSourceUrl: null,
  availableFrom: null,
  availableUntil: null,
  customArtwork: [],
  genres: [{ genre: { name: 'Drama', slug: 'drama' } }],
});

describe('Mood & Vibe metadata foundation', () => {
  it('seeds the restrained starter vocabulary idempotently in an additive migration', () => {
    const migration = readFileSync(
      fileURLToPath(
        new URL(
          '../prisma/migrations/20260917000100_mood_vibes_v1/migration.sql',
          import.meta.url,
        ),
      ),
      'utf8',
    );
    for (const label of [
      'Rainy Night',
      'Mind-Bending',
      'Date Night',
      'Comfort Watch',
      'Adrenaline',
      'Late Night',
      'I Need a Laugh',
      'Keep Me Awake',
      'Emotional',
      'Weird & Unpredictable',
      'Easy Watch',
      'Serious Cinema',
    ]) {
      expect(migration).toContain(label);
    }
    for (const id of Object.values(seededMoodVibeIds)) {
      expect(migration).toContain(id);
    }
    expect(migration).toContain('ON CONFLICT ("id") DO NOTHING');
    expect(migration).toContain('mood_vibes_enabled_display_order_id_idx');
    expect(migration).toContain('title_mood_vibes_vibe_id_title_id_idx');
    expect(migration).not.toMatch(/\b(?:DROP TABLE|TRUNCATE|DELETE FROM)\b/i);
  });

  it('returns only safe enabled vocabulary fields to a viewer', async () => {
    const { service, prisma } = fixture();
    const result = await service.enabledVocabulary(identity);
    expect(prisma.moodVibe.findMany).toHaveBeenCalledWith(
      expect.objectContaining({ where: { enabled: true }, take: 100 }),
    );
    expect(result[0]).toEqual({
      id: vibeA,
      emoji: '🌧️',
      label: 'Rainy Night',
      description: 'Moody stories.',
      displayOrder: 10,
    });
    expect(result[0]).not.toHaveProperty('enabled');
    expect(result[0]).not.toHaveProperty('createdAt');
  });

  it('rejects an unverified viewer before querying profile state', async () => {
    const { service, prisma } = fixture();
    await expect(
      service.enabledVocabulary({ ...identity, emailVerified: false }),
    ).rejects.toMatchObject({ status: 403, code: 'EMAIL_NOT_VERIFIED' });
    expect(prisma.viewingProfile.findFirst).not.toHaveBeenCalled();
  });

  it('keeps title assignments isolated and exposes enabled assignments only', async () => {
    const { service, prisma } = fixture();
    await service.titleVibes(identity, titleId);
    expect(prisma.titleMoodVibe.findMany).toHaveBeenCalledWith(
      expect.objectContaining({
        where: { titleId, vibe: { enabled: true } },
      }),
    );
  });

  it('returns one bounded joined page for an enabled vibe using viewer visibility and READY media', async () => {
    const { service, prisma } = fixture();
    prisma.catalogueTitle.findMany.mockResolvedValue([
      movie(movieA, 2026),
      movie(movieB, 2025),
    ]);

    const result = await service.browseTitles(identity, vibeA, { limit: 1 });

    expect(prisma.catalogueTitle.findMany).toHaveBeenCalledWith(
      expect.objectContaining({
        take: 2,
        orderBy: [{ releaseYear: 'desc' }, { id: 'asc' }],
        where: expect.objectContaining({
          kind: 'MOVIE',
          playbackProvider: 'MUX',
          moodVibes: { some: { vibeId: vibeA } },
          mediaIngestionJobs: {
            some: expect.objectContaining({ state: 'READY' }),
          },
        }),
      }),
    );
    const request = prisma.catalogueTitle.findMany.mock.calls[0]![0];
    expect(request.where.AND[0]).toEqual(
      expect.objectContaining({
        publicationState: 'PUBLISHED',
        rightsEvidence: { some: expect.objectContaining({ reviewStatus: 'APPROVED' }) },
      }),
    );
    expect(result.items).toHaveLength(1);
    expect(result.items[0]).toMatchObject({
      id: movieA,
      playbackAvailable: true,
    });
    expect(result.nextCursor).toEqual(expect.any(String));
    expect(result.vibe).not.toHaveProperty('enabled');
    expect(result.vibe).not.toHaveProperty('createdAt');
  });

  it('applies the composite cursor deterministically without leaking another movie', async () => {
    const { service, prisma } = fixture();
    const first = await service.browseTitles(identity, vibeA, { limit: 1 });
    prisma.catalogueTitle.findMany.mockResolvedValue([movie(movieB, 2025)]);
    const cursor = Buffer.from(
      JSON.stringify({ releaseYear: 2026, id: movieA }),
      'utf8',
    ).toString('base64url');

    const second = await service.browseTitles(identity, vibeA, {
      limit: 20,
      cursor,
    });

    expect(first.items).toEqual([]);
    expect(second.items.map((item) => item.id)).toEqual([movieB]);
    expect(prisma.catalogueTitle.findMany).toHaveBeenLastCalledWith(
      expect.objectContaining({
        where: expect.objectContaining({
          AND: expect.arrayContaining([
            expect.objectContaining({
              OR: [
                { releaseYear: { lt: 2026 } },
                { releaseYear: 2026, id: { gt: movieA } },
              ],
            }),
          ]),
        }),
      }),
    );
  });

  it('rejects disabled or invalid vibes and malformed cursors safely', async () => {
    const { service, prisma } = fixture();
    prisma.moodVibe.findFirst.mockResolvedValueOnce(null);
    await expect(
      service.browseTitles(identity, vibeA, { limit: 20 }),
    ).rejects.toMatchObject({ code: 'MOOD_VIBE_NOT_AVAILABLE', status: 404 });

    await expect(
      service.browseTitles(identity, vibeA, {
        limit: 20,
        cursor: 'not-a-cursor',
      }),
    ).rejects.toMatchObject({ code: 'INVALID_MOOD_VIBE_CURSOR', status: 400 });
    expect(prisma.catalogueTitle.findMany).not.toHaveBeenCalled();
  });

  it('defaults viewer pagination to 20 and caps it at 50', async () => {
    const defaults = plainToInstance(BrowseMoodVibeTitlesDto, {});
    expect(defaults.limit).toBe(20);
    expect(await validate(defaults)).toHaveLength(0);

    const tooLarge = plainToInstance(BrowseMoodVibeTitlesDto, { limit: 51 });
    expect(await validate(tooLarge)).not.toHaveLength(0);
  });

  it('rejects non-admin vocabulary changes before touching Prisma', async () => {
    const { service, tx } = fixture();
    await expect(
      service.create(
        { ...admin, role: 'CONTENT_ADMIN' },
        { emoji: '🔥', label: 'Adrenaline' },
      ),
    ).rejects.toMatchObject({ code: 'FORBIDDEN', status: 403 });
    expect(tx.moodVibe.create).not.toHaveBeenCalled();
  });

  it('creates and audits a reusable vocabulary definition', async () => {
    const { service, tx, auditCreate } = fixture();
    await service.create(admin, {
      emoji: '🔥',
      label: 'Adrenaline',
      description: 'Fast and tense.',
    });
    expect(tx.moodVibe.create).toHaveBeenCalledWith(
      expect.objectContaining({
        data: expect.objectContaining({ displayOrder: 30 }),
      }),
    );
    expect(auditCreate).toHaveBeenCalledWith(
      expect.objectContaining({
        data: expect.objectContaining({
          action: 'MOOD_VIBE_CREATED',
          entityType: 'MOOD_VIBE',
        }),
      }),
    );
  });

  it('edits label, description, enablement, and order without deleting assignments', async () => {
    const { service, tx } = fixture();
    await service.update(admin, vibeA, {
      label: 'Stormy Night',
      description: '',
      enabled: false,
      displayOrder: 90,
    });
    expect(tx.moodVibe.update).toHaveBeenCalledWith(
      expect.objectContaining({
        where: { id: vibeA },
        data: expect.objectContaining({
          label: 'Stormy Night',
          description: null,
          enabled: false,
          displayOrder: 90,
        }),
      }),
    );
    expect(tx.titleMoodVibe.deleteMany).not.toHaveBeenCalled();
  });

  it('assigns multiple vibes with differential transactional writes', async () => {
    const { service, tx, executeRaw } = fixture();
    tx.moodVibe.count.mockResolvedValue(1);
    await service.replaceTitle(admin, titleId, [vibeA, vibeB]);
    expect(executeRaw).toHaveBeenCalledTimes(2);
    expect(tx.titleMoodVibe.deleteMany).not.toHaveBeenCalled();
    expect(tx.titleMoodVibe.createMany).toHaveBeenCalledWith({
      data: [{ titleId, vibeId: vibeB }],
      skipDuplicates: true,
    });
  });

  it('prevents duplicate assignments before starting a transaction', async () => {
    const { service, executeRaw } = fixture();
    await expect(
      service.replaceTitle(admin, titleId, [vibeA, vibeA]),
    ).rejects.toMatchObject({ code: 'MOOD_VIBE_DUPLICATE_ASSIGNMENT' });
    expect(executeRaw).not.toHaveBeenCalled();
  });

  it('rejects a disabled vibe only when it is a new assignment', async () => {
    const { service, tx } = fixture();
    tx.moodVibe.count.mockResolvedValue(0);
    await expect(
      service.replaceTitle(admin, titleId, [vibeA, vibeB]),
    ).rejects.toMatchObject({ code: 'MOOD_VIBE_UNAVAILABLE' });
    expect(tx.titleMoodVibe.createMany).not.toHaveBeenCalled();
    expect(tx.titleMoodVibe.deleteMany).not.toHaveBeenCalled();
  });

  it('retains an already-assigned disabled vibe without recreating it', async () => {
    const { service, tx } = fixture();
    await service.replaceTitle(admin, titleId, [vibeA]);
    expect(tx.moodVibe.count).not.toHaveBeenCalled();
    expect(tx.titleMoodVibe.createMany).not.toHaveBeenCalled();
    expect(tx.titleMoodVibe.deleteMany).not.toHaveBeenCalled();
  });

  it('removes stale title assignments and audits the replacement', async () => {
    const { service, tx, auditCreate } = fixture();
    await service.replaceTitle(admin, titleId, []);
    expect(tx.titleMoodVibe.deleteMany).toHaveBeenCalledWith({
      where: { titleId, vibeId: { in: [vibeA] } },
    });
    expect(auditCreate).toHaveBeenCalledWith(
      expect.objectContaining({
        data: expect.objectContaining({
          action: 'TITLE_MOOD_VIBES_REPLACED',
          entityType: 'CATALOGUE_TITLE',
        }),
      }),
    );
  });
});
