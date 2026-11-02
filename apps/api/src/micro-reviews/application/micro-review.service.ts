import { Injectable } from '@nestjs/common';

import type { FirebaseIdentity } from '../../auth/domain/auth.models.js';
import { hasAdminCapability, type AdminIdentity } from '../../admin/domain/admin.models.js';
import {
  viewerEpisodeVisibility,
  viewerTitleVisibility,
} from '../../catalogue/infrastructure/catalogue-visibility.js';
import { ApiHttpException } from '../../common/http/api-http.exception.js';
import { Prisma } from '../../generated/prisma/client.js';
import { PrismaService } from '../../prisma/prisma.service.js';
import type {
  MicroReviewAggregate,
  MicroReviewTagPresentation,
  MovieMicroReviewSummary,
} from '../domain/micro-review.models.js';

const maximumSelections = 3;
const maximumTags = 100;
const minimumReviewersForPercentages = 3;
const minimumWatchSeconds = 10 * 60;
const minimumWatchRatio = 0.2;

type AggregateRow = {
  id: string;
  emoji: string;
  label: string;
  displayOrder: number;
  voteCount: number | bigint;
  reviewerCount: number | bigint;
};

@Injectable()
export class MicroReviewService {
  constructor(private readonly prisma: PrismaService) {}

  async activeTags(identity: FirebaseIdentity): Promise<MicroReviewTagPresentation[]> {
    await this.viewer(identity);
    return this.tags(true);
  }

  async summary(
    identity: FirebaseIdentity,
    titleId: string,
  ): Promise<MovieMicroReviewSummary> {
    const viewer = await this.viewer(identity);
    await this.visibleMovie(titleId);
    return this.summaryFor(viewer.id, titleId);
  }

  async replaceSelections(
    identity: FirebaseIdentity,
    titleId: string,
    tagIds: readonly string[],
  ): Promise<MovieMicroReviewSummary> {
    const normalized = [...new Set(tagIds)];
    if (normalized.length !== tagIds.length) {
      throw new ApiHttpException(
        'MICRO_REVIEW_DUPLICATE_TAG',
        'Choose each micro-review tag only once.',
        422,
      );
    }
    if (normalized.length > maximumSelections) {
      throw new ApiHttpException(
        'MICRO_REVIEW_SELECTION_LIMIT',
        'Choose up to three micro-review tags.',
        422,
      );
    }
    const viewer = await this.viewer(identity);
    await this.visibleMovie(titleId);
    if (normalized.length > 0) {
      await this.assertEligible(viewer.id, titleId);
    }

    await this.prisma.$transaction(async (tx) => {
      await tx.$executeRaw(
        Prisma.sql`SELECT pg_advisory_xact_lock(hashtextextended(${`micro-review:${viewer.id}:${titleId}`}, 0))`,
      );
      if (normalized.length > 0) {
        const activeCount = await tx.microReviewTag.count({
          where: { id: { in: normalized }, enabled: true },
        });
        if (activeCount !== normalized.length) {
          throw new ApiHttpException(
            'MICRO_REVIEW_TAG_UNAVAILABLE',
            'One or more selected tags are no longer available.',
            409,
          );
        }
      }
      await tx.movieMicroReviewSelection.deleteMany({
        where: { profileId: viewer.id, titleId },
      });
      if (normalized.length > 0) {
        await tx.movieMicroReviewSelection.createMany({
          data: normalized.map((tagId) => ({
            profileId: viewer.id,
            titleId,
            tagId,
          })),
          skipDuplicates: true,
        });
      }
    });
    return this.summaryFor(viewer.id, titleId);
  }

  /**
   * Episode reactions use the same tag vocabulary and summary contract as
   * movies, but their storage and visibility are deliberately episode-scoped.
   */
  async episodeSummary(
    identity: FirebaseIdentity,
    episodeId: string,
  ): Promise<MovieMicroReviewSummary> {
    const viewer = await this.viewer(identity);
    await this.visibleEpisode(episodeId);
    return this.episodeSummaryFor(viewer.id, episodeId);
  }

