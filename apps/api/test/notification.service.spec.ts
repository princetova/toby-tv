import "reflect-metadata";
import { randomUUID } from "node:crypto";
import { describe, expect, it, vi } from "vitest";

import type { AdminIdentity } from "../src/admin/domain/admin.models.js";
import { AdminGuard } from "../src/admin/presentation/admin.guard.js";
import type { FirebaseIdentity } from "../src/auth/domain/auth.models.js";
import { AccessTokenGuard } from "../src/auth/presentation/access-token.guard.js";
import { PrismaChatRequestStore } from "../src/chat-requests/prisma-chat-request.store.js";
import { PrismaCommentRepository } from "../src/comments/infrastructure/prisma-comment.repository.js";
import { ApiHttpException } from "../src/common/http/api-http.exception.js";
import { NoStoreInterceptor } from "../src/common/http/no-store.interceptor.js";
import {
  AnnouncementController,
  NotificationController,
} from "../src/notifications/notification.controller.js";
import { NotificationService } from "../src/notifications/notification.service.js";
import type { PrismaService } from "../src/prisma/prisma.service.js";

const profileId = randomUUID();
const publicId = randomUUID();
const notificationId = randomUUID();
const titleId = randomUUID();
const commentId = randomUUID();
const episodeId = randomUUID();
const requestId = randomUUID();
const identity: FirebaseIdentity = {
  uid: "firebase-fixture",
  email: "fixture@example.test",
  emailVerified: true,
};
const superAdmin: AdminIdentity = {
  id: randomUUID(),
  userId: randomUUID(),
  role: "SUPER_ADMIN",
};

function row(overrides: Record<string, unknown> = {}) {
  return {
    id: notificationId,
    type: "COMMENT_REPLY",
    title: "New reply",
    body: "replied to your comment.",
    readAt: null,
    createdAt: new Date("2026-09-04T10:00:00Z"),
    titleId,
    episodeId: null,
    commentId,
    actor: {
      publicId: randomUUID(),
      name: "Current viewer name",
      avatarKey: null,
      user: { status: "ACTIVE" },
    },
    comment: { moderationState: "VISIBLE" },
    chatRequest: null,
    catalogueTitle: {
      slug: "demo-movie",
      kind: "MOVIE",
      publicationState: "PUBLISHED",
      availableFrom: null,
      availableUntil: null,
      rightsEvidence: [],
    },
    episode: null,
    ...overrides,
  };
}

function setup(rows = [row()]) {
  const tx = {
    notification: {
      findMany: vi.fn(async () => rows),
      count: vi.fn(async () => 3),
      updateMany: vi.fn(async () => ({ count: 1 })),
      createMany: vi.fn(async ({ data }: { data: unknown[] }) => ({
        count: data.length,
      })),
    },
    viewingProfile: {
      findFirst: vi.fn(async () => ({ id: profileId, publicId })),
      findMany: vi.fn(async () => [{ id: profileId }, { id: randomUUID() }]),
    },
    user: { findFirst: vi.fn(async () => ({ id: superAdmin.userId })) },
    pushNotificationDevice: {
      upsert: vi.fn(async () => ({})),
      deleteMany: vi.fn(async () => ({ count: 1 })),
    },
    adminAuditEvent: { create: vi.fn(async () => ({})) },
  };
  const prisma = {
    ...tx,
    $transaction: vi.fn(async (operation: (value: typeof tx) => unknown) =>
      operation(tx),
    ),
  };
  return {
    tx,
    prisma,
    service: new NotificationService(prisma as unknown as PrismaService),
  };
}

