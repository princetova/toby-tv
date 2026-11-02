import { Inject, Injectable } from '@nestjs/common';

import { Prisma } from '../../generated/prisma/client.js';
import { PrismaService } from '../../prisma/prisma.service.js';
import { APP_CONFIG, type AppConfig } from '../../config/app-config.js';
import {
  MUX_PLAYBACK_SIGNER,
  type MuxPlaybackSigner,
} from '../../playback/domain/playback.ports.js';
import {
  resolveCatalogueArtwork,
  resolveEpisodeArtwork,
} from '../../catalogue/infrastructure/catalogue-artwork.mapper.js';
import { viewerTitleVisibility } from '../../catalogue/infrastructure/catalogue-visibility.js';
import { resolvePlaybackAvailability } from '../../catalogue/domain/catalogue.models.js';
import type {
  CatalogueEpisodeSummary,
  CatalogueSummary,
} from '../../catalogue/domain/catalogue.models.js';
import type {
  AddMyListInput,
  ContinueWatchingItem,
  DiscoveryPage,
  DiscoveryRail,
  HomeDiscovery,
  ListInput,
  MyListItem,
  ProfileEntryMovie,
  SaveProgressInput,
  SearchInput,
} from '../domain/discovery.models.js';
import type { DiscoveryRepository } from '../domain/discovery.ports.js';

const titleSelect = {
  id: true,
  kind: true,
  title: true,
  slug: true,
  synopsis: true,
  releaseYear: true,
  maturityRating: true,
  runtimeMinutes: true,
  posterRef: true,
  backdropRef: true,
  playbackProvider: true,
  protectedPlaybackRef: true,
  mediaIngestionJobs: {
    where: {
      state: 'READY',
      muxAssetId: { not: null },
      protectedPlaybackRef: { not: null },
    },
    select: { protectedPlaybackRef: true },
  },
  licenceName: true,
  attributionText: true,
  rightsSourceUrl: true,
  availableFrom: true,
  availableUntil: true,
  customArtwork: {
    select: { type: true, publicRef: true },
  },
  genres: {
    select: { genre: { select: { name: true, slug: true } } },
  },
} satisfies Prisma.CatalogueTitleSelect;

const profileEntryTitleSelect = {
  ...titleSelect,
  publishedAt: true,
  createdAt: true,
} satisfies Prisma.CatalogueTitleSelect;

const episodeSelect = {
  id: true,
  episodeNumber: true,
  title: true,
  synopsis: true,
  runtimeMinutes: true,
  artworkRef: true,
  availableFrom: true,
  availableUntil: true,
  playbackProvider: true,
  protectedPlaybackRef: true,
  mediaIngestionJobs: {
    where: {
      state: 'READY',
      muxAssetId: { not: null },
      protectedPlaybackRef: { not: null },
    },
    select: { protectedPlaybackRef: true },
  },
  season: { select: { seasonNumber: true } },
} satisfies Prisma.CatalogueEpisodeSelect;

const progressSelect = {
  id: true,
  positionSeconds: true,
  durationSeconds: true,
  completed: true,
  lastWatchedAt: true,
  title: { select: titleSelect },
  episode: { select: episodeSelect },
} satisfies Prisma.WatchProgressSelect;

export function catalogueSearchTerms(query: string): string[] {
  return query
    .trim()
    .split(/[\s_-]+/u)
    .map((term) => term.trim())
    .filter(Boolean);
}

export function catalogueSearchFilter(
  query: string,
): Prisma.CatalogueTitleWhereInput {
  const terms = catalogueSearchTerms(query);
  return {
    AND: terms.map((term) => ({
      OR: [
        { title: { contains: term, mode: 'insensitive' } },
        {
          genres: {
            some: { genre: { name: { contains: term, mode: 'insensitive' } } },
          },
        },
      ],
    })),
  };
}

type TitleRow = Prisma.CatalogueTitleGetPayload<{ select: typeof titleSelect }>;
type EpisodeRow = Prisma.CatalogueEpisodeGetPayload<{
  select: typeof episodeSelect;
}>;
type ProgressRow = Prisma.WatchProgressGetPayload<{
  select: typeof progressSelect;
}>;

function publicationWindow(now: Date) {
  return {
    publicationState: 'PUBLISHED' as const,
    AND: [
      { OR: [{ availableFrom: null }, { availableFrom: { lte: now } }] },
      { OR: [{ availableUntil: null }, { availableUntil: { gt: now } }] },
    ],
  };
}

