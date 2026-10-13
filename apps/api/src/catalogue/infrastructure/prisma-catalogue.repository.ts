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
} from './catalogue-artwork.mapper.js';
import { viewerTitleVisibility } from './catalogue-visibility.js';
import { resolvePlaybackAvailability } from '../domain/catalogue.models.js';
import type {
  CatalogueBrowseInput,
  CatalogueBrowseResult,
  CatalogueEpisodeSummary,
  CatalogueGenre,
  CatalogueSeasonSummary,
  CatalogueSummary,
  ComingSoonTitle,
} from '../domain/catalogue.models.js';
import type { CatalogueRepository } from '../domain/catalogue.ports.js';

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
  comingSoonReleaseAt: true,
  comingSoonMessage: true,
  customArtwork: {
    select: { type: true, publicRef: true },
  },
  genres: {
    select: { genre: { select: { name: true, slug: true } } },
  },
} satisfies Prisma.CatalogueTitleSelect;

type TitleRow = Prisma.CatalogueTitleGetPayload<{ select: typeof titleSelect }>;

function publicationWindow(now: Date) {
  return {
    publicationState: 'PUBLISHED' as const,
    AND: [
      { OR: [{ availableFrom: null }, { availableFrom: { lte: now } }] },
      { OR: [{ availableUntil: null }, { availableUntil: { gt: now } }] },
    ],
  };
}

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
  const playbackAvailable = hasReadyTitleMedia({
    playbackProvider,
    protectedPlaybackRef,
    mediaIngestionJobs,
  });
  const artwork = resolveCatalogueArtwork(
    { ...title, playbackProvider, protectedPlaybackRef, customArtwork },
    signer,
    config,
    now,
  );
  return { ...title, ...artwork, playbackAvailable, genres };
}

@Injectable()
export class PrismaCatalogueRepository implements CatalogueRepository {
  constructor(
    private readonly prisma: PrismaService,
    @Inject(MUX_PLAYBACK_SIGNER)
    private readonly muxSigner: MuxPlaybackSigner,
    @Inject(APP_CONFIG)
    private readonly config: AppConfig,
  ) {}

  async browse(input: CatalogueBrowseInput): Promise<CatalogueBrowseResult> {
    const visibility = viewerTitleVisibility(input.now);
    const where: Prisma.CatalogueTitleWhereInput = {
      AND: [
        visibility,
        ...(input.kind ? [{ kind: input.kind }] : []),
        ...(input.genre
          ? [{ genres: { some: { genre: { slug: input.genre } } } }]
          : []),
        ...(input.after
          ? [
              {
                OR: [
                  { releaseYear: { lt: input.after.releaseYear } },
                  {
                    releaseYear: input.after.releaseYear,
                    id: { gt: input.after.id },
                  },
                ],
              },
            ]
          : []),
      ],
    };
    const rows = await this.prisma.catalogueTitle.findMany({
      where,
      orderBy: [{ releaseYear: 'desc' }, { id: 'asc' }],
      take: input.limit + 1,
      select: titleSelect,
    });
    const genres = await this.availableGenres(input.kind, input.now);
    return {
      items: rows
        .slice(0, input.limit)
        .map((row) => mapTitle(row, this.muxSigner, this.config, input.now)),
      genres,
      hasMore: rows.length > input.limit,
    };
  }

  async findMovie(slug: string, now: Date): Promise<CatalogueSummary | null> {
    return this.findTitle('MOVIE', slug, now);
  }

  async findSeries(slug: string, now: Date): Promise<CatalogueSummary | null> {
    return this.findTitle('SERIES', slug, now);
  }

  async findSeasons(
    seriesSlug: string,
    now: Date,
  ): Promise<readonly CatalogueSeasonSummary[] | null> {
    const series = await this.findVisibleSeriesId(seriesSlug, now);
    if (!series) return null;
    const rows = await this.prisma.catalogueSeason.findMany({
      where: { seriesId: series.id, AND: [publicationWindow(now)] },
      orderBy: { seasonNumber: 'asc' },
      select: {
        id: true,
        seasonNumber: true,
        title: true,
        synopsis: true,
        posterRef: true,
        availableFrom: true,
        availableUntil: true,
        _count: {
          select: { episodes: { where: publicationWindow(now) } },
        },
      },
    });
    return rows.map(({ _count, ...row }) => ({
      ...row,
      episodeCount: _count.episodes,
    }));
  }