describe("Notification Center V1", () => {
  it("protects viewer and announcement routes with the existing server guards", () => {
    expect(Reflect.getMetadata("__guards__", NotificationController)).toEqual([
      AccessTokenGuard,
    ]);
    expect(Reflect.getMetadata("__guards__", AnnouncementController)).toEqual([
      AccessTokenGuard,
      AdminGuard,
    ]);
    expect(
      Reflect.getMetadata("__interceptors__", NotificationController),
    ).toContain(NoStoreInterceptor);
  });

  it("lists only the resolved recipient with bounded newest-first pagination", async () => {
    const { service, tx } = setup([row(), row({ id: randomUUID() })]);
    const page = await service.list(identity, { limit: 1 });
    expect(page.items).toHaveLength(1);
    expect(page.nextCursor).toBeTypeOf("string");
    expect(tx.notification.findMany).toHaveBeenCalledWith(
      expect.objectContaining({
        where: { recipientProfileId: profileId },
        orderBy: [{ createdAt: "desc" }, { id: "desc" }],
        take: 2,
      }),
    );
  });

  it("returns safe current actor presentation and no private identity fields", async () => {
    const { service } = setup();
    const item = (await service.list(identity, { limit: 20 })).items[0]!;
    expect(item.actor).toEqual(
      expect.objectContaining({ displayName: "Current viewer name" }),
    );
    expect(item.actor).not.toHaveProperty("id");
    expect(item.actor).not.toHaveProperty("firebaseUid");
    expect(item.actor).not.toHaveProperty("email");
  });

  it("makes deleted/moderated comment and cancelled request references non-actionable", async () => {
    const { service: moderated } = setup([
      row({ comment: { moderationState: "MODERATED" } }),
    ]);
    expect(
      (await moderated.list(identity, { limit: 20 })).items[0]!.action,
    ).toBeNull();
    const { service: cancelled } = setup([
      row({
        type: "CHAT_REQUEST_RECEIVED",
        comment: null,
        catalogueTitle: null,
        chatRequest: { status: "CANCELLED" },
      }),
    ]);
    expect(
      (await cancelled.list(identity, { limit: 20 })).items[0]!.action,
    ).toBeNull();
  });

  it("presents message notifications without message text and deep-links by safe public profile", async () => {
    const { service } = setup([
      row({
        type: "MESSAGE_RECEIVED",
        title: "New message",
        body: "sent you a message.",
        titleId: null,
        commentId: null,
        comment: null,
        catalogueTitle: null,
      }),
    ]);
    const item = (await service.list(identity, { limit: 20 })).items[0]!;
    expect(item.action).toEqual({
      kind: "PRIVATE_CONVERSATION",
      publicProfileId: item.actor!.publicProfileId,
      titleId: null,
      titleSlug: null,
      episodeId: null,
      seriesId: null,
      seriesSlug: null,
      seasonNumber: null,
      episodeNumber: null,
      commentId: null,
    });
    expect(JSON.stringify(item)).not.toContain("Reply body");
  });

  it("deep-links episode comment notifications to the visible episode context", async () => {
    const seriesId = randomUUID();
    const { service } = setup([
      row({
        titleId: null,
        catalogueTitle: null,
        episodeId,
        episode: {
          id: episodeId,
          episodeNumber: 1,
          publicationState: "PUBLISHED",
          availableFrom: null,
          availableUntil: null,
          season: {
            id: randomUUID(),
            seasonNumber: 1,
            publicationState: "PUBLISHED",
            availableFrom: null,
            availableUntil: null,
            series: {
              id: seriesId,
              slug: "blue-lock",
              kind: "SERIES",
              publicationState: "PUBLISHED",
              availableFrom: null,
              availableUntil: null,
              rightsEvidence: [
                {
                  reviewStatus: "APPROVED",
                  validFrom: new Date("2026-01-01T00:00:00Z"),
                  validUntil: null,
                },
              ],
            },
          },
        },
      }),
    ]);

    expect((await service.list(identity, { limit: 20 })).items[0]!.action).toEqual(
      expect.objectContaining({
        kind: "EPISODE_COMMENTS",
        episodeId,
        seriesId,
        seriesSlug: "blue-lock",
        seasonNumber: 1,
        episodeNumber: 1,
      }),
    );
  });

  it.each([
    ["MOVIE", "MOVIE_DETAILS"],
    ["SERIES", "SERIES_DETAILS"],
  ] as const)(
    "presents an actionable released %s notification without an actor",
    async (kind, actionKind) => {
      const { service } = setup([
        row({
          type: "TITLE_RELEASED",
          title: "The Crown is now available",
          body: "You asked us to remind you.",
          actor: null,
          comment: null,
          catalogueTitle: {
            slug: "the-crown",
            kind,
            publicationState: "PUBLISHED",
            availableFrom: null,
            availableUntil: null,
            rightsEvidence: [
              {
                reviewStatus: "APPROVED",
                validFrom: new Date("2026-01-01T00:00:00Z"),
                validUntil: null,
              },
            ],
          },
        }),
      ]);

      expect((await service.list(identity, { limit: 20 })).items[0]).toEqual(
        expect.objectContaining({
          actor: null,
          action: expect.objectContaining({
            kind: actionKind,
            titleSlug: "the-crown",
          }),
        }),
      );
    },
  );

  it("uses a separate recipient-scoped unread count without loading the feed", async () => {
    const { service, tx } = setup();
    await expect(service.unreadCount(identity)).resolves.toEqual({ count: 3 });
    expect(tx.notification.count).toHaveBeenCalledWith({
      where: { recipientProfileId: profileId, readAt: null },
    });
    expect(tx.notification.findMany).not.toHaveBeenCalled();
  });

  it("marks one notification only for its resolved owner", async () => {
    const { service, tx } = setup();
    await expect(service.markRead(identity, notificationId)).resolves.toEqual({
      read: true,
    });
    expect(tx.notification.updateMany).toHaveBeenCalledWith(
      expect.objectContaining({
        where: { id: notificationId, recipientProfileId: profileId },
      }),
    );
  });

  it("does not allow another profile to mark a notification read", async () => {
    const { service, tx } = setup();
    tx.notification.updateMany.mockResolvedValueOnce({ count: 0 });
    await expect(
      service.markRead(identity, notificationId),
    ).rejects.toMatchObject({
      code: "NOTIFICATION_UNAVAILABLE",
      status: 404,
    });
  });

  it("marks all unread rows for only the resolved profile", async () => {
    const { service, tx } = setup();
    await expect(service.markAllRead(identity)).resolves.toEqual({
      readCount: 1,
    });
    expect(tx.notification.updateMany).toHaveBeenCalledWith({
      where: { recipientProfileId: profileId, readAt: null },
      data: { readAt: expect.any(Date) },
    });
  });

  it("registers the device token against the authenticated account without exposing it", async () => {
    const { service, tx } = setup();
    const token = "fcm-device-token-with-safe-test-length";
    await expect(
      service.registerDevice(identity, token, "ANDROID"),
    ).resolves.toEqual({ registered: true });
    expect(tx.pushNotificationDevice.upsert).toHaveBeenCalledWith({
      where: { token },
      create: expect.objectContaining({
        userId: superAdmin.userId,
        token,
        platform: "ANDROID",
      }),
      update: expect.objectContaining({
        userId: superAdmin.userId,
        platform: "ANDROID",
      }),
    });
  });

  it("unregisters only the current account device token", async () => {
    const { service, tx } = setup();
    const token = "fcm-device-token-with-safe-test-length";
    await expect(service.unregisterDevice(identity, token)).resolves.toEqual({
      registered: false,
    });
    expect(tx.pushNotificationDevice.deleteMany).toHaveBeenCalledWith({
      where: { token, userId: superAdmin.userId },
    });
  });

  it("materializes one broadcast row per active profile in one createMany and audits it", async () => {
    const { service, tx } = setup();
    await expect(
      service.announce(superAdmin, "New movie", "Available now."),
    ).resolves.toEqual(expect.objectContaining({ recipientCount: 2 }));
    expect(tx.notification.createMany).toHaveBeenCalledTimes(1);
    expect(tx.adminAuditEvent.create).toHaveBeenCalledWith(
      expect.objectContaining({
        data: expect.objectContaining({
          action: "SYSTEM_ANNOUNCEMENT_PUBLISHED",
        }),
      }),
    );
  });

  it("rejects announcement publication by non-super-admin roles", async () => {
    const { service, tx } = setup();
    await expect(
      service.announce(
        { ...superAdmin, role: "CONTENT_ADMIN" },
        "Title",
        "Body",
      ),
    ).rejects.toMatchObject({ code: "FORBIDDEN", status: 403 });
    expect(tx.notification.createMany).not.toHaveBeenCalled();
  });

  it("rejects an unverified or unavailable viewer without leaking profile state", async () => {
    const { service, tx } = setup();
    await expect(
      service.unreadCount({ ...identity, emailVerified: false }),
    ).rejects.toBeInstanceOf(ApiHttpException);
    tx.viewingProfile.findFirst.mockResolvedValueOnce(null as never);
    await expect(service.unreadCount(identity)).rejects.toMatchObject({
      code: "FORBIDDEN",
    });
  });

  it("rejects a cursor issued for another profile", async () => {
    const { service } = setup();
    const cursor = Buffer.from(
      JSON.stringify({
        owner: randomUUID(),
        id: notificationId,
        at: new Date().toISOString(),
      }),
    ).toString("base64url");
    await expect(
      service.list(identity, { limit: 20, cursor }),
    ).rejects.toMatchObject({
      code: "INVALID_CURSOR",
      status: 400,
    });
  });
});