/**
 * Only films with an actual poster source qualify for Profile Entry. The
 * custom-artwork branch is important: custom posters override legacy
 * `posterRef` values at read time.
 */
export function profileEntryMovieVisibility(
  now: Date,
): Prisma.CatalogueTitleWhereInput {
  return {
    kind: 'MOVIE',
    AND: [
      viewerTitleVisibility(now),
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
  };
}

export const profileEntryMovieOrder: Prisma.CatalogueTitleOrderByWithRelationInput[] = [
  { publishedAt: 'desc' },
  { createdAt: 'desc' },
  { id: 'desc' },
];

function mapTitle(
  row: TitleRow,
  signer: MuxPlaybackSigner,
  config: AppConfig,
  now: Date,
): CatalogueSummary {
  const genres = row.genres
    .map(({ genre }) => genre)
    .sort((left, right) => left.name.localeCompare(right.name));
  const {
    playbackProvider,
    protectedPlaybackRef,
    mediaIngestionJobs,
    customArtwork,
    ...title
  } = row;
  const artwork = resolveCatalogueArtwork(
    { ...title, playbackProvider, protectedPlaybackRef, customArtwork },
    signer,
    config,
    now,
  );
  return {
    ...title,
    ...artwork,
    playbackAvailable:
      resolvePlaybackAvailability(playbackProvider, protectedPlaybackRef) &&
      mediaIngestionJobs.some(
        (job) => job.protectedPlaybackRef === protectedPlaybackRef,
      ),
    genres,
  };
}

function mapEpisode(
  row: EpisodeRow,
  signer: MuxPlaybackSigner,
  config: AppConfig,
  now: Date,
): CatalogueEpisodeSummary {
  const {
    season,
    playbackProvider,
    protectedPlaybackRef,
    mediaIngestionJobs,
    ...episode
  } = row;
  const playbackAvailable =
    resolvePlaybackAvailability(playbackProvider, protectedPlaybackRef) &&
    mediaIngestionJobs.some(
      (job) => job.protectedPlaybackRef === protectedPlaybackRef,
    );
  const artwork = resolveEpisodeArtwork(
    {
      ...episode,
      playbackProvider,
      protectedPlaybackRef,
      hasReadyMedia: playbackAvailable,
    },
    signer,
    config,
    now,
  );
  return {
    ...episode,
    ...artwork,
    seasonNumber: season.seasonNumber,
    isAvailable: true,
    playbackAvailable,
  };
}

function mapProgress(
  row: ProgressRow,
  signer: MuxPlaybackSigner,
  config: AppConfig,
  now: Date,
): ContinueWatchingItem {
  return {
    id: row.id,
    title: mapTitle(row.title, signer, config, now),
    episode: row.episode
        ? mapEpisode(row.episode, signer, config, now)
        : null,
    positionSeconds: row.positionSeconds,
    durationSeconds: row.durationSeconds,
    completed: row.completed,
    lastWatchedAt: row.lastWatchedAt,
  };
}

/**
 * A Series is one continuing viewer journey on Home. Progress is still stored
 * per episode (`episode:<id>`); this only chooses the most recently watched
 * viewer-visible episode as the Series card target.
 */
export function collapseSeriesContinueWatching(
  items: readonly ContinueWatchingItem[],
): ContinueWatchingItem[] {
  const seenSeries = new Set<string>();
  return items.filter((item) => {
    if (item.title.kind !== 'SERIES' || item.episode === null) return true;
    if (seenSeries.has(item.title.id)) return false;
    seenSeries.add(item.title.id);
    return true;
  });
}

@Injectable()
export class PrismaDiscoveryRepository implements DiscoveryRepository {
  constructor(
    private readonly prisma: PrismaService,
    @Inject(MUX_PLAYBACK_SIGNER)
    private readonly muxSigner: MuxPlaybackSigner,
    @Inject(APP_CONFIG)
    private readonly config: AppConfig,
  ) {}

  async home(firebaseUid: string, now: Date): Promise<HomeDiscovery> {
    const profile = await this.findProfile(firebaseUid);
    if (!profile) return { featured: null, continueWatching: [], rails: [] };
    const visibility = viewerTitleVisibility(now);
    const [recent, movies, series, animation, saved, progress] =
      await this.prisma.$transaction([
        this.prisma.catalogueTitle.findMany({
          where: { AND: [visibility] },
          orderBy: [{ publishedAt: 'desc' }, { id: 'asc' }],
          take: 10,
          select: titleSelect,
        }),
        this.prisma.catalogueTitle.findMany({
          where: { kind: 'MOVIE', AND: [visibility] },
          orderBy: [{ releaseYear: 'desc' }, { id: 'asc' }],
          take: 10,
          select: titleSelect,
        }),
        this.prisma.catalogueTitle.findMany({
          where: { kind: 'SERIES', AND: [visibility] },
          orderBy: [{ releaseYear: 'desc' }, { id: 'asc' }],
          take: 10,
          select: titleSelect,
        }),
        this.prisma.catalogueTitle.findMany({
          where: {
            AND: [visibility],
            genres: { some: { genre: { slug: 'animation' } } },
          },
          orderBy: [{ releaseYear: 'desc' }, { id: 'asc' }],
          take: 10,
          select: titleSelect,
        }),
        this.prisma.myListEntry.findMany({
          where: { profileId: profile.id, title: { is: visibility } },
          orderBy: [{ createdAt: 'desc' }, { id: 'asc' }],
          take: 10,
          select: { title: { select: titleSelect } },
        }),
        this.prisma.watchProgress.findMany({
          where: this.continueWatchingWhere(profile.id, now),
          orderBy: [{ lastWatchedAt: 'desc' }, { id: 'asc' }],
          // Multiple episode rows can represent one Series journey. Fetch a
          // small deterministic overage before collapsing those rows so Home
          // still has room for other recent movies or Series.
          take: 31,
          select: progressSelect,
        }),
      ]);

    const rails: DiscoveryRail[] = [];
    this.addRail(rails, 'my-list', 'My List', saved.map((item) => item.title), now);
    this.addRail(rails, 'recently-added', 'Recently Added', recent, now);
    this.addRail(rails, 'movies', 'Movies', movies, now);
    this.addRail(rails, 'series', 'Series', series, now);
    this.addRail(rails, 'animation', 'Animation', animation, now);
    const featured =
      recent.find(
        (title) =>
          title.playbackProvider !== null &&
          title.protectedPlaybackRef !== null,
      ) ?? recent[0];
    return {
      featured: featured
        ? mapTitle(featured, this.muxSigner, this.config, now)
        : null,
      continueWatching: collapseSeriesContinueWatching(
        progress.map((row) => mapProgress(row, this.muxSigner, this.config, now)),
      ).slice(0, 10),
      rails,
    };
  }

  async profileEntryMovies(now: Date): Promise<readonly ProfileEntryMovie[]> {
    // Fetch an intentional overage. A legacy dynamic artwork reference can
    // still fail to resolve (for example while signing is unavailable), and
    // that must not make a Series or an unusable Movie fill the top three.
    const rows = await this.prisma.catalogueTitle.findMany({
      where: profileEntryMovieVisibility(now),
      orderBy: profileEntryMovieOrder,
      take: 12,
      select: profileEntryTitleSelect,
    });
    return rows
      .map((row) => ({
        ...mapTitle(row, this.muxSigner, this.config, now),
        publishedAt: row.publishedAt!,
      }))
      .filter((movie) => movie.posterRef !== null)
      .slice(0, 3);
  }

  async search(
    input: SearchInput,
  ): Promise<DiscoveryPage<CatalogueSummary>> {
    const where: Prisma.CatalogueTitleWhereInput = {
      AND: [
        viewerTitleVisibility(input.now),
        catalogueSearchFilter(input.query),
        ...(input.kind ? [{ kind: input.kind }] : []),
        ...(input.genre
          ? [{ genres: { some: { genre: { slug: input.genre } } } }]
          : []),
        ...(input.after
          ? [
              {
                OR: [
                  { title: { gt: input.after.title } },
                  { title: input.after.title, id: { gt: input.after.id } },
                ],
              },
            ]
          : []),
      ],
    };
    const rows = await this.prisma.catalogueTitle.findMany({
      where,
      orderBy: [{ title: 'asc' }, { id: 'asc' }],
      take: input.limit + 1,
      select: titleSelect,
    });
    return {
      items: rows
        .slice(0, input.limit)
        .map((row) => mapTitle(row, this.muxSigner, this.config, input.now)),
      hasMore: rows.length > input.limit,
    };
  }

  async listMyList(input: ListInput): Promise<DiscoveryPage<MyListItem>> {
    const profile = await this.findProfile(input.firebaseUid);
    if (!profile) return { items: [], hasMore: false };
    const rows = await this.prisma.myListEntry.findMany({
      where: {
        profileId: profile.id,
        title: { is: viewerTitleVisibility(input.now) },
        ...(input.after
          ? {
              OR: [
                { createdAt: { lt: input.after.timestamp } },
                {
                  createdAt: input.after.timestamp,
                  id: { gt: input.after.id },
                },
              ],
            }
          : {}),
      },
      orderBy: [{ createdAt: 'desc' }, { id: 'asc' }],
      take: input.limit + 1,
      select: { id: true, createdAt: true, title: { select: titleSelect } },
    });
    return {
      items: rows.slice(0, input.limit).map((row) => ({
        id: row.id,
        addedAt: row.createdAt,
        title: mapTitle(row.title, this.muxSigner, this.config, input.now),
      })),
      hasMore: rows.length > input.limit,
    };
  }

  async addMyList(input: AddMyListInput): Promise<MyListItem | null> {
    const [profile, title] = await Promise.all([
      this.findProfile(input.firebaseUid),
      this.findAvailableTitle(input.titleId, input.now),
    ]);
    if (!profile || !title) return null;
    const existing = await this.prisma.myListEntry.findUnique({
      where: {
        profileId_titleId: { profileId: profile.id, titleId: title.id },
      },
      select: { id: true, createdAt: true },
    });
    const row =
      existing ??
      (await this.createMyListEntry(profile.id, title.id));
    return {
      id: row.id,
      addedAt: row.createdAt,
      title: mapTitle(title, this.muxSigner, this.config, input.now),
    };
  }

  async removeMyList(firebaseUid: string, titleId: string): Promise<boolean> {
    const result = await this.prisma.myListEntry.deleteMany({
      where: {
        titleId,
        profile: { user: { firebaseUid, status: 'ACTIVE' } },
      },
    });
    return result.count > 0;
  }

  async isInMyList(
    firebaseUid: string,
    titleId: string,
    now: Date,
  ): Promise<boolean> {
    const count = await this.prisma.myListEntry.count({
      where: {
        titleId,
        profile: { user: { firebaseUid, status: 'ACTIVE' } },
        title: { is: viewerTitleVisibility(now) },
      },
    });
    return count > 0;
  }

  async listContinueWatching(
    input: ListInput,
  ): Promise<DiscoveryPage<ContinueWatchingItem>> {
    const profile = await this.findProfile(input.firebaseUid);
    if (!profile) return { items: [], hasMore: false };
    const rawLimit = input.limit * 3 + 1;
    const rows = await this.prisma.watchProgress.findMany({
      where: {
        AND: [
          this.continueWatchingWhere(profile.id, input.now),
          ...(input.after
            ? [{
                OR: [
                { lastWatchedAt: { lt: input.after.timestamp } },
                {
                  lastWatchedAt: input.after.timestamp,
                  id: { gt: input.after.id },
                },
              ],
              }]
            : []),
        ],
      },
      orderBy: [{ lastWatchedAt: 'desc' }, { id: 'asc' }],
      // A viewer may have progress for several episodes of one Series. Fetch
      // a small deterministic overage so collapsing those rows still returns
      // a useful page of distinct Series/movie journeys.
      take: rawLimit,
      select: progressSelect,
    });
    const items = collapseSeriesContinueWatching(
      rows.map((row) => mapProgress(row, this.muxSigner, this.config, input.now)),
    );
    return {
      items: items.slice(0, input.limit),
      hasMore: items.length > input.limit || rows.length === rawLimit,
    };
  }

  async findProgress(
    firebaseUid: string,
    titleId: string,
    episodeId: string | null,
    now: Date,
  ): Promise<ContinueWatchingItem | null> {
    const profile = await this.findProfile(firebaseUid);
    if (!profile) return null;
    if (episodeId && !(await this.isAvailableEpisode(titleId, episodeId, now))) {
      return null;
    }
    const row = await this.prisma.watchProgress.findUnique({
      where: {
        profileId_contentKey: {
          profileId: profile.id,
          contentKey: this.contentKey(titleId, episodeId),
        },
        title: { is: viewerTitleVisibility(now) },
      },
      select: progressSelect,
    });
    return row
      ? mapProgress(row, this.muxSigner, this.config, now)
      : null;
  }

  async saveProgress(
    input: SaveProgressInput,
  ): Promise<ContinueWatchingItem | null> {
    const profile = await this.findProfile(input.firebaseUid);
    if (!profile) return null;
    const title = await this.findAvailableTitle(input.titleId, input.watchedAt);
    if (!title) return null;
    if (
      input.episodeId &&
      !(await this.isAvailableEpisode(
        title.id,
        input.episodeId,
        input.watchedAt,
      ))
    ) {
      return null;
    }
    const contentKey = this.contentKey(title.id, input.episodeId);
    const data = {
      positionSeconds: input.positionSeconds,
      durationSeconds: input.durationSeconds,
      completed: input.completed,
      lastWatchedAt: input.watchedAt,
    };
    const existing = await this.prisma.watchProgress.findUnique({
      where: {
        profileId_contentKey: { profileId: profile.id, contentKey },
      },
      select: { id: true },
    });
    const row = existing
      ? await this.prisma.watchProgress.update({
          where: { id: existing.id },
          data,
          select: progressSelect,
        })
      : await this.createProgress({
          profileId: profile.id,
          titleId: title.id,
          episodeId: input.episodeId,
          contentKey,
          ...data,
        });
    return mapProgress(row, this.muxSigner, this.config, input.watchedAt);
  }

  async removeProgress(
    firebaseUid: string,
    progressId: string,
  ): Promise<boolean> {
    const result = await this.prisma.watchProgress.deleteMany({
      where: {
        id: progressId,
        profile: { user: { firebaseUid, status: 'ACTIVE' } },
      },
    });
    return result.count > 0;
  }

  private findProfile(firebaseUid: string) {
    return this.prisma.viewingProfile.findFirst({
      where: { user: { firebaseUid, status: 'ACTIVE' } },
      select: { id: true },
    });
  }

  private findAvailableTitle(titleId: string, now: Date) {
    return this.prisma.catalogueTitle.findFirst({
      where: { id: titleId, AND: [viewerTitleVisibility(now)] },
      select: titleSelect,
    });
  }

  private async isAvailableEpisode(
    titleId: string,
    episodeId: string,
    now: Date,
  ): Promise<boolean> {
    const episode = await this.prisma.catalogueEpisode.findFirst({
      where: {
        id: episodeId,
        AND: [publicationWindow(now)],
        season: {
          AND: [publicationWindow(now)],
          seriesId: titleId,
          series: { AND: [viewerTitleVisibility(now)], kind: 'SERIES' },
        },
      },
      select: { id: true },
    });
    return episode !== null;
  }

  private continueWatchingWhere(
    profileId: string,
    now: Date,
  ): Prisma.WatchProgressWhereInput {
    return {
      profileId,
      completed: false,
      positionSeconds: { gt: 30 },
      title: { is: viewerTitleVisibility(now) },
      OR: [
        { episodeId: null },
        {
          episode: {
            is: {
              AND: [publicationWindow(now)],
              season: {
                AND: [publicationWindow(now)],
                series: { AND: [viewerTitleVisibility(now)] },
              },
            },
          },
        },
      ],
    };
  }

  private async createMyListEntry(profileId: string, titleId: string) {
    try {
      return await this.prisma.myListEntry.create({
        data: { profileId, titleId },
        select: { id: true, createdAt: true },
      });
    } catch (error) {
      if (
        error instanceof Prisma.PrismaClientKnownRequestError &&
        error.code === 'P2002'
      ) {
        return this.prisma.myListEntry.findUniqueOrThrow({
          where: { profileId_titleId: { profileId, titleId } },
          select: { id: true, createdAt: true },
        });
      }
      throw error;
    }
  }

  private async createProgress(data: Prisma.WatchProgressUncheckedCreateInput) {
    try {
      return await this.prisma.watchProgress.create({
        data,
        select: progressSelect,
      });
    } catch (error) {
      if (
        error instanceof Prisma.PrismaClientKnownRequestError &&
        error.code === 'P2002'
      ) {
        return this.prisma.watchProgress.update({
          where: {
            profileId_contentKey: {
              profileId: data.profileId,
              contentKey: data.contentKey,
            },
          },
          data: {
            positionSeconds: data.positionSeconds,
            durationSeconds: data.durationSeconds,
            completed: data.completed,
            lastWatchedAt: data.lastWatchedAt,
          },
          select: progressSelect,
        });
      }
      throw error;
    }
  }

  private contentKey(titleId: string, episodeId: string | null): string {
    return episodeId ? `episode:${episodeId}` : `title:${titleId}`;
  }

  private addRail(
    rails: DiscoveryRail[],
    key: DiscoveryRail['key'],
    title: string,
    rows: readonly TitleRow[],
    now: Date,
  ): void {
    if (rows.length > 0) {
      rails.push({
        key,
        title,
        items: rows.map((row) =>
          mapTitle(row, this.muxSigner, this.config, now),
        ),
      });
    }
  }
}
