import { Injectable } from "@nestjs/common";
import { randomUUID } from "node:crypto";

import type { AdminIdentity } from "../admin/domain/admin.models.js";
import { hasAdminCapability } from "../admin/domain/admin.models.js";
import type { FirebaseIdentity } from "../auth/domain/auth.models.js";
import { ApiHttpException } from "../common/http/api-http.exception.js";
import type { PushPlatform } from "../generated/prisma/client.js";
import { PrismaService } from "../prisma/prisma.service.js";
import type { NotificationPageInput } from "./notification.models.js";

const uuid =
  /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;
const activeUser = {
  status: "ACTIVE" as const,
  emailVerifiedAt: { not: null },
  firebaseUid: { not: null },
};

@Injectable()
export class NotificationService {
  constructor(private readonly prisma: PrismaService) {}

  async list(identity: FirebaseIdentity, input: NotificationPageInput) {
    const viewer = await this.viewer(identity);
    if (!Number.isInteger(input.limit) || input.limit < 1 || input.limit > 50) {
      throw new ApiHttpException(
        "INVALID_PAGE",
        "Invalid notification page.",
        400,
      );
    }
    let after: { id: string; createdAt: Date } | undefined;
    if (input.cursor) after = this.decodeCursor(input.cursor, viewer.publicId);
    const rows = await this.prisma.notification.findMany({
      where: {
        recipientProfileId: viewer.id,
        ...(after
          ? {
              OR: [
                { createdAt: { lt: after.createdAt } },
                { createdAt: after.createdAt, id: { lt: after.id } },
              ],
            }
          : {}),
      },
      orderBy: [{ createdAt: "desc" }, { id: "desc" }],
      take: input.limit + 1,
      select: {
        id: true,
        type: true,
        title: true,
        body: true,
        readAt: true,
        createdAt: true,
        titleId: true,
        episodeId: true,
        commentId: true,
        actor: {
          select: {
            publicId: true,
            name: true,
            avatarKey: true,
            user: { select: { status: true } },
          },
        },
        comment: { select: { moderationState: true } },
        chatRequest: { select: { status: true } },
        catalogueTitle: {
          select: {
            slug: true,
            kind: true,
            publicationState: true,
            availableFrom: true,
            availableUntil: true,
            rightsEvidence: {
              select: {
                reviewStatus: true,
                validFrom: true,
                validUntil: true,
              },
            },
          },
        },
        episode: {
          select: {
            id: true,
            episodeNumber: true,
            publicationState: true,
            availableFrom: true,
            availableUntil: true,
            season: {
              select: {
                id: true,
                seasonNumber: true,
                publicationState: true,
                availableFrom: true,
                availableUntil: true,
                series: {
                  select: {
                    id: true,
                    slug: true,
                    kind: true,
                    publicationState: true,
                    availableFrom: true,
                    availableUntil: true,
                    rightsEvidence: {
                      select: {
                        reviewStatus: true,
                        validFrom: true,
                        validUntil: true,
                      },
                    },
                  },
                },
              },
            },
          },
        },
      },
    });
    const items = rows.slice(0, input.limit);
    const last = items.at(-1);
    return {
      items: items.map((row) => this.present(row)),
      nextCursor:
        rows.length > input.limit && last
          ? Buffer.from(
              JSON.stringify({
                owner: viewer.publicId,
                id: last.id,
                at: last.createdAt.toISOString(),
              }),
            ).toString("base64url")
          : null,
    };
  }

  async unreadCount(identity: FirebaseIdentity) {
    const viewer = await this.viewer(identity);
    const count = await this.prisma.notification.count({
      where: { recipientProfileId: viewer.id, readAt: null },
    });
    return { count };
  }

  async markRead(identity: FirebaseIdentity, notificationId: string) {
    const viewer = await this.viewer(identity);
    if (!uuid.test(notificationId)) this.unavailable();
    const result = await this.prisma.notification.updateMany({
      where: { id: notificationId, recipientProfileId: viewer.id },
      data: { readAt: new Date() },
    });
    if (result.count === 0) this.unavailable();
    return { read: true };
  }

  async markAllRead(identity: FirebaseIdentity) {
    const viewer = await this.viewer(identity);
    const result = await this.prisma.notification.updateMany({
      where: { recipientProfileId: viewer.id, readAt: null },
      data: { readAt: new Date() },
    });
    return { readCount: result.count };
  }

  async registerDevice(
    identity: FirebaseIdentity,
    token: string,
    platform: PushPlatform,
  ) {
    const account = await this.account(identity);
    const now = new Date();
    await this.prisma.pushNotificationDevice.upsert({
      where: { token },
      create: {
        userId: account.id,
        token,
        platform,
        lastSeenAt: now,
      },
      update: {
        userId: account.id,
        platform,
        lastSeenAt: now,
      },
    });
    return { registered: true };
  }