  async findEpisodes(
    seriesSlug: string,
    seasonNumber: number,
    now: Date,
  ): Promise<readonly CatalogueEpisodeSummary[] | null> {
    const season = await this.findVisibleSeason(seriesSlug, seasonNumber, now);
    if (!season) return null;
    const rows = await this.prisma.catalogueEpisode.findMany({
      where: { seasonId: season.id, AND: [publicationWindow(now)] },
      orderBy: { episodeNumber: 'asc' },
      select: {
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
      },
    });
    return rows.map((row) =>
      mapEpisode(row, seasonNumber, this.muxSigner, this.config, now),
    );
  }

  async findEpisode(
    seriesSlug: string,
    seasonNumber: number,
    episodeNumber: number,
    now: Date,
  ): Promise<CatalogueEpisodeSummary | null> {
    const season = await this.findVisibleSeason(seriesSlug, seasonNumber, now);
    if (!season) return null;
    const row = await this.prisma.catalogueEpisode.findFirst({
      where: {
        seasonId: season.id,
        episodeNumber,
        AND: [publicationWindow(now)],
      },
      select: {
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
      },
    });
    return row
      ? mapEpisode(row, seasonNumber, this.muxSigner, this.config, now)
      : null;
  }

  async comingSoon(
    firebaseUid: string,
    now: Date,
  ): Promise<readonly ComingSoonTitle[]> {
    const profile = await this.prisma.viewingProfile.findFirst({
      where: {
        user: {
          firebaseUid,
          status: 'ACTIVE',
          emailVerifiedAt: { not: null },
        },
      },
      select: { id: true },
    });
    if (!profile) return [];
    const rows = await this.prisma.catalogueTitle.findMany({
      where: {
        comingSoonEnabled: true,
        publicationState: { notIn: ['PUBLISHED', 'ARCHIVED'] },
      },
      orderBy: [
        { comingSoonReleaseAt: { sort: 'asc', nulls: 'last' } },
        { title: 'asc' },
        { id: 'asc' },
      ],
      take: 50,
      select: {
        ...titleSelect,
        comingSoonReminders: {
          where: { profileId: profile.id },
          select: { profileId: true },
        },
      },
    });
    return rows.map((row) => {
      const mapped = mapTitle(row, this.muxSigner, this.config, now);
      return {
        id: mapped.id,
        kind: mapped.kind,
        title: mapped.title,
        slug: mapped.slug,
        synopsis: mapped.synopsis,
        releaseAt: row.comingSoonReleaseAt,
        releaseMessage: row.comingSoonMessage,
        artworkRef: mapped.backdropRef ?? mapped.posterRef,
        artworkExpiresAt:
          mapped.backdropRef != null
            ? mapped.backdropArtworkExpiresAt
            : mapped.posterArtworkExpiresAt,
        reminded: row.comingSoonReminders.length > 0,
      };
    });
  }

  async setComingSoonReminder(
    firebaseUid: string,
    titleId: string,
    enabled: boolean,
  ): Promise<boolean> {
    const profile = await this.prisma.viewingProfile.findFirst({
      where: {
        user: {
          firebaseUid,
          status: 'ACTIVE',
          emailVerifiedAt: { not: null },
        },
      },
      select: { id: true },
    });
    if (!profile) return false;
    const title = await this.prisma.catalogueTitle.findFirst({
      where: {
        id: titleId,
        comingSoonEnabled: true,
        publicationState: { notIn: ['PUBLISHED', 'ARCHIVED'] },
      },
      select: { id: true },
    });
    if (!title) return false;
    if (enabled) {
      await this.prisma.comingSoonReminder.upsert({
        where: { profileId_titleId: { profileId: profile.id, titleId } },
        create: { profileId: profile.id, titleId },
        update: {},
      });
    } else {
      await this.prisma.comingSoonReminder.deleteMany({
        where: { profileId: profile.id, titleId },
      });
    }
    return true;
  }

