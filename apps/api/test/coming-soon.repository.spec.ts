import { describe, expect, it, vi } from 'vitest';

import { PrismaCatalogueRepository } from '../src/catalogue/infrastructure/prisma-catalogue.repository.js';

const now = new Date('2026-10-13T12:00:00.000Z');

function repositoryFixture() {
  const prisma = {
    viewingProfile: { findFirst: vi.fn().mockResolvedValue({ id: 'profile-1' }) },
    catalogueTitle: {
      findMany: vi.fn().mockResolvedValue([
        {
          id: '10000000-0000-4000-8000-000000000001',
          kind: 'SERIES',
          title: 'Signal at Dawn',
          slug: 'signal-at-dawn',
          synopsis: 'A future series.',
          releaseYear: 2027,
          maturityRating: 'PG',
          runtimeMinutes: null,
          posterRef: null,
          backdropRef: 'https://artwork.example/signal.jpg',
          playbackProvider: null,
          protectedPlaybackRef: null,
          mediaIngestionJobs: [],
          licenceName: null,
          attributionText: null,
          rightsSourceUrl: null,
          availableFrom: null,
          availableUntil: null,
          comingSoonReleaseAt: new Date('2026-10-28T00:00:00.000Z'),
          comingSoonMessage: 'Coming October 28',
          customArtwork: [],
          genres: [],
          comingSoonReminders: [{ profileId: 'profile-1' }],
        },
      ]),
      findFirst: vi.fn().mockResolvedValue({ id: 'title-1' }),
    },
    comingSoonReminder: {
      upsert: vi.fn(),
      deleteMany: vi.fn(),
    },
  };
  const repository = new PrismaCatalogueRepository(
    prisma as never,
    {} as never,
    {} as never,
  );
  return { repository, prisma };
}

describe('PrismaCatalogueRepository coming soon', () => {
  it('returns only enabled, unpublished, non-archived titles in release order', async () => {
    const { repository, prisma } = repositoryFixture();

    await expect(repository.comingSoon('firebase-viewer', now)).resolves.toEqual([
      expect.objectContaining({
        id: '10000000-0000-4000-8000-000000000001',
        kind: 'SERIES',
        artworkRef: 'https://artwork.example/signal.jpg',
        reminded: true,
      }),
    ]);
    expect(prisma.catalogueTitle.findMany).toHaveBeenCalledWith(
      expect.objectContaining({
        where: {
          comingSoonEnabled: true,
          publicationState: { notIn: ['PUBLISHED', 'ARCHIVED'] },
        },
        orderBy: [
          { comingSoonReleaseAt: { sort: 'asc', nulls: 'last' } },
          { title: 'asc' },
          { id: 'asc' },
        ],
      }),
    );
  });

  it('stores and removes reminders only for an eligible current title', async () => {
    const { repository, prisma } = repositoryFixture();

    await expect(
      repository.setComingSoonReminder('firebase-viewer', 'title-1', true),
    ).resolves.toBe(true);
    expect(prisma.comingSoonReminder.upsert).toHaveBeenCalledWith(
      expect.objectContaining({
        where: {
          profileId_titleId: { profileId: 'profile-1', titleId: 'title-1' },
        },
      }),
    );

    await expect(
      repository.setComingSoonReminder('firebase-viewer', 'title-1', false),
    ).resolves.toBe(true);
    expect(prisma.comingSoonReminder.deleteMany).toHaveBeenCalledWith({
      where: { profileId: 'profile-1', titleId: 'title-1' },
    });
  });
});
