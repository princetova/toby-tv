import { Injectable } from '@nestjs/common';

import { PrismaService } from '../../prisma/prisma.service.js';
import { viewerTitleVisibility } from '../../catalogue/infrastructure/catalogue-visibility.js';
import type {
  FindPlayableContentInput,
  PlayableContent,
} from '../domain/playback.models.js';
import type { PlaybackRepository } from '../domain/playback.ports.js';

function publicationWindow(now: Date) {
  return {
    publicationState: 'PUBLISHED' as const,
    AND: [
      { OR: [{ availableFrom: null }, { availableFrom: { lte: now } }] },
      { OR: [{ availableUntil: null }, { availableUntil: { gt: now } }] },
    ],
  };
}

@Injectable()
export class PrismaPlaybackRepository implements PlaybackRepository {
  constructor(private readonly prisma: PrismaService) {}

  async findPlayableContent(
    input: FindPlayableContentInput,
  ): Promise<PlayableContent | null> {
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

    return input.episodeId
      ? this.findEpisode(profile.id, input)
      : this.findMovie(profile.id, input);
  }

  private async findMovie(
    profileId: string,
    input: FindPlayableContentInput,
  ): Promise<PlayableContent | null> {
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
    const mediaAsset = await this.prisma.mediaIngestionJob.findFirst({
      where: {
        titleId: title.id,
        state: 'READY',
        muxAssetId: { not: null },
        protectedPlaybackRef: title.protectedPlaybackRef,
      },
      orderBy: [{ readyAt: 'desc' }, { id: 'desc' }],
      select: {
        id: true,
        captionTracks: {
          where: { status: 'READY' },
          orderBy: [{ languageCode: 'asc' }, { id: 'asc' }],
          select: {
            id: true,
            languageCode: true,
            displayLabel: true,
          },
        },
      },
    });
    if (!mediaAsset) return null;
    const mediaAssetId = mediaAsset.id;
    return {
      profileId,
      titleId: title.id,
      episodeId: null,
      provider: 'MUX',
      protectedPlaybackId: title.protectedPlaybackRef,
      mediaAssetId,
      subtitleTracks:
        mediaAsset?.captionTracks.map((track) => ({
          id: track.id,
          mediaAssetId,
          languageCode: track.languageCode,
          displayLabel: track.displayLabel,
        })) ?? [],
    };
  }

  private async findEpisode(
    profileId: string,
    input: FindPlayableContentInput,
  ): Promise<PlayableContent | null> {
    const episode = await this.prisma.catalogueEpisode.findFirst({
      where: {
        id: input.episodeId!,
        playbackProvider: 'MUX',
        protectedPlaybackRef: { not: null },
        AND: [publicationWindow(input.now)],
        season: {
          AND: [publicationWindow(input.now)],
          seriesId: input.titleId,
          series: {
            kind: 'SERIES',
            AND: [viewerTitleVisibility(input.now)],
          },
        },
      },
      select: {
        id: true,
        protectedPlaybackRef: true,
        season: { select: { seriesId: true } },
        mediaIngestionJobs: {
          where: {
            state: 'READY',
            muxAssetId: { not: null },
            protectedPlaybackRef: { not: null },
          },
          orderBy: [{ readyAt: 'desc' }, { id: 'desc' }],
          select: {
            id: true,
            protectedPlaybackRef: true,
            captionTracks: {
              where: { status: 'READY' },
              orderBy: [{ languageCode: 'asc' }, { id: 'asc' }],
              select: {
                id: true,
                languageCode: true,
                displayLabel: true,
              },
            },
          },
        },
      },
    });
    if (!episode?.protectedPlaybackRef) return null;
    const mediaAsset = episode.mediaIngestionJobs.find(
      (job) => job.protectedPlaybackRef === episode.protectedPlaybackRef,
    );
    if (!mediaAsset) return null;
    return {
      profileId,
      titleId: episode.season.seriesId,
      episodeId: episode.id,
      provider: 'MUX',
      protectedPlaybackId: episode.protectedPlaybackRef,
      mediaAssetId: mediaAsset.id,
      subtitleTracks: mediaAsset.captionTracks.map((track) => ({
        id: track.id,
        mediaAssetId: mediaAsset.id,
        languageCode: track.languageCode,
        displayLabel: track.displayLabel,
      })),
    };
  }
}
