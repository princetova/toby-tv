import { describe, expect, it } from 'vitest';

import type { FirebaseIdentity } from '../src/auth/domain/auth.models.js';
import type { CatalogueSummary } from '../src/catalogue/domain/catalogue.models.js';
import { DiscoveryService } from '../src/discovery/application/discovery.service.js';
import type {
  AddMyListInput,
  ContinueWatchingItem,
  DiscoveryPage,
  HomeDiscovery,
  ListInput,
  MyListItem,
  ProfileEntryMovie,
  SaveProgressInput,
  SearchInput,
} from '../src/discovery/domain/discovery.models.js';
import type { DiscoveryRepository } from '../src/discovery/domain/discovery.ports.js';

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

const movie = title(
  '10000000-0000-4000-8000-000000000001',
  'Big Buck Bunny',
  'MOVIE',
  ['animation'],
);
const series = title(
  '20000000-0000-4000-8000-000000000001',
  'Atlas Station',
  'SERIES',
  ['drama'],
);
const unavailable = title(
  '30000000-0000-4000-8000-000000000001',
  'Future Signal',
  'MOVIE',
  ['drama'],
);

function title(
  id: string,
  name: string,
  kind: 'MOVIE' | 'SERIES',
  genres: readonly string[],
): CatalogueSummary {
  return {
    id,
    kind,
    title: name,
    slug: name.toLowerCase().replaceAll(' ', '-'),
    synopsis: `${name} synopsis.`,
    releaseYear: 2026,
    maturityRating: 'PG',
    runtimeMinutes: kind === 'MOVIE' ? 10 : null,
    posterRef: null,
    backdropRef: null,
    artworkExpiresAt: null,
    posterArtworkExpiresAt: null,
    backdropArtworkExpiresAt: null,
    playbackAvailable: false,
    licenceName: null,
    attributionText: null,
    rightsSourceUrl: null,
    availableFrom: null,
    availableUntil: null,
    genres: genres.map((slug) => ({ name: slug, slug })),
  };
}

class MemoryDiscoveryRepository implements DiscoveryRepository {
  constructor(readonly titles = [movie, series], readonly available = new Set(titles.map((item) => item.id))) {}

  private sequence = 0;
  private readonly saved = new Map<string, MyListItem[]>();
  private readonly progress = new Map<string, ContinueWatchingItem[]>();

  async home(firebaseUid: string): Promise<HomeDiscovery> {
    return {
      featured: this.titles[0] ?? null,
      continueWatching: (this.progress.get(firebaseUid) ?? []).filter(
        (item) => !item.completed && item.positionSeconds > 30,
      ),
      rails: [],
    };
  }

  async profileEntryMovies(): Promise<readonly ProfileEntryMovie[]> {
    return this.titles
      .filter(
        (item) =>
          this.available.has(item.id) &&
          item.kind === 'MOVIE' &&
          item.posterRef !== null,
      )
      .slice(0, 3)
      .map((item) => ({ ...item, publishedAt: new Date('2026-10-01T00:00:00.000Z') }));
  }

  async search(input: SearchInput): Promise<DiscoveryPage<CatalogueSummary>> {
    const items = this.titles
      .filter((item) => this.available.has(item.id))
      .filter((item) => item.title.toLowerCase().includes(input.query.toLowerCase()))
      .filter((item) => !input.kind || item.kind === input.kind)
      .filter(
        (item) =>
          !input.genre || item.genres.some((genre) => genre.slug === input.genre),
      )
      .sort((left, right) => left.title.localeCompare(right.title) || left.id.localeCompare(right.id))
      .filter(
        (item) =>
          !input.after ||
          item.title > input.after.title ||
          (item.title === input.after.title && item.id > input.after.id),
      );
    return {
      items: items.slice(0, input.limit),
      hasMore: items.length > input.limit,
    };
  }

  async listMyList(input: ListInput): Promise<DiscoveryPage<MyListItem>> {
    const items = [...(this.saved.get(input.firebaseUid) ?? [])]
      .filter((item) => this.available.has(item.title.id))
      .sort((left, right) => right.addedAt.valueOf() - left.addedAt.valueOf());
    return { items: items.slice(0, input.limit), hasMore: items.length > input.limit };
  }

