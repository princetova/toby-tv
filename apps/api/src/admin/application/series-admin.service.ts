import { Injectable } from '@nestjs/common';

import { ApiHttpException } from '../../common/http/api-http.exception.js';
import {
  Prisma,
  type PublicationState,
} from '../../generated/prisma/client.js';
import { PrismaService } from '../../prisma/prisma.service.js';
import {
  hasAdminCapability,
  type AdminCapability,
  type AdminIdentity,
} from '../domain/admin.models.js';
import type {
  CreateEpisodeDto,
  CreateSeasonDto,
  UpdateEpisodeDto,
  UpdateSeasonDto,
} from '../presentation/admin.dto.js';

const episodeSelect = {
  id: true,
  seasonId: true,
  episodeNumber: true,
  title: true,
  synopsis: true,
  runtimeMinutes: true,
  publicationState: true,
  availableFrom: true,
  availableUntil: true,
  publishedAt: true,
  playbackProvider: true,
  protectedPlaybackRef: true,
  mediaIngestionJobs: {
    orderBy: [{ createdAt: 'desc' as const }, { id: 'desc' as const }],
    take: 1,
    select: {
      id: true,
      state: true,
      lastErrorCode: true,
      lastErrorMessage: true,
      updatedAt: true,
    },
  },
} satisfies Prisma.CatalogueEpisodeSelect;

@Injectable()
export class SeriesAdminService {
  constructor(private readonly prisma: PrismaService) {}

  async listSeasons(actor: AdminIdentity, titleId: string) {
    this.require(actor, 'VIEW_ADMIN');
    await this.assertSeries(this.prisma, titleId);
    return this.prisma.catalogueSeason.findMany({
      where: { seriesId: titleId },
      orderBy: [{ seasonNumber: 'asc' }, { id: 'asc' }],
      select: {
        id: true,
        seriesId: true,
        seasonNumber: true,
        title: true,
        synopsis: true,
        publicationState: true,
        availableFrom: true,
        availableUntil: true,
        publishedAt: true,
        episodes: {
          orderBy: [{ episodeNumber: 'asc' }, { id: 'asc' }],
          select: episodeSelect,
        },
      },
    });
  }

  async createSeason(
    actor: AdminIdentity,
    titleId: string,
    input: CreateSeasonDto,
  ) {
    this.require(actor, 'EDIT_CATALOGUE');
    const window = this.window(input.availableFrom, input.availableUntil);
    return this.mutate(actor, titleId, 'SEASON_CREATED', async (tx) => {
      await this.assertSeries(tx, titleId);
      try {
        return await tx.catalogueSeason.create({
          data: {
            seriesId: titleId,
            seasonNumber: input.seasonNumber,
            title: input.title,
            synopsis: input.synopsis,
            ...window,
          },
          select: { id: true, seriesId: true, seasonNumber: true },
        });
      } catch (error) {
        this.translateUnique(error, 'That season number already exists.');
      }
    });
  }

  async updateSeason(
    actor: AdminIdentity,
    titleId: string,
    seasonId: string,
    input: UpdateSeasonDto,
  ) {
    this.require(actor, 'EDIT_CATALOGUE');
    const window = this.window(input.availableFrom, input.availableUntil, true);
    return this.mutate(actor, titleId, 'SEASON_UPDATED', async (tx) => {
      await this.assertSeason(tx, titleId, seasonId);
      try {
        return await tx.catalogueSeason.update({
          where: { id: seasonId },
          data: {
            seasonNumber: input.seasonNumber,
            title: input.title,
            synopsis: input.synopsis,
            ...window,
          },
          select: { id: true, seriesId: true, seasonNumber: true },
        });
      } catch (error) {
        this.translateUnique(error, 'That season number already exists.');
      }
    });
  }

  async listEpisodes(actor: AdminIdentity, titleId: string, seasonId: string) {
    this.require(actor, 'VIEW_ADMIN');
    await this.assertSeason(this.prisma, titleId, seasonId);
    return this.prisma.catalogueEpisode.findMany({
      where: { seasonId },
      orderBy: [{ episodeNumber: 'asc' }, { id: 'asc' }],
      select: episodeSelect,
    });
  }

