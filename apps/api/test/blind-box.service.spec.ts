import 'reflect-metadata';
import { randomUUID } from 'node:crypto';

import { plainToInstance } from 'class-transformer';
import { validate } from 'class-validator';
import { describe, expect, it, vi } from 'vitest';

import type { FirebaseIdentity } from '../src/auth/domain/auth.models.js';
import { BlindBoxService } from '../src/blind-box/application/blind-box.service.js';
import { blindBoxMoodVibeIds } from '../src/blind-box/domain/blind-box.models.js';
import { BlindBoxPickDto } from '../src/blind-box/presentation/blind-box.dto.js';
import type { AppConfig } from '../src/config/app-config.js';
import { seededMoodVibeIds } from '../src/mood-vibes/domain/seeded-mood-vibe-identities.js';
import type { MuxPlaybackSigner } from '../src/playback/domain/playback.ports.js';
import type { PrismaService } from '../src/prisma/prisma.service.js';

const profileId = randomUUID();
const identity: FirebaseIdentity = {
  uid: 'blind-box-viewer',
  email: 'viewer@example.test',
  emailVerified: true,
};

function candidate(
  title = 'Candidate',
  options: { completed?: boolean; playable?: boolean; genres?: string[] } = {},
) {
  const protectedRef = `playback-${title}`;
  return {
    id: randomUUID(),
    kind: 'MOVIE',
    title,
    slug: title.toLowerCase(),
    synopsis: 'A safe synopsis.',
    releaseYear: 2026,
    maturityRating: 'PG',
    runtimeMinutes: 100,
    posterRef: null,
    backdropRef: null,
    playbackProvider: 'MUX',
    protectedPlaybackRef: protectedRef,
    licenceName: null,
    attributionText: null,
    rightsSourceUrl: null,
    availableFrom: null,
    availableUntil: null,
    customArtwork: [],
    genres: (options.genres ?? ['comedy']).map((slug) => ({
      genre: { name: slug, slug },
    })),
    mediaIngestionJobs: [
      {
        protectedPlaybackRef: options.playable === false ? 'other' : protectedRef,
      },
    ],
    watchProgress: options.completed == null
        ? []
        : [{ completed: options.completed }],
  };
}

function fixture(rows: ReturnType<typeof candidate>[], recentTitleIds: string[] = []) {
  const findMany = vi
    .fn()
    .mockResolvedValueOnce(rows)
    .mockResolvedValueOnce([]);
  const historyFindMany = vi
    .fn()
    .mockResolvedValueOnce(recentTitleIds.map((titleId) => ({ titleId })))
    .mockResolvedValueOnce([{ id: randomUUID() }]);
  const tx = {
    $executeRaw: vi.fn().mockResolvedValue(1),
    catalogueTitle: { findMany },
    blindBoxPick: {
      findMany: historyFindMany,
      create: vi.fn().mockResolvedValue({}),
      deleteMany: vi.fn().mockResolvedValue({ count: 0 }),
    },
  };
  const prisma = {
    viewingProfile: { findFirst: vi.fn().mockResolvedValue({ id: profileId }) },
    $transaction: vi.fn(async (callback: (client: typeof tx) => unknown) =>
      callback(tx),
    ),
  };
  const signer = {
    createArtwork: vi.fn(),
  } as unknown as MuxPlaybackSigner;
  const config = {
    mux: { artworkTokenTtlSeconds: 300 },
  } as AppConfig;
  return {
    service: new BlindBoxService(
      prisma as unknown as PrismaService,
      signer,
      config,
    ),
    prisma,
    tx,
    findMany,
  };
}