  async unregisterDevice(identity: FirebaseIdentity, token: string) {
    const account = await this.account(identity);
    await this.prisma.pushNotificationDevice.deleteMany({
      where: { token, userId: account.id },
    });
    return { registered: false };
  }

  async announce(actor: AdminIdentity, title: string, body: string) {
    if (!hasAdminCapability(actor.role, "PUBLISH_NOTIFICATIONS")) {
      throw new ApiHttpException("FORBIDDEN", "Access is forbidden.", 403);
    }
    const normalizedTitle = title.trim();
    const normalizedBody = body.trim();
    if (!normalizedTitle || !normalizedBody) {
      throw new ApiHttpException(
        "INVALID_ANNOUNCEMENT",
        "Enter a title and message.",
        400,
      );
    }
    const batchId = randomUUID();
    const profiles = await this.prisma.viewingProfile.findMany({
      where: { user: activeUser },
      select: { id: true },
    });
    return this.prisma.$transaction(async (tx) => {
      const created = await tx.notification.createMany({
        data: profiles.map((profile) => ({
          recipientProfileId: profile.id,
          type: "SYSTEM_ANNOUNCEMENT" as const,
          title: normalizedTitle,
          body: normalizedBody,
          deduplicationKey: `announcement:${batchId}:${profile.id}`,
        })),
        skipDuplicates: true,
      });
      await tx.adminAuditEvent.create({
        data: {
          actorAdminId: actor.id,
          action: "SYSTEM_ANNOUNCEMENT_PUBLISHED",
          entityType: "ANNOUNCEMENT",
          entityId: batchId,
          details: { recipientCount: created.count },
        },
      });
      return { announcementId: batchId, recipientCount: created.count };
    });
  }

  private async viewer(identity: FirebaseIdentity) {
    if (!identity.emailVerified) {
      throw new ApiHttpException("FORBIDDEN", "Access is forbidden.", 403);
    }
    const profile = await this.prisma.viewingProfile.findFirst({
      where: { user: { ...activeUser, firebaseUid: identity.uid } },
      select: { id: true, publicId: true },
    });
    if (!profile)
      throw new ApiHttpException("FORBIDDEN", "Access is forbidden.", 403);
    return profile;
  }

  private async account(identity: FirebaseIdentity) {
    if (!identity.emailVerified) {
      throw new ApiHttpException("FORBIDDEN", "Access is forbidden.", 403);
    }
    const account = await this.prisma.user.findFirst({
      where: { ...activeUser, firebaseUid: identity.uid },
      select: { id: true },
    });
    if (!account) {
      throw new ApiHttpException("FORBIDDEN", "Access is forbidden.", 403);
    }
    return account;
  }

  private present(row: {
    id: string;
    type: string;
    title: string;
    body: string;
    readAt: Date | null;
    createdAt: Date;
    titleId: string | null;
    episodeId: string | null;
    commentId: string | null;
    actor: {
      publicId: string;
      name: string;
      avatarKey: string | null;
      user: { status: string };
    } | null;
    comment: { moderationState: string } | null;
    chatRequest: { status: string } | null;
    catalogueTitle: {
      slug: string;
      kind: string;
      publicationState: string;
      availableFrom: Date | null;
      availableUntil: Date | null;
      rightsEvidence: readonly {
        reviewStatus: string;
        validFrom: Date;
        validUntil: Date | null;
      }[];
    } | null;
    episode: {
      id: string;
      episodeNumber: number;
      publicationState: string;
      availableFrom: Date | null;
      availableUntil: Date | null;
      season: {
        id: string;
        seasonNumber: number;
        publicationState: string;
        availableFrom: Date | null;
        availableUntil: Date | null;
        series: {
          id: string;
          slug: string;
          kind: string;
          publicationState: string;
          availableFrom: Date | null;
          availableUntil: Date | null;
          rightsEvidence: readonly {
            reviewStatus: string;
            validFrom: Date;
            validUntil: Date | null;
          }[];
        };
      };
    } | null;
  }) {
    const actor = row.actor?.user.status === "ACTIVE" ? row.actor : null;
    const now = new Date();
    const titleVisible =
      row.catalogueTitle?.kind === "MOVIE" &&
      row.catalogueTitle.publicationState === "PUBLISHED" &&
      (!row.catalogueTitle.availableFrom ||
        row.catalogueTitle.availableFrom <= now) &&
      (!row.catalogueTitle.availableUntil ||
        row.catalogueTitle.availableUntil > now);
    const releasedTitleVisible =
      row.type === "TITLE_RELEASED" &&
      isVisibleReleasedTitle(row.catalogueTitle, now);
    const episodeVisible = isVisibleEpisode(row.episode, now);
    const actionable =
      row.type === "CHAT_REQUEST_RECEIVED"
        ? row.chatRequest?.status === "PENDING"
        : row.type === "CHAT_REQUEST_ACCEPTED"
          ? row.chatRequest?.status === "ACCEPTED"
          : row.type === "COMMENT_REPLY" || row.type === "COMMENT_LIKE"
            ? row.comment?.moderationState === "VISIBLE" &&
              (titleVisible || episodeVisible)
            : row.type === "TITLE_RELEASED"
              ? releasedTitleVisible
            : row.type === "MESSAGE_RECEIVED"
              ? actor !== null
            : false;
    return {
      id: row.id,
      type: row.type,
      title: row.title,
      body: row.body,
      read: row.readAt !== null,
      createdAt: row.createdAt,
      actor: actor
        ? {
            publicProfileId: actor.publicId,
            displayName: actor.name,
            avatarRef: actor.avatarKey,
          }
        : null,
      action: actionable
        ? {
            kind:
              row.type === "TITLE_RELEASED"
                ? row.catalogueTitle?.kind === "SERIES"
                  ? "SERIES_DETAILS"
                  : "MOVIE_DETAILS"
                : row.type === "CHAT_REQUEST_RECEIVED"
                ? "CHAT_REQUESTS"
                : row.type === "CHAT_REQUEST_ACCEPTED"
                  ? "PUBLIC_PROFILE"
                  : row.type === "MESSAGE_RECEIVED"
                    ? "PRIVATE_CONVERSATION"
                  : titleVisible
                    ? "MOVIE_COMMENTS"
                    : "EPISODE_COMMENTS",
            publicProfileId: actor?.publicId ?? null,
            titleId: row.titleId,
            titleSlug: row.catalogueTitle?.slug ?? null,
            episodeId: row.episodeId,
            seriesId: row.episode?.season.series.id ?? null,
            seriesSlug: row.episode?.season.series.slug ?? null,
            seasonNumber: row.episode?.season.seasonNumber ?? null,
            episodeNumber: row.episode?.episodeNumber ?? null,
            commentId: row.commentId,
          }
        : null,
    };
  }