  async createEpisode(
    actor: AdminIdentity,
    titleId: string,
    seasonId: string,
    input: CreateEpisodeDto,
  ) {
    this.require(actor, 'EDIT_CATALOGUE');
    const window = this.window(input.availableFrom, input.availableUntil);
    return this.mutate(actor, titleId, 'EPISODE_CREATED', async (tx) => {
      await this.assertSeason(tx, titleId, seasonId);
      try {
        return await tx.catalogueEpisode.create({
          data: {
            seasonId,
            episodeNumber: input.episodeNumber,
            title: input.title,
            synopsis: input.synopsis,
            runtimeMinutes: input.runtimeMinutes,
            ...window,
          },
          // Give the client the normal episode read shape so a successful
          // create can be rendered immediately while the authoritative list
          // refresh completes.
          select: episodeSelect,
        });
      } catch (error) {
        this.translateUnique(error, 'That episode number already exists.');
      }
    });
  }

  async updateEpisode(
    actor: AdminIdentity,
    titleId: string,
    seasonId: string,
    episodeId: string,
    input: UpdateEpisodeDto,
  ) {
    this.require(actor, 'EDIT_CATALOGUE');
    const window = this.window(input.availableFrom, input.availableUntil, true);
    return this.mutate(actor, titleId, 'EPISODE_UPDATED', async (tx) => {
      await this.assertEpisode(tx, titleId, seasonId, episodeId);
      try {
        return await tx.catalogueEpisode.update({
          where: { id: episodeId },
          data: {
            episodeNumber: input.episodeNumber,
            title: input.title,
            synopsis: input.synopsis,
            runtimeMinutes: input.runtimeMinutes,
            ...window,
          },
          select: { id: true, seasonId: true, episodeNumber: true },
        });
      } catch (error) {
        this.translateUnique(error, 'That episode number already exists.');
      }
    });
  }

  seasonAction(
    actor: AdminIdentity,
    titleId: string,
    seasonId: string,
    action: 'publish' | 'unpublish' | 'archive',
  ) {
    this.require(actor, 'PUBLISH_CATALOGUE');
    return this.mutate(actor, titleId, `SEASON_${action.toUpperCase()}`, async (tx) => {
      const season = await this.assertSeason(tx, titleId, seasonId);
      const state = this.nextState(season.publicationState, action);
      if (action === 'publish') {
        const playableEpisodes = await tx.catalogueEpisode.count({
          where: {
            seasonId,
            publicationState: 'PUBLISHED',
            playbackProvider: 'MUX',
            protectedPlaybackRef: { not: null },
            mediaIngestionJobs: {
              some: { state: 'READY', protectedPlaybackRef: { not: null } },
            },
            ...this.availableNow(new Date()),
          },
        });
        if (playableEpisodes === 0) {
          this.conflict('Publish at least one playable episode first.');
        }
      }
      return tx.catalogueSeason.update({
        where: { id: seasonId },
        data: {
          publicationState: state,
          publishedAt: state === 'PUBLISHED' ? new Date() : undefined,
        },
        select: { id: true, publicationState: true, publishedAt: true },
      });
    });
  }

  episodeAction(
    actor: AdminIdentity,
    titleId: string,
    seasonId: string,
    episodeId: string,
    action: 'publish' | 'unpublish' | 'archive',
  ) {
    this.require(actor, 'PUBLISH_CATALOGUE');
    return this.mutate(actor, titleId, `EPISODE_${action.toUpperCase()}`, async (tx) => {
      const episode = await this.assertEpisode(tx, titleId, seasonId, episodeId);
      const state = this.nextState(episode.publicationState, action);
      if (
        action === 'publish' &&
        (episode.playbackProvider !== 'MUX' || !episode.protectedPlaybackRef)
      ) {
        this.conflict('Ready secure episode media is required before publication.');
      }
      if (action === 'publish') {
        const readyMedia = await tx.mediaIngestionJob.findFirst({
          where: {
            episodeId,
            state: 'READY',
            protectedPlaybackRef: episode.protectedPlaybackRef,
          },
          select: { id: true },
        });
        if (!readyMedia) {
          this.conflict('Ready secure episode media is required before publication.');
        }
      }
      return tx.catalogueEpisode.update({
        where: { id: episodeId },
        data: {
          publicationState: state,
          publishedAt: state === 'PUBLISHED' ? new Date() : undefined,
        },
        select: { id: true, publicationState: true, publishedAt: true },
      });
    });
  }

