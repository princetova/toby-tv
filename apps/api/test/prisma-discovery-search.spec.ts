import { describe, expect, it } from 'vitest';

import {
  catalogueSearchFilter,
  catalogueSearchTerms,
  collapseSeriesContinueWatching,
  profileEntryMovieOrder,
  profileEntryMovieVisibility,
} from '../src/discovery/infrastructure/prisma-discovery.repository.js';
import type { ContinueWatchingItem } from '../src/discovery/domain/discovery.models.js';

describe('Prisma discovery search matching', () => {
  it('normalizes spaces, hyphens, and underscores into stable title terms', () => {
    expect(catalogueSearchTerms('  John_Wick - Chapter 4  ')).toEqual([
      'John',
      'Wick',
      'Chapter',
      '4',
    ]);
    expect(catalogueSearchTerms('John wick')).toEqual(['John', 'wick']);
    expect(catalogueSearchTerms('john wick')).toEqual(['john', 'wick']);
    expect(catalogueSearchTerms('John_Wick')).toEqual(['John', 'Wick']);
    expect(catalogueSearchTerms('john-wick')).toEqual(['john', 'wick']);
    expect(catalogueSearchTerms('John')).toEqual(['John']);
    expect(catalogueSearchTerms('wick')).toEqual(['wick']);
  });

  it('requires every query term while allowing title or genre matches', () => {
    const filter = catalogueSearchFilter('John wick');
    const clauses = filter.AND as Array<{ OR: unknown[] }>;

    expect(clauses).toHaveLength(2);
    expect(clauses[0]?.OR).toContainEqual({
      title: { contains: 'John', mode: 'insensitive' },
    });
    expect(clauses[1]?.OR).toContainEqual({
      title: { contains: 'wick', mode: 'insensitive' },
    });
    expect(clauses[0]?.OR).toHaveLength(2);
  });

  it('keeps the newest episode as one Series Continue Watching target', () => {
    const title = {
      id: '20000000-0000-4000-8000-000000000001',
      kind: 'SERIES' as const,
      title: 'The Crown',
      slug: 'the-crown',
      synopsis: '',
      releaseYear: 2026,
      maturityRating: 'PG',
      runtimeMinutes: null,
      posterRef: null,
      backdropRef: null,
      artworkExpiresAt: null,
      posterArtworkExpiresAt: null,
      backdropArtworkExpiresAt: null,
      playbackAvailable: true,
      licenceName: null,
      attributionText: null,
      rightsSourceUrl: null,
      availableFrom: null,
      availableUntil: null,
      genres: [],
    };
    const item = (id: string, episodeId: string, watchedAt: string): ContinueWatchingItem => ({
      id,
      title,
      episode: {
        id: episodeId,
        seasonNumber: 1,
        episodeNumber: episodeId === 'episode-2' ? 2 : 1,
        title: episodeId === 'episode-2' ? 'Hyde Park Corner' : 'Wolferton Splash',
        synopsis: '',
        runtimeMinutes: 50,
        artworkRef: null,
        artworkExpiresAt: null,
        isAvailable: true,
        playbackAvailable: true,
        availableFrom: null,
        availableUntil: null,
      },
      positionSeconds: 60,
      durationSeconds: 100,
      completed: false,
      lastWatchedAt: new Date(watchedAt),
    });

    expect(
      collapseSeriesContinueWatching([
        item('progress-2', 'episode-2', '2026-10-17T12:00:00.000Z'),
        item('progress-1', 'episode-1', '2026-10-17T11:00:00.000Z'),
      ]).map((progress) => progress.episode?.id),
    ).toEqual(['episode-2']);
  });
});

describe('Profile Entry movie query', () => {
  it('is restricted to viewer-visible movies with poster artwork and uses deterministic newest publication ordering', () => {
    const now = new Date('2026-10-21T10:00:00.000Z');
    expect(profileEntryMovieVisibility(now)).toMatchObject({
      kind: 'MOVIE',
      AND: [
        {
          publicationState: 'PUBLISHED',
          rightsEvidence: {
            some: {
              reviewStatus: 'APPROVED',
              validFrom: { lte: now },
            },
          },
        },
        {
          OR: [
            { posterRef: { not: '' } },
            {
              customArtwork: {
                some: { type: 'POSTER', publicRef: { not: '' } },
              },
            },
          ],
        },
      ],
    });
    expect(profileEntryMovieOrder).toEqual([
      { publishedAt: 'desc' },
      { createdAt: 'desc' },
      { id: 'desc' },
    ]);
  });
});
