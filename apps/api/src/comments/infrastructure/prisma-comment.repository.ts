import { Injectable } from "@nestjs/common";

import { viewerTitleVisibility } from "../../catalogue/infrastructure/catalogue-visibility.js";
import { Prisma } from "../../generated/prisma/client.js";
import { PrismaService } from "../../prisma/prisma.service.js";
import type {
  CommentPage,
  CommentReportReason,
  CommentRecordTarget,
  CommentTarget,
  ViewerComment,
  ViewerProfileContext,
} from "../domain/comment.models.js";
import type {
  CommentRepository,
  ListCommentsInput,
  ListRepliesInput,
} from "../domain/comment.ports.js";

const readableStates = ["VISIBLE", "DELETED"] as const;

const commentSelect = (viewerProfileId: string) =>
  ({
    id: true,
    titleId: true,
    episodeId: true,
    parentCommentId: true,
    body: true,
    mediaType: true,
    mediaSource: true,
    mediaId: true,
    mediaPreviewRef: true,
    mediaRef: true,
    mediaWidth: true,
    mediaHeight: true,
    mediaAltText: true,
    moderationState: true,
    editedAt: true,
    createdAt: true,
    updatedAt: true,
    profileId: true,
    profile: {
      select: { publicId: true, name: true, avatarKey: true },
    },
    likes: {
      where: { profileId: viewerProfileId },
      select: { profileId: true },
      take: 1,
    },
    _count: {
      select: {
        likes: true,
        replies: {
          where: { moderationState: { in: [...readableStates] } },
        },
      },
    },
  }) satisfies Prisma.CommentSelect;

type CommentRow = Prisma.CommentGetPayload<{
  select: ReturnType<typeof commentSelect>;
}>;

@Injectable()
export class PrismaCommentRepository implements CommentRepository {
  constructor(private readonly prisma: PrismaService) {}

  async findViewer(firebaseUid: string): Promise<ViewerProfileContext | null> {
    return this.prisma.viewingProfile
      .findFirst({
        where: {
          user: {
            firebaseUid,
            status: "ACTIVE",
            emailVerifiedAt: { not: null },
          },
        },
        select: { id: true },
      })
      .then((profile) => (profile ? { profileId: profile.id } : null));
  }

  async isVisibleMovie(titleId: string, now: Date): Promise<boolean> {
    return (
      (await this.prisma.catalogueTitle.count({
        where: {
          id: titleId,
          kind: "MOVIE",
          AND: [viewerTitleVisibility(now)],
        },
      })) === 1
    );
  }

  async isVisibleEpisode(episodeId: string, now: Date): Promise<boolean> {
    return (
      (await this.prisma.catalogueEpisode.count({
        where: {
          id: episodeId,
          AND: [episodeVisibility(now)],
        },
      })) === 1
    );
  }

  async findVisibleTarget(
    commentId: string,
    now: Date,
  ): Promise<CommentRecordTarget | null> {
    return this.prisma.comment.findFirst({
      where: {
        id: commentId,
        OR: [
          { title: { is: { kind: "MOVIE", AND: [viewerTitleVisibility(now)] } } },
          { episode: { is: episodeVisibility(now) } },
        ],
      },
      select: {
        id: true,
        titleId: true,
        episodeId: true,
        profileId: true,
        parentCommentId: true,
        moderationState: true,
        mediaType: true,
      },
    }).then((target) => {
      if (!target) return null;
      return {
        id: target.id,
        target: target.titleId
          ? { kind: "MOVIE", titleId: target.titleId }
          : { kind: "EPISODE", episodeId: target.episodeId! },
        profileId: target.profileId,
        parentCommentId: target.parentCommentId,
        moderationState: target.moderationState,
        hasMedia: target.mediaType !== null,
      };
    });
  }

  async listTopLevel(input: ListCommentsInput): Promise<CommentPage> {
    const where = {
      ...(input.target.kind === "MOVIE"
        ? { titleId: input.target.titleId }
        : { episodeId: input.target.episodeId }),
      parentCommentId: null,
      moderationState: { in: [...readableStates] },
    } satisfies Prisma.CommentWhereInput;
    const orderBy: Prisma.CommentOrderByWithRelationInput[] =
      input.sort === "TOP"
        ? [
            { likes: { _count: "desc" } },
            { replies: { _count: "desc" } },
            { createdAt: "desc" },
            { id: "asc" },
          ]
        : [{ createdAt: "desc" }, { id: "asc" }];
    const [rows, totalCount] = await this.prisma.$transaction([
      this.prisma.comment.findMany({
        where,
        orderBy,
        ...(input.afterId ? { cursor: { id: input.afterId }, skip: 1 } : {}),
        take: input.limit + 1,
        select: commentSelect(input.viewerProfileId),
      }),
      this.prisma.comment.count({ where }),
    ]);
    return page(rows, input.limit, input.viewerProfileId, totalCount);
  }