  async addMyList(input: AddMyListInput): Promise<MyListItem | null> {
    const found = this.titles.find((item) => item.id === input.titleId);
    if (!found || !this.available.has(input.titleId)) return null;
    const items = this.saved.get(input.firebaseUid) ?? [];
    const existing = items.find((item) => item.title.id === input.titleId);
    if (existing) return existing;
    const created: MyListItem = {
      id: `40000000-0000-4000-8000-${String(++this.sequence).padStart(12, '0')}`,
      addedAt: new Date(Date.UTC(2026, 7, 9, 0, this.sequence)),
      title: found,
    };
    this.saved.set(input.firebaseUid, [...items, created]);
    return created;
  }

  async removeMyList(firebaseUid: string, titleId: string): Promise<boolean> {
    const items = this.saved.get(firebaseUid) ?? [];
    const next = items.filter((item) => item.title.id !== titleId);
    this.saved.set(firebaseUid, next);
    return next.length !== items.length;
  }

  async isInMyList(firebaseUid: string, titleId: string): Promise<boolean> {
    return (
      this.available.has(titleId) &&
      (this.saved.get(firebaseUid) ?? []).some((item) => item.title.id === titleId)
    );
  }

  async listContinueWatching(
    input: ListInput,
  ): Promise<DiscoveryPage<ContinueWatchingItem>> {
    const items = [...(this.progress.get(input.firebaseUid) ?? [])]
      .filter((item) => !item.completed && item.positionSeconds > 30)
      .sort(
        (left, right) =>
          right.lastWatchedAt.valueOf() - left.lastWatchedAt.valueOf(),
      );
    return { items: items.slice(0, input.limit), hasMore: items.length > input.limit };
  }

  async findProgress(
    firebaseUid: string,
    titleId: string,
    episodeId: string | null,
  ): Promise<ContinueWatchingItem | null> {
    return (
      (this.progress.get(firebaseUid) ?? []).find(
        (item) =>
          item.title.id === titleId &&
          (item.episode?.id ?? null) === episodeId,
      ) ?? null
    );
  }

  async saveProgress(
    input: SaveProgressInput,
  ): Promise<ContinueWatchingItem | null> {
    const found = this.titles.find((item) => item.id === input.titleId);
    if (!found || !this.available.has(input.titleId)) return null;
    const items = this.progress.get(input.firebaseUid) ?? [];
    const existing = items.find((item) => item.title.id === input.titleId);
    const revision = ++this.sequence;
    const item: ContinueWatchingItem = {
      id:
        existing?.id ??
        `50000000-0000-4000-8000-${String(revision).padStart(12, '0')}`,
      title: found,
      episode: null,
      positionSeconds: input.positionSeconds,
      durationSeconds: input.durationSeconds,
      completed: input.completed,
      lastWatchedAt: new Date(input.watchedAt.valueOf() + revision),
    };
    this.progress.set(input.firebaseUid, [
      ...items.filter((candidate) => candidate.id !== item.id),
      item,
    ]);
    return item;
  }

  async removeProgress(firebaseUid: string, progressId: string): Promise<boolean> {
    const items = this.progress.get(firebaseUid) ?? [];
    const next = items.filter((item) => item.id !== progressId);
    this.progress.set(firebaseUid, next);
    return next.length !== items.length;
  }
}

describe('DiscoveryService profile isolation and My List', () => {
  it('prevents duplicates and isolates add/remove state by account profile', async () => {
    const repository = new MemoryDiscoveryRepository();
    const service = new DiscoveryService(repository);

    await service.addMyList(viewerA, movie.id);
    await service.addMyList(viewerA, movie.id);
    expect((await service.myList(viewerA, { limit: 20 })).items).toHaveLength(1);
    expect((await service.myList(viewerB, { limit: 20 })).items).toHaveLength(0);
    expect(await service.myListStatus(viewerA, movie.id)).toEqual({ isInMyList: true });

    await service.removeMyList(viewerB, movie.id);
    expect(await service.myListStatus(viewerA, movie.id)).toEqual({ isInMyList: true });
    await service.removeMyList(viewerA, movie.id);
    expect(await service.myListStatus(viewerA, movie.id)).toEqual({ isInMyList: false });
  });

  it('fails closed for unknown or unavailable catalogue content', async () => {
    const service = new DiscoveryService(
      new MemoryDiscoveryRepository([movie, unavailable], new Set([movie.id])),
    );
    await expect(service.addMyList(viewerA, unavailable.id)).rejects.toMatchObject({
      status: 404,
      code: 'CONTENT_NOT_AVAILABLE',
    });
  });
});

