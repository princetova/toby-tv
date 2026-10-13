import { describe, expect, it } from 'vitest';

import type { FirebaseIdentity } from '../src/auth/domain/auth.models.js';
import { CatalogueService } from '../src/catalogue/application/catalogue.service.js';
import {
  isVisibleAt,
  resolvePlaybackAvailability,
  type CatalogueBrowseInput,
  type CatalogueEpisodeSummary,
  type CatalogueSeasonSummary,
  type CatalogueSummary,
  type ComingSoonTitle,
  type PublicationWindow,
} from '../src/catalogue/domain/catalogue.models.js';
import type { CatalogueRepository } from '../src/catalogue/domain/catalogue.ports.js';

type FixtureTitle = CatalogueSummary & PublicationWindow;

const viewerA: FirebaseIdentity = {
  uid: 'viewer-a',
  email: 'a@example.com',
  emailVerified: true,
};
const viewerB: FirebaseIdentity = {
  uid: 'viewer-b',
  email: 'b@example.com',
  emailVerified: true,
};

const availableFrom = new Date('2020-01-01T00:00:00.000Z');
const availableUntil = new Date('2100-01-01T00:00:00.000Z');

function title(
  id: string,
  kind: 'MOVIE' | 'SERIES',
  name: string,
  releaseYear: number,
  genres: readonly string[],
  window: Partial<PublicationWindow> = {},
): FixtureTitle {
  return {
    id,
    kind,
    title: name,
    slug: name.toLowerCase().replaceAll(' ', '-'),
    synopsis: `A fictional development story called ${name}.`,
    releaseYear,
    maturityRating: 'PG',
    runtimeMinutes: kind === 'MOVIE' ? 98 : null,
    posterRef: null,
    backdropRef: null,
    artworkExpiresAt: null,
    posterArtworkExpiresAt: null,
    backdropArtworkExpiresAt: null,
    playbackAvailable: false,
    licenceName: null,
    attributionText: null,
    rightsSourceUrl: null,
    genres: genres.map((genre) => ({
      name: genre,
      slug: genre.toLowerCase(),
    })),
    publicationState: window.publicationState ?? 'PUBLISHED',
    availableFrom: window.availableFrom ?? availableFrom,
    availableUntil: window.availableUntil ?? availableUntil,
  };
}

class MemoryCatalogueRepository implements CatalogueRepository {
  constructor(
    readonly titles: readonly FixtureTitle[],
    readonly seasons: readonly CatalogueSeasonSummary[] = [],
    readonly episodes: readonly CatalogueEpisodeSummary[] = [],
    readonly upcoming: readonly ComingSoonTitle[] = [],
  ) {}

  async browse(input: CatalogueBrowseInput) {
    const visible = this.titles
      .filter((item) => isVisibleAt(item, input.now))
      .filter((item) => !input.kind || item.kind === input.kind)
      .filter(
        (item) =>
          !input.genre || item.genres.some((genre) => genre.slug === input.genre),
      )
      .filter(
        (item) =>
          !input.after ||
          item.releaseYear < input.after.releaseYear ||
          (item.releaseYear === input.after.releaseYear &&
            item.id > input.after.id),
      )
      .sort(
        (left, right) =>
          right.releaseYear - left.releaseYear || left.id.localeCompare(right.id),
      );
    const genres = new Map<string, string>();
    for (const item of this.titles.filter(
      (candidate) =>
        isVisibleAt(candidate, input.now) &&
        (!input.kind || candidate.kind === input.kind),
    )) {
      for (const genre of item.genres) genres.set(genre.slug, genre.name);
    }
    return {
      items: visible.slice(0, input.limit),
      genres: [...genres.entries()]
        .map(([slug, name]) => ({ slug, name }))
        .sort((left, right) => left.name.localeCompare(right.name)),
      hasMore: visible.length > input.limit,
    };
  }

  async findMovie(slug: string, now: Date) {
    return (
      this.titles.find(
        (item) => item.kind === 'MOVIE' && item.slug === slug && isVisibleAt(item, now),
      ) ?? null
    );
  }