  async replaceEpisodeSelections(
    identity: FirebaseIdentity,
    episodeId: string,
    tagIds: readonly string[],
  ): Promise<MovieMicroReviewSummary> {
    const normalized = this.normalizedSelection(tagIds);
    const viewer = await this.viewer(identity);
    await this.visibleEpisode(episodeId);
    if (normalized.length > 0) {
      await this.assertEpisodeEligible(viewer.id, episodeId);
    }

    await this.prisma.$transaction(async (tx) => {
      await tx.$executeRaw(
        Prisma.sql`SELECT pg_advisory_xact_lock(hashtextextended(${`episode-micro-review:${viewer.id}:${episodeId}`}, 0))`,
      );
      await this.assertActiveTags(tx, normalized);
      await tx.episodeMicroReviewSelection.deleteMany({
        where: { profileId: viewer.id, episodeId },
      });
      if (normalized.length > 0) {
        await tx.episodeMicroReviewSelection.createMany({
          data: normalized.map((tagId) => ({
            profileId: viewer.id,
            episodeId,
            tagId,
          })),
          skipDuplicates: true,
        });
      }
    });
    return this.episodeSummaryFor(viewer.id, episodeId);
  }

  async adminTags(actor: AdminIdentity): Promise<MicroReviewTagPresentation[]> {
    this.requireAdmin(actor);
    return this.tags(false);
  }

  async createTag(
    actor: AdminIdentity,
    input: { emoji: string; label: string; displayOrder?: number; enabled?: boolean },
  ): Promise<MicroReviewTagPresentation> {
    this.requireAdmin(actor);
    const [count, latest] = await Promise.all([
      this.prisma.microReviewTag.count(),
      this.prisma.microReviewTag.findFirst({
        orderBy: [{ displayOrder: 'desc' }, { id: 'desc' }],
        select: { displayOrder: true },
      }),
    ]);
    if (count >= maximumTags) {
      throw new ApiHttpException(
        'MICRO_REVIEW_TAG_LIMIT',
        'The micro-review vocabulary has reached its limit.',
        409,
      );
    }
    try {
      return await this.prisma.$transaction(async (tx) => {
        const tag = await tx.microReviewTag.create({
          data: {
            emoji: input.emoji.trim(),
            label: input.label.trim(),
            enabled: input.enabled ?? true,
            displayOrder: input.displayOrder ?? (latest?.displayOrder ?? 0) + 10,
          },
        });
        await this.audit(tx, actor.id, tag.id, 'MICRO_REVIEW_TAG_CREATED', {
          label: tag.label,
        });
        return this.tag(tag);
      });
    } catch (error) {
      this.translateUnique(error);
    }
  }

  async updateTag(
    actor: AdminIdentity,
    tagId: string,
    input: {
      emoji?: string;
      label?: string;
      displayOrder?: number;
      enabled?: boolean;
    },
  ): Promise<MicroReviewTagPresentation> {
    this.requireAdmin(actor);
    try {
      return await this.prisma.$transaction(async (tx) => {
        const existing = await tx.microReviewTag.findUnique({ where: { id: tagId } });
        if (!existing) this.tagNotFound();
        const tag = await tx.microReviewTag.update({
          where: { id: tagId },
          data: {
            ...(input.emoji == null ? {} : { emoji: input.emoji.trim() }),
            ...(input.label == null ? {} : { label: input.label.trim() }),
            ...(input.displayOrder == null
              ? {}
              : { displayOrder: input.displayOrder }),
            ...(input.enabled == null ? {} : { enabled: input.enabled }),
          },
        });
        await this.audit(tx, actor.id, tag.id, 'MICRO_REVIEW_TAG_UPDATED', {
          changedFields: Object.keys(input),
        });
        return this.tag(tag);
      });
    } catch (error) {
      this.translateUnique(error);
    }
  }

  private async summaryFor(
    profileId: string,
    titleId: string,
  ): Promise<MovieMicroReviewSummary> {
    const [activeTags, selections, aggregates, eligible] = await Promise.all([
      this.tags(true),
      this.prisma.movieMicroReviewSelection.findMany({
        where: { profileId, titleId, tag: { enabled: true } },
        orderBy: [{ createdAt: 'asc' }, { id: 'asc' }],
        select: { tagId: true },
        take: maximumSelections,
      }),
      this.prisma.$queryRaw<AggregateRow[]>(Prisma.sql`
        SELECT
          tag."id",
          tag."emoji",
          tag."label",
          tag."display_order" AS "displayOrder",
          COUNT(selection."id")::int AS "voteCount",
          reviewer_total."reviewerCount"::int AS "reviewerCount"
        FROM "micro_review_tags" AS tag
        LEFT JOIN "movie_micro_review_selections" AS selection
          ON selection."tag_id" = tag."id"
          AND selection."title_id" = ${titleId}::uuid
        CROSS JOIN (
          SELECT COUNT(DISTINCT "profile_id") AS "reviewerCount"
          FROM "movie_micro_review_selections"
          WHERE "title_id" = ${titleId}::uuid
        ) AS reviewer_total
        WHERE tag."enabled" = true
        GROUP BY tag."id", reviewer_total."reviewerCount"
        ORDER BY COUNT(selection."id") DESC, tag."display_order" ASC, tag."id" ASC
        LIMIT 5
      `),
      this.isEligible(profileId, titleId),
    ]);
    const reviewerCount = Number(aggregates[0]?.reviewerCount ?? 0);
    const showPercentages = reviewerCount >= minimumReviewersForPercentages;
    const topTags: MicroReviewAggregate[] = aggregates
      .filter((row) => Number(row.voteCount) > 0)
      .map((row) => ({
        id: row.id,
        emoji: row.emoji,
        label: row.label,
        enabled: true,
        displayOrder: row.displayOrder,
        voteCount: Number(row.voteCount),
        percentage: showPercentages
          ? Math.round((Number(row.voteCount) * 100) / reviewerCount)
          : null,
      }));
    return {
      reviewerCount,
      showPercentages,
      eligible,
      activeTags,
      selectedTagIds: selections.map((selection) => selection.tagId),
      topTags,
    };
  }