describe('DiscoveryService viewing progress', () => {
  it('clamps positions and marks content complete at ninety percent', async () => {
    const repository = new MemoryDiscoveryRepository();
    const service = new DiscoveryService(repository);

    await expect(
      service.recordProgress(viewerA, movie.id, {
        positionSeconds: -100,
        durationSeconds: 100,
      }),
    ).resolves.toMatchObject({ positionSeconds: 0, completed: false });
    await expect(
      service.recordProgress(viewerA, movie.id, {
        positionSeconds: 90,
        durationSeconds: 100,
      }),
    ).resolves.toMatchObject({ positionSeconds: 90, completed: true });
    await expect(
      service.recordProgress(viewerA, movie.id, {
        positionSeconds: 150,
        durationSeconds: 100,
      }),
    ).resolves.toMatchObject({ positionSeconds: 100, completed: true });
  });

  it('orders meaningful unfinished progress by most recently watched', async () => {
    const repository = new MemoryDiscoveryRepository();
    const service = new DiscoveryService(repository);
    await service.recordProgress(viewerA, movie.id, {
      positionSeconds: 30,
      durationSeconds: 100,
    });
    expect(
      (await service.continueWatching(viewerA, { limit: 20 })).items,
    ).toEqual([]);

    await service.recordProgress(viewerA, movie.id, {
      positionSeconds: 40,
      durationSeconds: 100,
    });
    await service.recordProgress(viewerA, series.id, {
      positionSeconds: 50,
      durationSeconds: 100,
    });
    await service.recordProgress(viewerA, movie.id, {
      positionSeconds: 60,
      durationSeconds: 100,
    });

    const page = await service.continueWatching(viewerA, { limit: 20 });
    expect(page.items.map((item) => item.title.id)).toEqual([movie.id, series.id]);
    expect(page.items[0]).toMatchObject({ positionSeconds: 60 });
    expect(
      (await service.continueWatching(viewerB, { limit: 20 })).items,
    ).toEqual([]);
  });

  it('persists manual removal only for the authenticated profile', async () => {
    const repository = new MemoryDiscoveryRepository();
    const service = new DiscoveryService(repository);
    const progress = await service.recordProgress(viewerA, movie.id, {
      positionSeconds: 60,
      durationSeconds: 100,
    });

    await service.removeProgress(viewerB, progress.id);
    expect(
      (await service.continueWatching(viewerA, { limit: 20 })).items,
    ).toHaveLength(1);

    await service.removeProgress(viewerA, progress.id);
    expect(
      (await service.continueWatching(viewerA, { limit: 20 })).items,
    ).toEqual([]);
  });
});

describe('DiscoveryService catalogue search', () => {
  it('filters by query, type and genre with stable pagination', async () => {
    const anotherMovie = title(
      '10000000-0000-4000-8000-000000000002',
      'Big Blue Journey',
      'MOVIE',
      ['animation'],
    );
    const service = new DiscoveryService(
      new MemoryDiscoveryRepository([movie, anotherMovie, series]),
    );
    const first = await service.search(viewerA, {
      query: 'big',
      type: 'movie',
      genre: 'animation',
      limit: 1,
    });
    const second = await service.search(viewerA, {
      query: 'big',
      type: 'movie',
      genre: 'animation',
      limit: 1,
      cursor: first.nextCursor!,
    });
    expect(first.items).toHaveLength(1);
    expect(second.items).toHaveLength(1);
    expect(first.items[0]!.id).not.toBe(second.items[0]!.id);
    expect(second.nextCursor).toBeNull();
  });
});

describe('DiscoveryService Profile Entry movies', () => {
  it('returns only the repository’s viewer-safe, latest movie contract', async () => {
    const posterMovie = { ...movie, posterRef: 'https://image.test/movie.jpg' };
    const service = new DiscoveryService(
      new MemoryDiscoveryRepository([posterMovie, series, unavailable]),
    );

    await expect(service.profileEntryMovies(viewerA)).resolves.toMatchObject({
      items: [
        {
          id: posterMovie.id,
          kind: 'MOVIE',
          posterRef: posterMovie.posterRef,
        },
      ],
    });
  });
});
