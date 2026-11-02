import { Injectable } from '@nestjs/common';

import {
  viewerEpisodeVisibility,
  viewerTitleVisibility,
} from '../../catalogue/infrastructure/catalogue-visibility.js';
import { PrismaService } from '../../prisma/prisma.service.js';
import type {
  DownloadableContent,
  DownloadRepository,
  FindDownloadableContentInput,
} from '../domain/download.models.js';

@Injectable()
export class PrismaDownloadRepository implements DownloadRepository {
  constructor(private readonly prisma: PrismaService) {}

  async findDownloadableContent(
    input: FindDownloadableContentInput,
  ): Promise<DownloadableContent | null> {
    const profile = await this.prisma.viewingProfile.findFirst({
      where: {
        user: {
          firebaseUid: input.firebaseUid,
          status: 'ACTIVE',
        },
      },
      select: { id: true },
    });
    if (!profile) return null;

    if (input.target.kind === 'EPISODE') {
      return this.findDownloadableEpisode(input, profile.id);
    }

    const title = await this.prisma.catalogueTitle.findFirst({
      where: {
        id: input.target.titleId,
        kind: 'MOVIE',
        playbackProvider: 'MUX',
        protectedPlaybackRef: { not: null },
        AND: [viewerTitleVisibility(input.now)],
      },
      select: { id: true, protectedPlaybackRef: true },
    });
    if (!title?.protectedPlaybackRef) return null;

    const ingestionJob = await this.prisma.mediaIngestionJob.findFirst({
      where: {
        titleId: title.id,
        state: 'READY',
        muxAssetId: { not: null },
        protectedPlaybackRef: title.protectedPlaybackRef,
      },
      orderBy: [{ updatedAt: 'desc' }, { id: 'desc' }],
      select: { id: true, muxAssetId: true },
    });
    if (!ingestionJob?.muxAssetId) return null;

    return {
      profileId: profile.id,
      titleId: title.id,
      protectedPlaybackId: title.protectedPlaybackRef,
      muxAssetId: ingestionJob.muxAssetId,
      mediaVersion: ingestionJob.id,
    };
  }

  private async findDownloadableEpisode(
    input: FindDownloadableContentInput,
    profileId: string,
  ): Promise<DownloadableContent | null> {
    if (input.target.kind !== 'EPISODE') return null;
    const episode = await this.prisma.catalogueEpisode.findFirst({
      where: {
        id: input.target.episodeId,
        playbackProvider: 'MUX',
        protectedPlaybackRef: { not: null },
        AND: [viewerEpisodeVisibility(input.now)],
      },
      select: {
        id: true,
        protectedPlaybackRef: true,
        season: { select: { seriesId: true } },
      },
    });
    if (!episode?.protectedPlaybackRef) return null;

    const ingestionJob = await this.prisma.mediaIngestionJob.findFirst({
      where: {
        titleId: episode.season.seriesId,
        episodeId: episode.id,
        state: 'READY',
        muxAssetId: { not: null },
        protectedPlaybackRef: episode.protectedPlaybackRef,
      },
      orderBy: [{ updatedAt: 'desc' }, { id: 'desc' }],
      select: { id: true, muxAssetId: true },
    });
    if (!ingestionJob?.muxAssetId) return null;
    return {
      profileId,
      titleId: episode.season.seriesId,
      episodeId: episode.id,
      protectedPlaybackId: episode.protectedPlaybackRef,
      muxAssetId: ingestionJob.muxAssetId,
      mediaVersion: ingestionJob.id,
    };
  }
}