  async findSeries(slug: string, now: Date) {
    return (
      this.titles.find(
        (item) => item.kind === 'SERIES' && item.slug === slug && isVisibleAt(item, now),
      ) ?? null
    );
  }

  async findSeasons(seriesSlug: string, now: Date) {
    if (!(await this.findSeries(seriesSlug, now))) return null;
    return [...this.seasons].sort(
      (left, right) => left.seasonNumber - right.seasonNumber,
    );
  }

  async findEpisodes(seriesSlug: string, seasonNumber: number, now: Date) {
    if (!(await this.findSeries(seriesSlug, now))) return null;
    const matching = this.episodes.filter(
      (episode) => episode.seasonNumber === seasonNumber,
    );
    if (!this.seasons.some((season) => season.seasonNumber === seasonNumber)) {
      return null;
    }
    return [...matching].sort(
      (left, right) => left.episodeNumber - right.episodeNumber,
    );
  }

  async findEpisode(
    seriesSlug: string,
    seasonNumber: number,
    episodeNumber: number,
    now: Date,
  ) {
    const episodes = await this.findEpisodes(seriesSlug, seasonNumber, now);
    return episodes?.find((item) => item.episodeNumber === episodeNumber) ?? null;
  }

  async comingSoon(
    _firebaseUid: string,
    _now: Date,
  ): Promise<readonly ComingSoonTitle[]> {
    return this.upcoming;
  }

  async setComingSoonReminder(
    _firebaseUid: string,
    _titleId: string,
    _enabled: boolean,
  ): Promise<boolean> {
    return true;
  }
}

const series = title(
  '10000000-0000-4000-8000-000000000001',
  'SERIES',
  'Atlas Station',
  2026,
  ['Drama'],
);
const movie = title(
  '20000000-0000-4000-8000-000000000001',
  'MOVIE',
  'Lumen Drift',
  2025,
  ['Science Fiction'],
);
const seasons: CatalogueSeasonSummary[] = [2, 1].map((seasonNumber) => ({
  id: `30000000-0000-4000-8000-00000000000${seasonNumber}`,
  seasonNumber,
  title: `Season ${seasonNumber}`,
  synopsis: null,
  posterRef: null,
  episodeCount: 2,
  availableFrom,
  availableUntil,
}));
const episodes: CatalogueEpisodeSummary[] = [2, 1].map((episodeNumber) => ({
  id: `40000000-0000-4000-8000-00000000000${episodeNumber}`,
  seasonNumber: 1,
  episodeNumber,
  title: `Episode ${episodeNumber}`,
  synopsis: 'Fictional episode synopsis.',
  runtimeMinutes: 44,
  artworkRef: null,
  artworkExpiresAt: null,
  isAvailable: true,
  availableFrom,
  availableUntil,
}));

describe('catalogue publication and availability', () => {
  const now = new Date('2026-08-07T12:00:00.000Z');

  it('allows only published content inside its availability window', () => {
    expect(
      isVisibleAt(
        { publicationState: 'PUBLISHED', availableFrom, availableUntil },
        now,
      ),
    ).toBe(true);
    expect(
      isVisibleAt(
        { publicationState: 'DRAFT', availableFrom, availableUntil },
        now,
      ),
    ).toBe(false);
    expect(
      isVisibleAt(
        {
          publicationState: 'PUBLISHED',
          availableFrom: new Date('2027-01-01T00:00:00.000Z'),
          availableUntil: null,
        },
        now,
      ),
    ).toBe(false);
    expect(
      isVisibleAt(
        {
          publicationState: 'PUBLISHED',
          availableFrom: null,
          availableUntil: new Date('2026-01-01T00:00:00.000Z'),
        },
        now,
      ),
    ).toBe(false);
  });
});

describe('catalogue playback resolution', () => {
  it('exposes availability without a permanent playback ID or URL', () => {
    expect(resolvePlaybackAvailability('MUX', 'protected-playback-id')).toBe(
      true,
    );
    expect(resolvePlaybackAvailability(null, null)).toBe(false);
  });
});

