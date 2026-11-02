import "reflect-metadata";
import { randomUUID } from "node:crypto";
import { describe, expect, it, vi } from "vitest";

import { PushNotificationDispatcher } from "../src/notifications/push-notification-dispatcher.js";
import type {
  PushNotificationGateway,
  PushNotificationResult,
} from "../src/notifications/push-notification.gateway.js";
import type { PrismaService } from "../src/prisma/prisma.service.js";

const notification = {
  id: randomUUID(),
  recipientProfileId: randomUUID(),
  type: "MESSAGE_RECEIVED",
  title: "New message",
  body: "sent you a message.",
  pushAttempts: 0,
};

function setup({
  devices = ["valid-token"],
  result = {
    deliveredCount: 1,
    invalidTokens: [],
    retryableFailure: false,
  },
}: {
  devices?: string[];
  result?: PushNotificationResult;
} = {}) {
  const prisma = {
    notification: {
      findMany: vi.fn(async () => [notification]),
      updateMany: vi.fn(async () => ({ count: 1 })),
      update: vi.fn(async () => ({})),
    },
    pushNotificationDevice: {
      findMany: vi.fn(async () => devices.map((token) => ({ token }))),
      deleteMany: vi.fn(async () => ({ count: 1 })),
    },
  };
  const gateway: PushNotificationGateway = {
    send: vi.fn(async () => result),
  };
  return {
    prisma,
    gateway,
    dispatcher: new PushNotificationDispatcher(
      prisma as unknown as PrismaService,
      gateway,
    ),
  };
}

describe("PushNotificationDispatcher", () => {
  it("delivers a newly persisted in-app notification to registered devices", async () => {
    const { dispatcher, prisma, gateway } = setup();
    await dispatcher.dispatchOnce();

    expect(gateway.send).toHaveBeenCalledWith({
      notificationId: notification.id,
      type: "MESSAGE_RECEIVED",
      title: "New message",
      body: "sent you a message.",
      tokens: ["valid-token"],
    });
    expect(prisma.notification.update).toHaveBeenCalledWith({
      where: { id: notification.id },
      data: expect.objectContaining({
        pushDeliveredAt: expect.any(Date),
        pushLeaseUntil: null,
      }),
    });
  });

  it("skips safely when the account has no registered installation", async () => {
    const { dispatcher, prisma, gateway } = setup({ devices: [] });
    await dispatcher.dispatchOnce();

    expect(gateway.send).not.toHaveBeenCalled();
    expect(prisma.notification.update).toHaveBeenCalledWith({
      where: { id: notification.id },
      data: expect.objectContaining({
        pushSkippedAt: expect.any(Date),
        pushLastErrorCode: "NO_REGISTERED_DEVICE",
      }),
    });
  });

  it("removes rejected FCM tokens without logging or exposing their values", async () => {
    const { dispatcher, prisma } = setup({
      devices: ["expired-token"],
      result: {
        deliveredCount: 0,
        invalidTokens: ["expired-token"],
        retryableFailure: false,
        errorCode: "messaging/registration-token-not-registered",
      },
    });
    await dispatcher.dispatchOnce();

    expect(prisma.pushNotificationDevice.deleteMany).toHaveBeenCalledWith({
      where: { token: { in: ["expired-token"] } },
    });
    expect(prisma.notification.update).toHaveBeenCalledWith({
      where: { id: notification.id },
      data: expect.objectContaining({ pushSkippedAt: expect.any(Date) }),
    });
  });

  it("retries a transient FCM failure without marking delivery complete", async () => {
    const { dispatcher, prisma } = setup({
      result: {
        deliveredCount: 0,
        invalidTokens: [],
        retryableFailure: true,
        errorCode: "messaging/server-unavailable",
      },
    });
    await dispatcher.dispatchOnce();

    expect(prisma.notification.update).toHaveBeenCalledWith({
      where: { id: notification.id },
      data: expect.objectContaining({
        pushNextAttemptAt: expect.any(Date),
        pushLeaseUntil: null,
        pushLastErrorCode: "messaging/server-unavailable",
      }),
    });
    expect(prisma.notification.update).not.toHaveBeenCalledWith(
      expect.objectContaining({
        data: expect.objectContaining({ pushDeliveredAt: expect.any(Date) }),
      }),
    );
  });
});
