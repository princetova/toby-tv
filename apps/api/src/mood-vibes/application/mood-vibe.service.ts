import { Inject, Injectable } from '@nestjs/common';

import type { FirebaseIdentity } from '../../auth/domain/auth.models.js';
import { hasAdminCapability, type AdminIdentity } from '../../admin/domain/admin.models.js';
import { viewerTitleVisibility } from '../../catalogue/infrastructure/catalogue-visibility.js';
import { resolveCatalogueArtwork } from '../../catalogue/infrastructure/catalogue-artwork.mapper.js';
import { ApiHttpException } from '../../common/http/api-http.exception.js';
import { APP_CONFIG, type AppConfig } from '../../config/app-config.js';
import { Prisma } from '../../generated/prisma/client.js';
import {
  MUX_PLAYBACK_SIGNER,
  type MuxPlaybackSigner,
} from '../../playback/domain/playback.ports.js';
import { PrismaService } from '../../prisma/prisma.service.js';
import type {
  AdminMoodVibePresentation,
  AdminTitleMoodVibes,
  MoodVibeTitleCursor,
  ViewerMoodVibePresentation,
} from '../domain/mood-vibe.models.js';

const maximumVibes = 100;
const vocabularyLockKey = 'mood-vibe:vocabulary';
const uuidPattern =
  /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;

type MoodVibeRow = {
  id: string;
  emoji: string;
  label: string;
  description: string | null;
  enabled: boolean;
  displayOrder: number;
  createdAt: Date;
  updatedAt: Date;
};

@Injectable()
export class MoodVibeService {
  constructor(
    private readonly prisma: PrismaService,
    @Inject(MUX_PLAYBACK_SIGNER)
    private readonly signer: MuxPlaybackSigner,
    @Inject(APP_CONFIG) private readonly config: AppConfig,
  ) {}

  async enabledVocabulary(
    identity: FirebaseIdentity,
  ): Promise<ViewerMoodVibePresentation[]> {
    await this.viewer(identity);
    return this.viewerVocabulary();
  }

  async titleVibes(
    identity: FirebaseIdentity,
    titleId: string,
  ): Promise<ViewerMoodVibePresentation[]> {
    await this.viewer(identity);
    await this.visibleTitle(titleId);
    const assignments = await this.prisma.titleMoodVibe.findMany({
      where: { titleId, vibe: { enabled: true } },
      orderBy: [{ vibe: { displayOrder: 'asc' } }, { vibeId: 'asc' }],
      take: maximumVibes,
      select: { vibe: true },
    });
    return assignments.map(({ vibe }) => this.viewerVibe(vibe));
  }

