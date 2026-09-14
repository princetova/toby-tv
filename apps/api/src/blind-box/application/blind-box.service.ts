import { randomInt, randomUUID } from 'node:crypto';

import { Inject, Injectable } from '@nestjs/common';

import type { FirebaseIdentity } from '../../auth/domain/auth.models.js';
import { resolveCatalogueArtwork } from '../../catalogue/infrastructure/catalogue-artwork.mapper.js';
import { viewerTitleVisibility } from '../../catalogue/infrastructure/catalogue-visibility.js';
import { ApiHttpException } from '../../common/http/api-http.exception.js';
import { APP_CONFIG, type AppConfig } from '../../config/app-config.js';
import { Prisma } from '../../generated/prisma/client.js';
import {
  MUX_PLAYBACK_SIGNER,
  type MuxPlaybackSigner,
} from '../../playback/domain/playback.ports.js';
import { PrismaService } from '../../prisma/prisma.service.js';
import {
  blindBoxMoodVibeIds,
  type BlindBoxMood,
  type BlindBoxPickPresentation,
} from '../domain/blind-box.models.js';

const recentPickLimit = 10;
const candidateWindow = 64;

interface CandidateRow {
  id: string;
  kind: 'MOVIE';
  title: string;
  slug: string;
  synopsis: string;
  releaseYear: number;
  maturityRating: string;
  runtimeMinutes: number | null;
  posterRef: string | null;
  backdropRef: string | null;
  playbackProvider: 'MUX' | null;
  protectedPlaybackRef: string | null;
  licenceName: string | null;
  attributionText: string | null;
  rightsSourceUrl: string | null;
  availableFrom: Date | null;
  availableUntil: Date | null;
  customArtwork: readonly { type: 'POSTER' | 'BACKDROP'; publicRef: string }[];
  genres: readonly { genre: { name: string; slug: string } }[];
  mediaIngestionJobs: readonly { protectedPlaybackRef: string | null }[];
  watchProgress: readonly { completed: boolean }[];
}

@Injectable()
export class BlindBoxService {
  constructor(
    private readonly prisma: PrismaService,
    @Inject(MUX_PLAYBACK_SIGNER)
    private readonly signer: MuxPlaybackSigner,
    @Inject(APP_CONFIG) private readonly config: AppConfig,
  ) {}

  async pick(
    identity: FirebaseIdentity,
    mood: BlindBoxMood,
  ): Promise<BlindBoxPickPresentation> {
    const profile = await this.viewer(identity);
    const now = new Date();
    const selected = await this.prisma.$transaction(async (tx) => {
      await tx.$executeRaw(
        Prisma.sql`SELECT pg_advisory_xact_lock(hashtextextended(${`blind-box:${profile.id}`}, 0))`,
      );
      const recent = await tx.blindBoxPick.findMany({
        where: { profileId: profile.id },
        orderBy: [{ createdAt: 'desc' }, { id: 'desc' }],
        take: recentPickLimit,
        select: { titleId: true },
      });
      const candidates = await this.candidates(tx, profile.id, mood, now);
      const playable = candidates.filter(
        (candidate) =>
          candidate.protectedPlaybackRef !== null &&
          candidate.mediaIngestionJobs.some(
            (job) =>
              job.protectedPlaybackRef === candidate.protectedPlaybackRef,
          ),
      );
      const recentIds = new Set(recent.map((item) => item.titleId));
      const unfinished = playable.filter(
        (candidate) => candidate.watchProgress[0]?.completed !== true,
      );
      const tier = unfinished.filter((candidate) => !recentIds.has(candidate.id));
      const pool = tier.length > 0 ? tier : unfinished.length > 0 ? unfinished : playable;
      if (pool.length === 0) return null;
      const candidate = pool[randomInt(pool.length)]!;
      await tx.blindBoxPick.create({
        data: { profileId: profile.id, titleId: candidate.id, mood },
      });
      const retained = await tx.blindBoxPick.findMany({
        where: { profileId: profile.id },
        orderBy: [{ createdAt: 'desc' }, { id: 'desc' }],
        take: recentPickLimit,
        select: { id: true },
      });
      await tx.blindBoxPick.deleteMany({
        where: {
          profileId: profile.id,
          id: { notIn: retained.map((item) => item.id) },
        },
      });
      return candidate;
    });
    return { mood, item: selected ? this.presentation(selected, now) : null };
  }

