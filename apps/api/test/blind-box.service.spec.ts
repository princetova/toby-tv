import 'reflect-metadata';
import { randomUUID } from 'node:crypto';

import { plainToInstance } from 'class-transformer';
import { validate } from 'class-validator';
import { describe, expect, it, vi } from 'vitest';

import type { FirebaseIdentity } from '../src/auth/domain/auth.models.js';
import { BlindBoxService } from '../src/blind-box/application/blind-box.service.js';
import { blindBoxMoodGenres } from '../src/blind-box/domain/blind-box.models.js';
import { BlindBoxPickDto } from '../src/blind-box/presentation/blind-box.dto.js';
import type { AppConfig } from '../src/config/app-config.js';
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
  it('centralizes moods against the existing catalogue genre vocabulary', () => {
    expect(blindBoxMoodGenres.FUNNY).toContain('comedy');
    expect(blindBoxMoodGenres.SCARY).toEqual(
      expect.arrayContaining(['horror', 'thriller']),
    );
    expect(blindBoxMoodGenres.ROMANTIC).toContain('romance');
    expect(blindBoxMoodGenres.INTENSE).toEqual(
      expect.arrayContaining(['action', 'crime']),
    );
    expect(blindBoxMoodGenres.MIND_BENDING).toEqual(
      expect.arrayContaining(['mystery', 'science-fiction']),
    );
    expect(blindBoxMoodGenres.SURPRISE).toEqual([]);
  });

  it('queries only visible, rights-valid, READY Mux movies for a mood', async () => {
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
          genres: { some: { genre: { slug: { in: ['comedy', 'comedies'] } } } },
        }),
      }),
    );
    const where = findMany.mock.calls[0]![0].where;
    expect(where.AND[0]).toMatchObject({ publicationState: 'PUBLISHED' });
    expect(where.AND[0].rightsEvidence).toBeDefined();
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