  private nextState(
    current: PublicationState,
    action: 'publish' | 'unpublish' | 'archive',
  ): PublicationState {
    if (action === 'publish') {
      if (!['DRAFT', 'APPROVED', 'UNPUBLISHED'].includes(current)) {
        this.conflict('This item cannot be published from its current state.');
      }
      return 'PUBLISHED';
    }
    if (action === 'unpublish') {
      if (current !== 'PUBLISHED') this.conflict('Only a published item can be unpublished.');
      return 'UNPUBLISHED';
    }
    if (current === 'PUBLISHED' || current === 'ARCHIVED') {
      this.conflict('Unpublish this item before archiving it.');
    }
    return 'ARCHIVED';
  }

  private async assertSeries(
    db: PrismaService | Prisma.TransactionClient,
    titleId: string,
  ) {
    const title = await db.catalogueTitle.findFirst({
      where: { id: titleId, kind: 'SERIES' },
      select: { id: true },
    });
    if (!title) this.notFound();
    return title;
  }

  private async assertSeason(
    db: PrismaService | Prisma.TransactionClient,
    titleId: string,
    seasonId: string,
  ) {
    const season = await db.catalogueSeason.findFirst({
      where: { id: seasonId, seriesId: titleId, series: { kind: 'SERIES' } },
      select: { id: true, publicationState: true },
    });
    if (!season) this.notFound();
    return season;
  }

  private async assertEpisode(
    db: PrismaService | Prisma.TransactionClient,
    titleId: string,
    seasonId: string,
    episodeId: string,
  ) {
    const episode = await db.catalogueEpisode.findFirst({
      where: {
        id: episodeId,
        seasonId,
        season: { id: seasonId, seriesId: titleId, series: { kind: 'SERIES' } },
      },
      select: {
        id: true,
        publicationState: true,
        playbackProvider: true,
        protectedPlaybackRef: true,
      },
    });
    if (!episode) this.notFound();
    return episode;
  }

  private window(from?: string, until?: string, partial = false) {
    const availableFrom = from ? new Date(from) : partial ? undefined : new Date();
    const availableUntil = until ? new Date(until) : undefined;
    if (availableFrom && availableUntil && availableUntil <= availableFrom) {
      throw new ApiHttpException(
        'INVALID_WINDOW',
        'The end date must be later than the start date.',
        400,
      );
    }
    return { availableFrom, availableUntil };
  }

  private availableNow(now: Date) {
    return {
      AND: [
        { OR: [{ availableFrom: null }, { availableFrom: { lte: now } }] },
        { OR: [{ availableUntil: null }, { availableUntil: { gt: now } }] },
      ],
    };
  }

  private mutate<T>(
    actor: AdminIdentity,
    titleId: string,
    action: string,
    operation: (tx: Prisma.TransactionClient) => Promise<T>,
  ) {
    return this.prisma.$transaction(async (tx) => {
      const result = await operation(tx);
      await tx.adminAuditEvent.create({
        data: {
          actorAdminId: actor.id,
          action,
          entityType: 'CATALOGUE_TITLE',
          entityId: titleId,
          details: {},
        },
      });
      return result;
    });
  }

  private translateUnique(error: unknown, message: string): never {
    if (error instanceof Prisma.PrismaClientKnownRequestError && error.code === 'P2002') {
      this.conflict(message);
    }
    throw error;
  }

  private require(actor: AdminIdentity, capability: AdminCapability) {
    if (!hasAdminCapability(actor.role, capability)) {
      throw new ApiHttpException(
        'FORBIDDEN',
        'You do not have permission to perform this action.',
        403,
      );
    }
  }

  private notFound(): never {
    throw new ApiHttpException('NOT_FOUND', 'The requested resource was not found.', 404);
  }

  private conflict(message: string): never {
    throw new ApiHttpException('INVALID_STATE', message, 409);
  }
}