  private async findTitle(
    kind: 'MOVIE' | 'SERIES',
    slug: string,
    now: Date,
  ): Promise<CatalogueSummary | null> {
    const row = await this.prisma.catalogueTitle.findFirst({
      where: { kind, slug, AND: [viewerTitleVisibility(now)] },
      select: titleSelect,
    });
    return row ? mapTitle(row, this.muxSigner, this.config, now) : null;
  }

  private async findVisibleSeriesId(slug: string, now: Date) {
    return this.prisma.catalogueTitle.findFirst({
      where: { slug, kind: 'SERIES', AND: [viewerTitleVisibility(now)] },
      select: { id: true },
    });
  }

  private async findVisibleSeason(
    seriesSlug: string,
    seasonNumber: number,
    now: Date,
  ) {
    return this.prisma.catalogueSeason.findFirst({
      where: {
        seasonNumber,
        AND: [publicationWindow(now)],
        series: {
          slug: seriesSlug,
          kind: 'SERIES',
          AND: [viewerTitleVisibility(now)],
        },
      },
      select: { id: true },
    });
  }

  private async availableGenres(
    kind: 'MOVIE' | 'SERIES' | undefined,
    now: Date,
  ): Promise<readonly CatalogueGenre[]> {
    const rows = await this.prisma.catalogueGenre.findMany({
      where: {
        titles: {
          some: {
            title: {
              AND: [
                viewerTitleVisibility(now),
                ...(kind ? [{ kind }] : []),
              ],
            },
          },
        },
      },
      orderBy: { name: 'asc' },
      select: { name: true, slug: true },
    });
    return rows;
  }
}

function hasReadyEpisodeMedia(value: {
  readonly playbackProvider: 'MUX' | null;
  readonly protectedPlaybackRef: string | null;
  readonly mediaIngestionJobs: readonly { protectedPlaybackRef: string | null }[];
}): boolean {
  return (
    value.playbackProvider === 'MUX' &&
    value.protectedPlaybackRef !== null &&
    value.mediaIngestionJobs.some(
      (job) => job.protectedPlaybackRef === value.protectedPlaybackRef,
    )
  );
}

function mapEpisode(
  row: {
    readonly id: string;
    readonly episodeNumber: number;
    readonly title: string;
    readonly synopsis: string;
    readonly runtimeMinutes: number;
    readonly artworkRef: string | null;
    readonly availableFrom: Date | null;
    readonly availableUntil: Date | null;
    readonly playbackProvider: 'MUX' | null;
    readonly protectedPlaybackRef: string | null;
    readonly mediaIngestionJobs: readonly { protectedPlaybackRef: string | null }[];
  },
  seasonNumber: number,
  signer: MuxPlaybackSigner,
  config: AppConfig,
  now: Date,
): CatalogueEpisodeSummary {
  const playbackAvailable = hasReadyEpisodeMedia(row);
  const artwork = resolveEpisodeArtwork(
    { ...row, hasReadyMedia: playbackAvailable },
    signer,
    config,
    now,
  );
  return {
    id: row.id,
    episodeNumber: row.episodeNumber,
    title: row.title,
    synopsis: row.synopsis,
    runtimeMinutes: row.runtimeMinutes,
    availableFrom: row.availableFrom,
    availableUntil: row.availableUntil,
    ...artwork,
    seasonNumber,
    isAvailable: true,
    playbackAvailable,
  };
}

function hasReadyTitleMedia(value: {
  readonly playbackProvider: 'MUX' | null;
  readonly protectedPlaybackRef: string | null;
  readonly mediaIngestionJobs: readonly { protectedPlaybackRef: string | null }[];
}): boolean {
  return (
    resolvePlaybackAvailability(
      value.playbackProvider,
      value.protectedPlaybackRef,
    ) &&
    value.mediaIngestionJobs.some(
      (job) => job.protectedPlaybackRef === value.protectedPlaybackRef,
    )
  );
}