  async listReplies(input: ListRepliesInput): Promise<CommentPage> {
    const rows = await this.prisma.comment.findMany({
      where: {
        parentCommentId: input.parentCommentId,
        moderationState: { in: [...readableStates] },
      },
      orderBy: [{ createdAt: "desc" }, { id: "asc" }],
      ...(input.afterId ? { cursor: { id: input.afterId }, skip: 1 } : {}),
      take: input.limit + 1,
      select: commentSelect(input.viewerProfileId),
    });
    return page(rows, input.limit, input.viewerProfileId);
  }

  async create(input: {
    readonly target: CommentTarget;
    readonly profileId: string;
    readonly parentCommentId: string | null;
    readonly body: string;
    readonly media?: import("../domain/comment.models.js").CommentMediaPresentation | null;
    readonly notificationRecipientProfileId?: string;
  }): Promise<ViewerComment> {
    const row = await this.prisma.$transaction(async (transaction) => {
      const created = await transaction.comment.create({
        data: {
          ...(input.target.kind === "MOVIE"
            ? { titleId: input.target.titleId }
            : { episodeId: input.target.episodeId }),
          profileId: input.profileId,
          parentCommentId: input.parentCommentId,
          body: input.body,
          ...(input.media
            ? {
                mediaType: input.media.type,
                mediaSource: input.media.source,
                mediaId: input.media.mediaId,
                mediaPreviewRef: input.media.previewRef,
                mediaRef: input.media.mediaRef,
                mediaWidth: input.media.width,
                mediaHeight: input.media.height,
                mediaAltText: input.media.altText ?? null,
              }
            : {}),
        },
        select: commentSelect(input.profileId),
      });
      if (
        input.parentCommentId &&
        input.notificationRecipientProfileId &&
        input.notificationRecipientProfileId !== input.profileId
      ) {
        await transaction.notification.upsert({
          where: { deduplicationKey: `comment-reply:${created.id}` },
          create: {
            recipientProfileId: input.notificationRecipientProfileId,
            actorProfileId: input.profileId,
            type: "COMMENT_REPLY",
            title: "New reply",
            body: "replied to your comment.",
            ...(input.target.kind === "MOVIE"
              ? { titleId: input.target.titleId }
              : { episodeId: input.target.episodeId }),
            commentId: created.id,
            deduplicationKey: `comment-reply:${created.id}`,
          },
          update: {},
          select: { id: true },
        });
      }
      return created;
    });
    return mapComment(row, input.profileId);
  }

  async update(input: {
    readonly commentId: string;
    readonly viewerProfileId: string;
    readonly body: string;
    readonly removeMedia: boolean;
    readonly editedAt: Date;
  }): Promise<ViewerComment | null> {
    const result = await this.prisma.comment.updateMany({
      where: {
        id: input.commentId,
        profileId: input.viewerProfileId,
        moderationState: "VISIBLE",
      },
      data: {
        body: input.body,
        editedAt: input.editedAt,
        ...(input.removeMedia
          ? {
              mediaType: null,
              mediaSource: null,
              mediaId: null,
              mediaPreviewRef: null,
              mediaRef: null,
              mediaWidth: null,
              mediaHeight: null,
              mediaAltText: null,
            }
          : {}),
      },
    });
    return result.count === 0
      ? null
      : this.findMapped(input.commentId, input.viewerProfileId);
  }

  async softDelete(input: {
    readonly commentId: string;
    readonly viewerProfileId: string;
  }): Promise<ViewerComment | null> {
    const result = await this.prisma.comment.updateMany({
      where: {
        id: input.commentId,
        profileId: input.viewerProfileId,
        moderationState: "VISIBLE",
      },
      data: {
        body: "",
        mediaType: null,
        mediaSource: null,
        mediaId: null,
        mediaPreviewRef: null,
        mediaRef: null,
        mediaWidth: null,
        mediaHeight: null,
        mediaAltText: null,
        moderationState: "DELETED",
        editedAt: null,
      },
    });
    return result.count === 0
      ? null
      : this.findMapped(input.commentId, input.viewerProfileId);
  }