describe("social notification event transactions", () => {
  it("creates one recipient notification in the chat-request creation transaction", async () => {
    const requestInternalId = randomUUID();
    const transaction = {
      $executeRaw: vi.fn(async () => 1),
      profileBlock: { count: vi.fn(async () => 0) },
      chatRequest: {
        create: vi.fn(async () => ({ id: requestInternalId, requestId })),
      },
      notification: { create: vi.fn(async () => ({ id: notificationId })) },
    };
    const prisma = {
      $transaction: vi.fn(
        async (operation: (value: typeof transaction) => unknown) =>
          operation(transaction),
      ),
    };
    const store = new PrismaChatRequestStore(
      prisma as unknown as PrismaService,
    );
    await expect(
      store.create(profileId, randomUUID(), new Date()),
    ).resolves.toBe(true);
    expect(transaction.notification.create).toHaveBeenCalledTimes(1);
    expect(transaction.notification.create).toHaveBeenCalledWith(
      expect.objectContaining({
        data: expect.objectContaining({
          type: "CHAT_REQUEST_RECEIVED",
          deduplicationKey: `chat-request-received:${requestId}`,
        }),
      }),
    );
  });

  it("accepts atomically, closes the stale request notification, and notifies its sender", async () => {
    const transaction = {
      $executeRaw: vi.fn(async () => 1),
      profileBlock: { count: vi.fn(async () => 0) },
      chatRequest: {
        findUnique: vi.fn(async () => ({
          id: randomUUID(),
          senderId: profileId,
          recipientId: randomUUID(),
        })),
        updateMany: vi.fn(async () => ({ count: 1 })),
      },
      notification: {
        updateMany: vi.fn(async () => ({ count: 1 })),
        create: vi.fn(async () => ({ id: notificationId })),
      },
    };
    const prisma = {
      $transaction: vi.fn(
        async (operation: (value: typeof transaction) => unknown) =>
          operation(transaction),
      ),
    };
    const store = new PrismaChatRequestStore(
      prisma as unknown as PrismaService,
    );
    await expect(
      store.transition(requestId, "ACCEPTED", new Date()),
    ).resolves.toBe(true);
    expect(transaction.notification.updateMany).toHaveBeenCalledTimes(1);
    expect(transaction.notification.create).toHaveBeenCalledWith(
      expect.objectContaining({
        data: expect.objectContaining({ type: "CHAT_REQUEST_ACCEPTED" }),
      }),
    );
  });

  it("creates a reply and its recipient notification atomically without exposing text", async () => {
    const actorId = randomUUID();
    const recipientId = randomUUID();
    const created = {
      id: commentId,
      titleId,
      profileId: actorId,
      parentCommentId: randomUUID(),
      body: "Reply body",
      moderationState: "VISIBLE",
      editedAt: null,
      createdAt: new Date(),
      updatedAt: new Date(),
      profile: {
        publicId: randomUUID(),
        name: "Actor",
        avatarKey: null,
      },
      likes: [],
      _count: { likes: 0, replies: 0 },
    };
    const transaction = {
      comment: { create: vi.fn(async () => created) },
      notification: { upsert: vi.fn(async () => ({ id: notificationId })) },
    };
    const prisma = {
      $transaction: vi.fn(
        async (operation: (value: typeof transaction) => unknown) =>
          operation(transaction),
      ),
    };
    const repository = new PrismaCommentRepository(
      prisma as unknown as PrismaService,
    );
    await repository.create({
      target: { kind: "MOVIE", titleId },
      profileId: actorId,
      parentCommentId: created.parentCommentId,
      body: created.body,
      notificationRecipientProfileId: recipientId,
    });
    expect(transaction.notification.upsert).toHaveBeenCalledWith(
      expect.objectContaining({
        create: expect.objectContaining({
          recipientProfileId: recipientId,
          type: "COMMENT_REPLY",
          body: "replied to your comment.",
        }),
      }),
    );
  });

  it("deduplicates comment-like notifications and never notifies a self-like", async () => {
    const actorId = randomUUID();
    const recipientId = randomUUID();
    const mapped = {
      id: commentId,
      titleId,
      profileId: actorId,
      parentCommentId: null,
      body: "Comment",
      moderationState: "VISIBLE",
      editedAt: null,
      createdAt: new Date(),
      updatedAt: new Date(),
      profile: { publicId: randomUUID(), name: "Actor", avatarKey: null },
      likes: [{ profileId: actorId }],
      _count: { likes: 1, replies: 0 },
    };
    const transaction = {
      commentLike: { upsert: vi.fn(async () => ({})), deleteMany: vi.fn() },
      notification: { upsert: vi.fn(async () => ({ id: notificationId })) },
    };
    const prisma = {
      $transaction: vi.fn(
        async (operation: (value: typeof transaction) => unknown) =>
          operation(transaction),
      ),
      comment: { findUnique: vi.fn(async () => mapped) },
    };
    const repository = new PrismaCommentRepository(
      prisma as unknown as PrismaService,
    );
    await repository.setLike({
      commentId,
      viewerProfileId: actorId,
      liked: true,
      target: { kind: "MOVIE", titleId },
      notificationRecipientProfileId: recipientId,
    });
    expect(transaction.notification.upsert).toHaveBeenCalledWith(
      expect.objectContaining({
        where: {
          deduplicationKey: `comment-like:${actorId}:${commentId}`,
        },
      }),
    );
    transaction.notification.upsert.mockClear();
    await repository.setLike({
      commentId,
      viewerProfileId: actorId,
      liked: true,
      target: { kind: "MOVIE", titleId },
      notificationRecipientProfileId: actorId,
    });
    expect(transaction.notification.upsert).not.toHaveBeenCalled();
  });
});