  private async episodeSummaryFor(
    profileId: string,
    episodeId: string,
  ): Promise<MovieMicroReviewSummary> {
    const [activeTags, selections, aggregates, eligible] = await Promise.all([
      this.tags(true),
      this.prisma.episodeMicroReviewSelection.findMany({
        where: { profileId, episodeId, tag: { enabled: true } },
        orderBy: [{ createdAt: 'asc' }, { id: 'asc' }],
        take: maximumSelections,
        select: { tagId: true },
      }),
      this.prisma.$queryRaw<AggregateRow[]>(Prisma.sql`
        SELECT
          tag."id", tag."emoji", tag."label", tag."display_order" AS "displayOrder",
          COUNT(selection."id")::int AS "voteCount",
          reviewer_total."reviewerCount"::int AS "reviewerCount"
        FROM "micro_review_tags" AS tag
        LEFT JOIN "episode_micro_review_selections" AS selection
          ON selection."tag_id" = tag."id"
          AND selection."episode_id" = ${episodeId}::uuid
        CROSS JOIN (
          SELECT COUNT(DISTINCT "profile_id") AS "reviewerCount"
          FROM "episode_micro_review_selections"
          WHERE "episode_id" = ${episodeId}::uuid
        ) AS reviewer_total
        WHERE tag."enabled" = true
        GROUP BY tag."id", reviewer_total."reviewerCount"
        ORDER BY COUNT(selection."id") DESC, tag."display_order" ASC, tag."id" ASC
        LIMIT 5
      `),
      this.isEpisodeEligible(profileId, episodeId),
    ]);
    return this.presentation(activeTags, selections, aggregates, eligible);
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

  private async visibleMovie(titleId: string): Promise<void> {
    const visible = await this.prisma.catalogueTitle.count({
      where: {
        id: titleId,
        kind: 'MOVIE',
        AND: [viewerTitleVisibility(new Date())],
      },
    });
    if (visible !== 1) {
      throw new ApiHttpException(
        'CONTENT_NOT_AVAILABLE',
        'This title is not available.',
        404,
      );
    }
  }

  private async visibleEpisode(episodeId: string): Promise<void> {
    const visible = await this.prisma.catalogueEpisode.count({
      where: { id: episodeId, AND: [viewerEpisodeVisibility(new Date())] },
    });
    if (visible !== 1) {
      throw new ApiHttpException(
        'CONTENT_NOT_AVAILABLE',
        'This episode is not available.',
        404,
      );
    }
  }

  private async assertEligible(profileId: string, titleId: string) {
    if (!(await this.isEligible(profileId, titleId))) {
      throw new ApiHttpException(
        'MICRO_REVIEW_NOT_ELIGIBLE',
        'Watch at least 10 minutes or 20% of this movie before sharing your vibe.',
        403,
      );
    }
  }

  private async assertEpisodeEligible(profileId: string, episodeId: string) {
    if (!(await this.isEpisodeEligible(profileId, episodeId))) {
      throw new ApiHttpException(
        'MICRO_REVIEW_NOT_ELIGIBLE',
        'Watch at least 10 minutes or 20% of this episode before sharing your vibe.',
        403,
      );
    }
  }

  private async isEligible(profileId: string, titleId: string): Promise<boolean> {
    const progress = await this.prisma.watchProgress.findUnique({
      where: {
        profileId_contentKey: {
          profileId,
          contentKey: `title:${titleId}`,
        },
      },
      select: { positionSeconds: true, durationSeconds: true },
    });
    return Boolean(
      progress &&
        (progress.positionSeconds >= minimumWatchSeconds ||
          (progress.durationSeconds > 0 &&
            progress.positionSeconds / progress.durationSeconds >= minimumWatchRatio)),
    );
  }

  private async isEpisodeEligible(profileId: string, episodeId: string): Promise<boolean> {
    const progress = await this.prisma.watchProgress.findUnique({
      where: {
        profileId_contentKey: { profileId, contentKey: `episode:${episodeId}` },
      },
      select: { positionSeconds: true, durationSeconds: true },
    });
    return Boolean(
      progress &&
        (progress.positionSeconds >= minimumWatchSeconds ||
          (progress.durationSeconds > 0 &&
            progress.positionSeconds / progress.durationSeconds >= minimumWatchRatio)),
    );
  }

  private normalizedSelection(tagIds: readonly string[]): string[] {
    const normalized = [...new Set(tagIds)];
    if (normalized.length !== tagIds.length) {
      throw new ApiHttpException(
        'MICRO_REVIEW_DUPLICATE_TAG',
        'Choose each micro-review tag only once.',
        422,
      );
    }
    if (normalized.length > maximumSelections) {
      throw new ApiHttpException(
        'MICRO_REVIEW_SELECTION_LIMIT',
        'Choose up to three micro-review tags.',
        422,
      );
    }
    return normalized;
  }

  private async assertActiveTags(
    tx: Prisma.TransactionClient,
    tagIds: readonly string[],
  ): Promise<void> {
    if (tagIds.length === 0) return;
    const activeCount = await tx.microReviewTag.count({
      where: { id: { in: [...tagIds] }, enabled: true },
    });
    if (activeCount !== tagIds.length) {
      throw new ApiHttpException(
        'MICRO_REVIEW_TAG_UNAVAILABLE',
        'One or more selected tags are no longer available.',
        409,
      );
    }
  }

  private presentation(
    activeTags: readonly MicroReviewTagPresentation[],
    selections: readonly { readonly tagId: string }[],
    aggregates: readonly AggregateRow[],
    eligible: boolean,
  ): MovieMicroReviewSummary {
    const reviewerCount = Number(aggregates[0]?.reviewerCount ?? 0);
    const showPercentages = reviewerCount >= minimumReviewersForPercentages;
    const topTags: MicroReviewAggregate[] = aggregates
      .filter((row) => Number(row.voteCount) > 0)
      .map((row) => ({
        id: row.id,
        emoji: row.emoji,
        label: row.label,
        enabled: true,
        displayOrder: row.displayOrder,
        voteCount: Number(row.voteCount),
        percentage: showPercentages
          ? Math.round((Number(row.voteCount) * 100) / reviewerCount)
          : null,
      }));
    return {
      reviewerCount,
      showPercentages,
      eligible,
      activeTags,
      selectedTagIds: selections.map((selection) => selection.tagId),
      topTags,
    };
  }

  private tags(enabledOnly: boolean): Promise<MicroReviewTagPresentation[]> {
    return this.prisma.microReviewTag
      .findMany({
        where: enabledOnly ? { enabled: true } : undefined,
        orderBy: [{ displayOrder: 'asc' }, { id: 'asc' }],
        take: maximumTags,
      })
      .then((rows) => rows.map((row) => this.tag(row)));
  }

  private tag(row: {
    id: string;
    emoji: string;
    label: string;
    enabled: boolean;
    displayOrder: number;
  }): MicroReviewTagPresentation {
    return {
      id: row.id,
      emoji: row.emoji,
      label: row.label,
      enabled: row.enabled,
      displayOrder: row.displayOrder,
    };
  }

  private requireAdmin(actor: AdminIdentity) {
    if (!hasAdminCapability(actor.role, 'MANAGE_COMMUNITY_TAGS')) {
      throw new ApiHttpException(
        'FORBIDDEN',
        'You do not have permission to perform this action.',
        403,
      );
    }
  }

  private translateUnique(error: unknown): never {
    if (error instanceof ApiHttpException) throw error;
    if (error instanceof Prisma.PrismaClientKnownRequestError && error.code === 'P2002') {
      throw new ApiHttpException(
        'MICRO_REVIEW_TAG_EXISTS',
        'A micro-review tag with that label already exists.',
        409,
      );
    }
    throw error;
  }

  private tagNotFound(): never {
    throw new ApiHttpException(
      'MICRO_REVIEW_TAG_NOT_FOUND',
      'The micro-review tag was not found.',
      404,
    );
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
        entityType: 'MICRO_REVIEW_TAG',
        entityId,
        details,
      },
    });
  }
}