  private decodeCursor(value: string, owner: string) {
    try {
      if (value.length > 512) throw new Error();
      const decoded = JSON.parse(
        Buffer.from(value, "base64url").toString("utf8"),
      ) as Record<string, unknown>;
      if (
        decoded.owner !== owner ||
        typeof decoded.id !== "string" ||
        !uuid.test(decoded.id) ||
        typeof decoded.at !== "string"
      )
        throw new Error();
      const createdAt = new Date(decoded.at);
      if (!Number.isFinite(createdAt.getTime())) throw new Error();
      return { id: decoded.id, createdAt };
    } catch {
      throw new ApiHttpException(
        "INVALID_CURSOR",
        "Invalid notification page.",
        400,
      );
    }
  }

  private unavailable(): never {
    throw new ApiHttpException(
      "NOTIFICATION_UNAVAILABLE",
      "This notification is unavailable.",
      404,
    );
  }
}

function isVisibleReleasedTitle(
  title: {
    publicationState: string;
    availableFrom: Date | null;
    availableUntil: Date | null;
    rightsEvidence: readonly {
      reviewStatus: string;
      validFrom: Date;
      validUntil: Date | null;
    }[];
  } | null,
  now: Date,
): boolean {
  return Boolean(
    title &&
      title.publicationState === "PUBLISHED" &&
      available(title.availableFrom, title.availableUntil, now) &&
      title.rightsEvidence.some(
        (rights) =>
          rights.reviewStatus === "APPROVED" &&
          rights.validFrom <= now &&
          (!rights.validUntil || rights.validUntil > now),
      ),
  );
}

function isVisibleEpisode(
  episode: {
    publicationState: string;
    availableFrom: Date | null;
    availableUntil: Date | null;
    season: {
      publicationState: string;
      availableFrom: Date | null;
      availableUntil: Date | null;
      series: {
        kind: string;
        publicationState: string;
        availableFrom: Date | null;
        availableUntil: Date | null;
        rightsEvidence: readonly {
          reviewStatus: string;
          validFrom: Date;
          validUntil: Date | null;
        }[];
      };
    };
  } | null,
  now: Date,
): boolean {
  if (!episode || episode.publicationState !== "PUBLISHED") return false;
  if (!available(episode.availableFrom, episode.availableUntil, now)) return false;
  if (episode.season.publicationState !== "PUBLISHED") return false;
  if (!available(episode.season.availableFrom, episode.season.availableUntil, now)) {
    return false;
  }
  const series = episode.season.series;
  return (
    series.kind === "SERIES" &&
    series.publicationState === "PUBLISHED" &&
    available(series.availableFrom, series.availableUntil, now) &&
    series.rightsEvidence.some(
      (rights) =>
        rights.reviewStatus === "APPROVED" &&
        rights.validFrom <= now &&
        (!rights.validUntil || rights.validUntil > now),
    )
  );
}

function available(
  availableFrom: Date | null,
  availableUntil: Date | null,
  now: Date,
): boolean {
  return (!availableFrom || availableFrom <= now) &&
    (!availableUntil || availableUntil > now);
}