  async setLike(input: {
    readonly commentId: string;
    readonly viewerProfileId: string;
    readonly liked: boolean;
    readonly target?: CommentTarget;
    readonly notificationRecipientProfileId?: string;
  }): Promise<ViewerComment | null> {
    await this.prisma.$transaction(async (transaction) => {
      if (input.liked) {
        await transaction.commentLike.upsert({
          where: {
            commentId_profileId: {
              commentId: input.commentId,
              profileId: input.viewerProfileId,
            },
          },
          create: {
            commentId: input.commentId,
            profileId: input.viewerProfileId,
          },
          update: {},
        });
        if (
          input.target &&
          input.notificationRecipientProfileId &&
          input.notificationRecipientProfileId !== input.viewerProfileId
        ) {
          await transaction.notification.upsert({
            where: {
              deduplicationKey: `comment-like:${input.viewerProfileId}:${input.commentId}`,
            },
            create: {
              recipientProfileId: input.notificationRecipientProfileId,
              actorProfileId: input.viewerProfileId,
              type: "COMMENT_LIKE",
              title: "Comment liked",
              body: "liked your comment.",
              ...(input.target.kind === "MOVIE"
                ? { titleId: input.target.titleId }
                : { episodeId: input.target.episodeId }),
              commentId: input.commentId,
              deduplicationKey: `comment-like:${input.viewerProfileId}:${input.commentId}`,
            },
            update: {},
            select: { id: true },
          });
        }
      } else {
        await transaction.commentLike.deleteMany({
          where: {
            commentId: input.commentId,
            profileId: input.viewerProfileId,
          },
        });
      }
    });
    return this.findMapped(input.commentId, input.viewerProfileId);
  }

  async report(input: {
    readonly commentId: string;
    readonly reportingProfileId: string;
    readonly reason: CommentReportReason;
  }): Promise<void> {
    await this.prisma.commentReport.upsert({
      where: {
        commentId_reportingProfileId: {
          commentId: input.commentId,
          reportingProfileId: input.reportingProfileId,
        },
      },
      create: {
        commentId: input.commentId,
        reportingProfileId: input.reportingProfileId,
        reason: input.reason,
      },
      update: {},
    });
  }

  private async findMapped(
    commentId: string,
    viewerProfileId: string,
  ): Promise<ViewerComment | null> {
    const row = await this.prisma.comment.findUnique({
      where: { id: commentId },
      select: commentSelect(viewerProfileId),
    });
    return row ? mapComment(row, viewerProfileId) : null;
  }
}

function page(
  rows: readonly CommentRow[],
  limit: number,
  viewerProfileId: string,
  totalCount?: number,
): CommentPage {
  return {
    items: rows.slice(0, limit).map((row) => mapComment(row, viewerProfileId)),
    hasMore: rows.length > limit,
    ...(totalCount === undefined ? {} : { totalCount }),
  };
}

function mapComment(row: CommentRow, viewerProfileId: string): ViewerComment {
  const deleted = row.moderationState !== "VISIBLE";
  return {
    id: row.id,
    titleId: row.titleId,
    episodeId: row.episodeId,
    parentCommentId: row.parentCommentId,
    body: deleted
      ? row.moderationState === "DELETED"
        ? "Comment deleted"
        : "Comment unavailable"
      : row.body,
    media:
      !deleted &&
      row.mediaType !== null &&
      row.mediaSource !== null &&
      row.mediaId !== null &&
      row.mediaPreviewRef !== null &&
      row.mediaRef !== null &&
      row.mediaWidth !== null &&
      row.mediaHeight !== null
        ? {
            type: row.mediaType,
            source: row.mediaSource,
            mediaId: row.mediaId,
            previewRef: row.mediaPreviewRef,
            mediaRef: row.mediaRef,
            width: row.mediaWidth,
            height: row.mediaHeight,
            ...(row.mediaAltText ? { altText: row.mediaAltText } : {}),
          }
        : null,
    author: {
      publicProfileId: deleted ? null : row.profile.publicId,
      displayName: deleted ? "Former viewer" : row.profile.name,
      avatarRef: deleted ? null : row.profile.avatarKey,
    },
    createdAt: row.createdAt,
    updatedAt: row.updatedAt,
    edited: !deleted && row.editedAt !== null,
    deleted,
    likeCount: row._count.likes,
    replyCount: row._count.replies,
    likedByViewer: row.likes.length > 0,
    ownedByViewer: row.profileId === viewerProfileId,
  };
}

function episodeVisibility(now: Date): Prisma.CatalogueEpisodeWhereInput {
  const available = {
    AND: [
      { OR: [{ availableFrom: null }, { availableFrom: { lte: now } }] },
      { OR: [{ availableUntil: null }, { availableUntil: { gt: now } }] },
    ],
  };
  return {
    publicationState: "PUBLISHED",
    ...available,
    season: {
      is: {
        publicationState: "PUBLISHED",
        ...available,
        series: {
          is: {
            kind: "SERIES",
            AND: [viewerTitleVisibility(now)],
          },
        },
      },
    },
  };
}