describe('CatalogueService viewer reads', () => {
  it('filters movies, series and genres without viewer ownership coupling', async () => {
    const repository = new MemoryCatalogueRepository([series, movie]);
    const service = new CatalogueService(repository);

    await expect(
      service.browse(viewerA, { type: 'movie', limit: 20 }),
    ).resolves.toMatchObject({ items: [{ slug: 'lumen-drift' }] });
    await expect(
      service.browse(viewerB, { type: 'series', genre: 'drama', limit: 20 }),
    ).resolves.toMatchObject({ items: [{ slug: 'atlas-station' }] });
  });

  it('uses a stable cursor without duplicates', async () => {
    const secondSeries = title(
      '10000000-0000-4000-8000-000000000002',
      'SERIES',
      'Echo Garden',
      2026,
      ['Drama'],
    );
    const service = new CatalogueService(
      new MemoryCatalogueRepository([secondSeries, series, movie]),
    );
    const first = await service.browse(viewerA, { limit: 1 });
    const second = await service.browse(viewerA, {
      limit: 1,
      cursor: first.nextCursor!,
    });
    expect(first.items[0]!.id).not.toBe(second.items[0]!.id);
    expect(first.nextCursor).toBeTypeOf('string');
  });

  it('preserves season and episode ordering', async () => {
    const service = new CatalogueService(
      new MemoryCatalogueRepository([series], seasons, episodes),
    );
    await expect(service.seasons(viewerA, series.slug)).resolves.toMatchObject({
      items: [{ seasonNumber: 1 }, { seasonNumber: 2 }],
    });
    await expect(
      service.episodes(viewerA, series.slug, 1),
    ).resolves.toMatchObject({
      items: [{ episodeNumber: 1 }, { episodeNumber: 2 }],
    });
  });

  it('returns playback availability and rights metadata without a stream URL', async () => {
    const playableMovie: FixtureTitle = {
      ...movie,
      title: 'Big Buck Bunny',
      slug: 'big-buck-bunny',
      playbackAvailable: true,
      licenceName: 'Creative Commons Attribution 3.0',
      attributionText: 'Licensed under CC BY 3.0',
      rightsSourceUrl: 'https://www.bigbuckbunny.org/',
    };
    const service = new CatalogueService(
      new MemoryCatalogueRepository([playableMovie]),
    );

    await expect(service.movie(viewerA, playableMovie.slug)).resolves.toMatchObject({
      playbackAvailable: true,
      licenceName: 'Creative Commons Attribution 3.0',
      rightsSourceUrl: 'https://www.bigbuckbunny.org/',
    });
    const result = await service.movie(viewerA, playableMovie.slug);
    expect(JSON.stringify(result)).not.toContain('stream.mux.com');
    expect(JSON.stringify(result)).not.toContain('playbackId');
  });

  it('rejects malformed cursors and unavailable details', async () => {
    const service = new CatalogueService(new MemoryCatalogueRepository([movie]));
    await expect(
      service.browse(viewerA, { limit: 20, cursor: 'not-a-cursor' }),
    ).rejects.toMatchObject({ status: 400 });
    await expect(service.series(viewerA, 'missing')).rejects.toMatchObject({
      status: 404,
    });
  });

  it('returns configured upcoming movies and series without normal playback visibility', async () => {
    const upcoming: ComingSoonTitle[] = [
      {
        id: series.id,
        kind: 'SERIES',
        title: series.title,
        slug: series.slug,
        synopsis: series.synopsis,
        releaseAt: new Date('2026-10-28T00:00:00.000Z'),
        releaseMessage: 'Coming October 28',
        artworkRef: null,
        artworkExpiresAt: null,
        reminded: true,
      },
      {
        id: movie.id,
        kind: 'MOVIE',
        title: movie.title,
        slug: movie.slug,
        synopsis: movie.synopsis,
        releaseAt: null,
        releaseMessage: 'Date to be announced',
        artworkRef: null,
        artworkExpiresAt: null,
        reminded: false,
      },
    ];
    const service = new CatalogueService(
      new MemoryCatalogueRepository([series, movie], [], [], upcoming),
    );

    await expect(service.comingSoon(viewerA)).resolves.toEqual({
      items: upcoming,
    });
  });
});