  private async candidates(
    tx: Prisma.TransactionClient,
    profileId: string,
    mood: BlindBoxMood,
    now: Date,
  ): Promise<CandidateRow[]> {
    const pivot = randomUUID();
    const vibeIds = blindBoxMoodVibeIds[mood];
    const base: Prisma.CatalogueTitleWhereInput = {
      kind: 'MOVIE',
      playbackProvider: 'MUX',
      protectedPlaybackRef: { not: null },
      AND: [viewerTitleVisibility(now)],
      mediaIngestionJobs: {
        some: {
          state: 'READY',
          muxAssetId: { not: null },
          protectedPlaybackRef: { not: null },
        },
      },
      ...(vibeIds.length === 0
        ? {}
        : {
            moodVibes: {
              some: {
                vibeId: { in: [...vibeIds] },
                vibe: { enabled: true },
              },
            },
          }),
    };
    const query = (id: Prisma.UuidFilter<'CatalogueTitle'>) =>
      tx.catalogueTitle.findMany({
        where: { ...base, id },
        orderBy: { id: 'asc' },
        take: candidateWindow,
        select: {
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
          licenceName: true,
          attributionText: true,
          rightsSourceUrl: true,
          availableFrom: true,
          availableUntil: true,
          customArtwork: { select: { type: true, publicRef: true } },
          genres: { select: { genre: { select: { name: true, slug: true } } } },
          mediaIngestionJobs: {
            where: {
              state: 'READY',
              muxAssetId: { not: null },
              protectedPlaybackRef: { not: null },
            },
            orderBy: [{ readyAt: 'desc' }, { id: 'desc' }],
            take: 5,
            select: { protectedPlaybackRef: true },
          },
          watchProgress: {
            where: { profileId, episodeId: null },
            take: 1,
            select: { completed: true },
          },
        },
      });
    const after = (await query({ gte: pivot })) as CandidateRow[];
    if (after.length >= candidateWindow) return after;
    const before = (await query({ lt: pivot })) as CandidateRow[];
    return [...after, ...before.slice(0, candidateWindow - after.length)];
  }

  private presentation(candidate: CandidateRow, now: Date) {
    const artwork = resolveCatalogueArtwork(candidate, this.signer, this.config, now);
    return {
      id: candidate.id,
      kind: 'MOVIE' as const,
      title: candidate.title,
      slug: candidate.slug,
      synopsis: candidate.synopsis,
      releaseYear: candidate.releaseYear,
      maturityRating: candidate.maturityRating,
      runtimeMinutes: candidate.runtimeMinutes,
      ...artwork,
      playbackAvailable: true as const,
      licenceName: candidate.licenceName,
      attributionText: candidate.attributionText,
      rightsSourceUrl: candidate.rightsSourceUrl,
      availableFrom: candidate.availableFrom,
      availableUntil: candidate.availableUntil,
      genres: candidate.genres
        .map(({ genre }) => genre)
        .sort((left, right) => left.name.localeCompare(right.name)),
    };
  }

  private async viewer(identity: FirebaseIdentity) {
    if (!identity.emailVerified) {
      throw new ApiHttpException('EMAIL_NOT_VERIFIED', 'Verify your email before continuing.', 403);
    }
    const profile = await this.prisma.viewingProfile.findFirst({
      where: {
        user: {
          firebaseUid: identity.uid,
          status: 'ACTIVE',
          emailVerifiedAt: { not: null },
        },
      },
      select: { id: true },
    });
    if (!profile) {
      throw new ApiHttpException('VIEWING_PROFILE_REQUIRED', 'A viewing profile is required.', 403);
    }
    return profile;
  }
}