describe('BlindBoxService', () => {
  it('centralizes Blind Box moods against stable seeded MoodVibe IDs', () => {
    expect(blindBoxMoodVibeIds).toEqual({
      CHILL: [
        seededMoodVibeIds.comfortWatch,
        seededMoodVibeIds.easyWatch,
        seededMoodVibeIds.rainyNight,
      ],
      FUNNY: [seededMoodVibeIds.needALaugh],
      SCARY: [seededMoodVibeIds.keepMeAwake],
      MIND_BENDING: [
        seededMoodVibeIds.mindBending,
        seededMoodVibeIds.weirdAndUnpredictable,
      ],
      ROMANTIC: [seededMoodVibeIds.dateNight],
      INTENSE: [seededMoodVibeIds.adrenaline],
      SURPRISE: [],
    });
  });

  it('queries only visible, rights-valid, READY Mux movies assigned to an enabled mapped vibe', async () => {
    const row = candidate('Funny Pick');
    const { service, findMany } = fixture([row]);
    await service.pick(identity, 'FUNNY');
    expect(findMany).toHaveBeenCalledWith(
      expect.objectContaining({
        take: 64,
        where: expect.objectContaining({
          kind: 'MOVIE',
          playbackProvider: 'MUX',
          mediaIngestionJobs: { some: expect.objectContaining({ state: 'READY' }) },
          moodVibes: {
            some: {
              vibeId: { in: [seededMoodVibeIds.needALaugh] },
              vibe: { enabled: true },
            },
          },
        }),
      }),
    );
    const where = findMany.mock.calls[0]![0].where;
    expect(where.AND[0]).toMatchObject({ publicationState: 'PUBLISHED' });
    expect(where.AND[0].rightsEvidence).toBeDefined();
  });

  it('does not use genre as a fallback for a comedy without the Funny vibe', async () => {
    const { service, tx, findMany } = fixture([]);
    const result = await service.pick(identity, 'FUNNY');
    expect(result.item).toBeNull();
    expect(findMany.mock.calls[0]![0].where).not.toHaveProperty('genres');
    expect(tx.blindBoxPick.create).not.toHaveBeenCalled();
  });

  it.each([
    ['INTENSE', [seededMoodVibeIds.adrenaline]],
    [
      'CHILL',
      [
        seededMoodVibeIds.comfortWatch,
        seededMoodVibeIds.easyWatch,
        seededMoodVibeIds.rainyNight,
      ],
    ],
    [
      'MIND_BENDING',
      [
        seededMoodVibeIds.mindBending,
        seededMoodVibeIds.weirdAndUnpredictable,
      ],
    ],
  ] as const)('maps %s to any configured enabled vibe', async (mood, ids) => {
    const { service, findMany } = fixture([candidate(`${mood} Pick`)]);
    await service.pick(identity, mood);
    expect(findMany.mock.calls[0]![0].where.moodVibes).toEqual({
      some: { vibeId: { in: [...ids] }, vibe: { enabled: true } },
    });
  });

  it('returns empty when mapped vibes are disabled or assignments are removed', async () => {
    const { service, tx, findMany } = fixture([]);
    const result = await service.pick(identity, 'SCARY');
    expect(findMany.mock.calls[0]![0].where.moodVibes).toEqual({
      some: {
        vibeId: { in: [seededMoodVibeIds.keepMeAwake] },
        vibe: { enabled: true },
      },
    });
    expect(result.item).toBeNull();
    expect(tx.blindBoxPick.create).not.toHaveBeenCalled();
  });

  it('keeps Surprise unrestricted by MoodVibe assignment', async () => {
    const { service, findMany } = fixture([candidate('Surprise Pick')]);
    const result = await service.pick(identity, 'SURPRISE');
    expect(findMany.mock.calls[0]![0].where).not.toHaveProperty('moodVibes');
    expect(result.item?.title).toBe('Surprise Pick');
  });

  it('uses stable IDs rather than editable labels and performs no per-title vibe query', async () => {
    const { service, tx, findMany } = fixture([candidate('Renamed Vibe Pick')]);
    await service.pick(identity, 'INTENSE');
    const serializedWhere = JSON.stringify(findMany.mock.calls[0]![0].where);
    expect(serializedWhere).toContain(seededMoodVibeIds.adrenaline);
    expect(serializedWhere).not.toContain('Adrenaline');
    expect(tx).not.toHaveProperty('moodVibe');
    expect(findMany).toHaveBeenCalledTimes(2);
  });

  it('excludes a title whose READY ingestion does not match its playback ref', async () => {
    const { service, tx } = fixture([
      candidate('Stale Asset', { playable: false }),
    ]);
    const result = await service.pick(identity, 'SURPRISE');
    expect(result.item).toBeNull();
    expect(tx.blindBoxPick.create).not.toHaveBeenCalled();
  });

  it('avoids recent picks when another unfinished candidate exists', async () => {
    const recent = candidate('Recent');
    const fresh = candidate('Fresh');
    const { service, tx } = fixture([recent, fresh], [recent.id]);
    const result = await service.pick(identity, 'SURPRISE');
    expect(result.item?.id).toBe(fresh.id);
    expect(tx.blindBoxPick.create).toHaveBeenCalledWith({
      data: { profileId, titleId: fresh.id, mood: 'SURPRISE' },
    });
  });

  it('falls back to a recent candidate when the matching pool is small', async () => {
    const only = candidate('Only Pick');
    const { service } = fixture([only], [only.id]);
    await expect(service.pick(identity, 'CHILL')).resolves.toMatchObject({
      item: { id: only.id },
    });
  });

  it('deprioritizes substantially completed progress', async () => {
    const completed = candidate('Completed', { completed: true });
    const unfinished = candidate('Unfinished', { completed: false });
    const { service } = fixture([completed, unfinished]);
    const result = await service.pick(identity, 'SURPRISE');
    expect(result.item?.id).toBe(unfinished.id);
  });

  it('keeps recent history profile scoped, bounded, and pruned', async () => {
    const { service, tx } = fixture([candidate()]);
    await service.pick(identity, 'SURPRISE');
    expect(tx.blindBoxPick.findMany).toHaveBeenNthCalledWith(
      1,
      expect.objectContaining({ where: { profileId }, take: 10 }),
    );
    expect(tx.blindBoxPick.deleteMany).toHaveBeenCalledWith({
      where: expect.objectContaining({ profileId }),
    });
    expect(tx.$executeRaw).toHaveBeenCalledOnce();
  });

  it('returns safe reveal metadata without profile, Mux, or ingestion IDs', async () => {
    const { service } = fixture([candidate('Safe Pick')]);
    const result = await service.pick(identity, 'SURPRISE');
    expect(result.item).toMatchObject({ title: 'Safe Pick', playbackAvailable: true });
    const serialized = JSON.stringify(result);
    expect(serialized).not.toContain(profileId);
    expect(serialized).not.toContain('protectedPlaybackRef');
    expect(serialized).not.toContain('mediaIngestionJobs');
    expect(serialized).not.toContain('firebase');
  });

  it('rejects an invalid mood at the DTO boundary', async () => {
    const dto = plainToInstance(BlindBoxPickDto, { mood: 'SAD' });
    expect(await validate(dto)).toHaveLength(1);
  });
});
