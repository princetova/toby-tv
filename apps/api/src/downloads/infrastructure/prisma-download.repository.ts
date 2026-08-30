import { Injectable } from '@nestjs/common';

import { viewerTitleVisibility } from '../../catalogue/infrastructure/catalogue-visibility.js';
import { PrismaService } from '../../prisma/prisma.service.js';
import type {
  DownloadableMovie,
  DownloadRepository,
  FindDownloadableMovieInput,
} from '../domain/download.models.js';

@Injectable()
export class PrismaDownloadRepository implements DownloadRepository {
  constructor(private readonly prisma: PrismaService) {}

  async findDownloadableMovie(
    input: FindDownloadableMovieInput,
  ): Promise<DownloadableMovie | null> {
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

    const title = await this.prisma.catalogueTitle.findFirst({
      where: {
        id: input.titleId,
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
      select: { muxAssetId: true },
    });
    if (!ingestionJob?.muxAssetId) return null;

    return {
      profileId: profile.id,
      titleId: title.id,
      protectedPlaybackId: title.protectedPlaybackRef,
      muxAssetId: ingestionJob.muxAssetId,
    };
  }
}