  async browseTitles(
    identity: FirebaseIdentity,
    vibeId: string,
    input: { readonly limit: number; readonly cursor?: string },
  ) {
    await this.viewer(identity);
    const vibe = await this.prisma.moodVibe.findFirst({
      where: { id: vibeId, enabled: true },
    });
    if (!vibe) {
      throw new ApiHttpException(
        'MOOD_VIBE_NOT_AVAILABLE',
        'This Mood & Vibe is not available.',
        404,
      );
    }

    const after = input.cursor ? this.decodeCursor(input.cursor) : null;
    const now = new Date();
    const rows = await this.prisma.catalogueTitle.findMany({
      where: {
        kind: 'MOVIE',
        playbackProvider: 'MUX',
        protectedPlaybackRef: { not: null },
        AND: [
          viewerTitleVisibility(now),
          ...(after
            ? [
                {
                  OR: [
                    { releaseYear: { lt: after.releaseYear } },
                    { releaseYear: after.releaseYear, id: { gt: after.id } },
                  ],
                },
              ]
            : []),
        ],
        moodVibes: { some: { vibeId } },
        mediaIngestionJobs: {
          some: {
            state: 'READY',
            muxAssetId: { not: null },
            protectedPlaybackRef: { not: null },
          },
        },
      },
      orderBy: [{ releaseYear: 'desc' }, { id: 'asc' }],
      take: input.limit + 1,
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
      },
    });
    const page = rows.slice(0, input.limit);
    const last = page.at(-1);
    return {
      vibe: this.viewerVibe(vibe),
      items: page.map((row) => {
        const artwork = resolveCatalogueArtwork(
          row,
          this.signer,
          this.config,
          now,
        );
        return {
          id: row.id,
          kind: row.kind,
          title: row.title,
          slug: row.slug,
          synopsis: row.synopsis,
          releaseYear: row.releaseYear,
          maturityRating: row.maturityRating,
          runtimeMinutes: row.runtimeMinutes,
          ...artwork,
          playbackAvailable: true,
          licenceName: row.licenceName,
          attributionText: row.attributionText,
          rightsSourceUrl: row.rightsSourceUrl,
          availableFrom: row.availableFrom,
          availableUntil: row.availableUntil,
          genres: row.genres
            .map(({ genre }) => genre)
            .sort((left, right) => left.name.localeCompare(right.name)),
        };
      }),
      nextCursor:
        rows.length > input.limit && last
          ? this.encodeCursor({ releaseYear: last.releaseYear, id: last.id })
          : null,
    };
  }

  async adminVocabulary(
    actor: AdminIdentity,
  ): Promise<AdminMoodVibePresentation[]> {
    this.requireAdmin(actor);
    return this.allVocabulary();
  }

  async create(
    actor: AdminIdentity,
    input: {
      emoji: string;
      label: string;
      description?: string;
      enabled?: boolean;
      displayOrder?: number;
    },
  ): Promise<AdminMoodVibePresentation> {
    this.requireAdmin(actor);
    try {
      return await this.prisma.$transaction(async (tx) => {
        await this.lockVocabulary(tx);
        if ((await tx.moodVibe.count()) >= maximumVibes) {
          throw new ApiHttpException(
            'MOOD_VIBE_LIMIT',
            'The Mood & Vibe vocabulary has reached its limit.',
            409,
          );
        }
        const latest = await tx.moodVibe.findFirst({
          orderBy: [{ displayOrder: 'desc' }, { id: 'desc' }],
          select: { displayOrder: true },
        });
        const vibe = await tx.moodVibe.create({
          data: {
            emoji: input.emoji.trim(),
            label: input.label.trim(),
            description: this.description(input.description),
            enabled: input.enabled ?? true,
            displayOrder: input.displayOrder ?? (latest?.displayOrder ?? 0) + 10,
          },
        });
        await this.audit(tx, actor.id, vibe.id, 'MOOD_VIBE_CREATED', {
          label: vibe.label,
        });
        return this.adminVibe(vibe);
      });
    } catch (error) {
      this.translateUnique(error);
    }
  }

  async update(
    actor: AdminIdentity,
    vibeId: string,
    input: {
      emoji?: string;
      label?: string;
      description?: string | null;
      enabled?: boolean;
      displayOrder?: number;
    },
  ): Promise<AdminMoodVibePresentation> {
    this.requireAdmin(actor);
    try {
      return await this.prisma.$transaction(async (tx) => {
        await this.lockVocabulary(tx);
        const existing = await tx.moodVibe.findUnique({ where: { id: vibeId } });
        if (!existing) this.notFound();
        const vibe = await tx.moodVibe.update({
          where: { id: vibeId },
          data: {
            ...(input.emoji == null ? {} : { emoji: input.emoji.trim() }),
            ...(input.label == null ? {} : { label: input.label.trim() }),
            ...(input.description === undefined
              ? {}
              : { description: this.description(input.description) }),
            ...(input.enabled == null ? {} : { enabled: input.enabled }),
            ...(input.displayOrder == null
              ? {}
              : { displayOrder: input.displayOrder }),
          },
        });
        await this.audit(tx, actor.id, vibe.id, 'MOOD_VIBE_UPDATED', {
          changedFields: Object.keys(input),
        });
        return this.adminVibe(vibe);
      });
    } catch (error) {
      this.translateUnique(error);
    }
  }

  async adminTitle(
    actor: AdminIdentity,
    titleId: string,
  ): Promise<AdminTitleMoodVibes> {
    this.requireAdmin(actor);
    await this.adminTitleExists(titleId);
    return this.adminTitleState(titleId);
  }

  async replaceTitle(
    actor: AdminIdentity,
    titleId: string,
    vibeIds: readonly string[],
  ): Promise<AdminTitleMoodVibes> {
    this.requireAdmin(actor);
    const desiredIds = [...new Set(vibeIds)];
    if (desiredIds.length !== vibeIds.length) {
      throw new ApiHttpException(
        'MOOD_VIBE_DUPLICATE_ASSIGNMENT',
        'Choose each Mood & Vibe once.',
        422,
      );
    }
    if (desiredIds.length > maximumVibes) {
      throw new ApiHttpException(
        'MOOD_VIBE_ASSIGNMENT_LIMIT',
        'Too many Mood & Vibe assignments were supplied.',
        422,
      );
    }

    await this.prisma.$transaction(async (tx) => {
      await this.lockVocabulary(tx);
      await tx.$executeRaw(
        Prisma.sql`SELECT pg_advisory_xact_lock(hashtextextended(${`mood-vibe:title:${titleId}`}, 0))`,
      );
      if ((await tx.catalogueTitle.count({ where: { id: titleId } })) !== 1) {
        this.titleNotFound();
      }
      const existing = await tx.titleMoodVibe.findMany({
        where: { titleId },
        select: { vibeId: true },
      });
      const existingIds = new Set(existing.map(({ vibeId }) => vibeId));
      const additions = desiredIds.filter((id) => !existingIds.has(id));
      if (additions.length > 0) {
        const enabledCount = await tx.moodVibe.count({
          where: { id: { in: additions }, enabled: true },
        });
        if (enabledCount !== additions.length) {
          throw new ApiHttpException(
            'MOOD_VIBE_UNAVAILABLE',
            'One or more Mood & Vibe selections are unavailable.',
            409,
          );
        }
      }
      const removals = [...existingIds].filter((id) => !desiredIds.includes(id));
      if (removals.length > 0) {
        await tx.titleMoodVibe.deleteMany({
          where: { titleId, vibeId: { in: removals } },
        });
      }
      if (additions.length > 0) {
        await tx.titleMoodVibe.createMany({
          data: additions.map((vibeId) => ({ titleId, vibeId })),
          skipDuplicates: true,
        });
      }
      if (additions.length > 0 || removals.length > 0) {
        await this.audit(tx, actor.id, titleId, 'TITLE_MOOD_VIBES_REPLACED', {
          addedVibeIds: additions,
          removedVibeIds: removals,
        });
      }
    });
    return this.adminTitleState(titleId);
  }

  private viewerVocabulary(): Promise<ViewerMoodVibePresentation[]> {
    return this.prisma.moodVibe
      .findMany({
        where: { enabled: true },
        orderBy: [{ displayOrder: 'asc' }, { id: 'asc' }],
        take: maximumVibes,
      })
      .then((rows) => rows.map((row) => this.viewerVibe(row)));
  }

  private allVocabulary(): Promise<AdminMoodVibePresentation[]> {
    return this.prisma.moodVibe
      .findMany({
        orderBy: [{ displayOrder: 'asc' }, { id: 'asc' }],
        take: maximumVibes,
      })
      .then((rows) => rows.map((row) => this.adminVibe(row)));
  }

  private async adminTitleState(titleId: string): Promise<AdminTitleMoodVibes> {
    const [vocabulary, assignments] = await Promise.all([
      this.allVocabulary(),
      this.prisma.titleMoodVibe.findMany({
        where: { titleId },
        orderBy: [{ vibe: { displayOrder: 'asc' } }, { vibeId: 'asc' }],
        take: maximumVibes,
        select: { vibeId: true },
      }),
    ]);
    return {
      titleId,
      vocabulary,
      selectedVibeIds: assignments.map(({ vibeId }) => vibeId),
    };
  }

  private async viewer(identity: FirebaseIdentity) {
    if (!identity.emailVerified) {
      throw new ApiHttpException(
        'EMAIL_NOT_VERIFIED',
        'Verify your email before continuing.',
        403,
      );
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
      throw new ApiHttpException(
        'VIEWING_PROFILE_REQUIRED',
        'A viewing profile is required.',
        403,
      );
    }
    return profile;
  }

  private async visibleTitle(titleId: string): Promise<void> {
    const visible = await this.prisma.catalogueTitle.count({
      where: { id: titleId, AND: [viewerTitleVisibility(new Date())] },
    });
    if (visible !== 1) {
      throw new ApiHttpException(
        'CONTENT_NOT_AVAILABLE',
        'This title is not available.',
        404,
      );
    }
  }

  private async adminTitleExists(titleId: string): Promise<void> {
    if ((await this.prisma.catalogueTitle.count({ where: { id: titleId } })) !== 1) {
      this.titleNotFound();
    }
  }

  private viewerVibe(row: MoodVibeRow): ViewerMoodVibePresentation {
    return {
      id: row.id,
      emoji: row.emoji,
      label: row.label,
      description: row.description,
      displayOrder: row.displayOrder,
    };
  }

  private adminVibe(row: MoodVibeRow): AdminMoodVibePresentation {
    return { ...this.viewerVibe(row), enabled: row.enabled, createdAt: row.createdAt, updatedAt: row.updatedAt };
  }

  private description(value: string | null | undefined): string | null {
    const normalized = value?.trim();
    return normalized ? normalized : null;
  }

  private encodeCursor(cursor: MoodVibeTitleCursor): string {
    return Buffer.from(JSON.stringify(cursor), 'utf8').toString('base64url');
  }

  private decodeCursor(value: string): MoodVibeTitleCursor {
    try {
      const decoded = JSON.parse(
        Buffer.from(value, 'base64url').toString('utf8'),
      ) as Partial<MoodVibeTitleCursor>;
      if (
        !Number.isInteger(decoded.releaseYear) ||
        decoded.releaseYear! < 1888 ||
        decoded.releaseYear! > 2200 ||
        typeof decoded.id !== 'string' ||
        !uuidPattern.test(decoded.id)
      ) {
        throw new Error('INVALID_CURSOR');
      }
      return { releaseYear: decoded.releaseYear!, id: decoded.id };
    } catch {
      throw new ApiHttpException(
        'INVALID_MOOD_VIBE_CURSOR',
        'The Mood & Vibe page cursor is invalid.',
        400,
      );
    }
  }

  private requireAdmin(actor: AdminIdentity): void {
    if (!hasAdminCapability(actor.role, 'MANAGE_DISCOVERY_METADATA')) {
      throw new ApiHttpException(
        'FORBIDDEN',
        'You do not have permission to perform this action.',
        403,
      );
    }
  }

  private lockVocabulary(tx: Prisma.TransactionClient) {
    return tx.$executeRaw(
      Prisma.sql`SELECT pg_advisory_xact_lock(hashtextextended(${vocabularyLockKey}, 0))`,
    );
  }

  private translateUnique(error: unknown): never {
    if (error instanceof ApiHttpException) throw error;
    if (error instanceof Prisma.PrismaClientKnownRequestError && error.code === 'P2002') {
      throw new ApiHttpException(
        'MOOD_VIBE_EXISTS',
        'A Mood & Vibe definition with that label already exists.',
        409,
      );
    }
    throw error;
  }

  private notFound(): never {
    throw new ApiHttpException(
      'MOOD_VIBE_NOT_FOUND',
      'The Mood & Vibe definition was not found.',
      404,
    );
  }

  private titleNotFound(): never {
    throw new ApiHttpException('TITLE_NOT_FOUND', 'The catalogue title was not found.', 404);
  }

  private audit(
    tx: Prisma.TransactionClient,
    actorAdminId: string,
    entityId: string,
    action: string,
    details: Prisma.InputJsonObject,
  ) {
    return tx.adminAuditEvent.create({
      data: {
        actorAdminId,
        action,
        entityType: action === 'TITLE_MOOD_VIBES_REPLACED' ? 'CATALOGUE_TITLE' : 'MOOD_VIBE',
        entityId,
        details,
      },
    });
  }
}
