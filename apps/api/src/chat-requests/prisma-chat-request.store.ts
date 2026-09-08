import { Injectable } from "@nestjs/common";
import { randomUUID } from "node:crypto";
import { Prisma } from "../generated/prisma/client.js";
import { PrismaService } from "../prisma/prisma.service.js";
import type {
  ChatRequestStore,
  PagePosition,
  RequestRecord,
  RequestStatus,
} from "./chat-request.models.js";
import { connectionPair, lockConnectionPair } from "./connection-pair.js";

const active = {
  status: "ACTIVE" as const,
  emailVerifiedAt: { not: null },
  firebaseUid: { not: null },
};
const presentation = {
  id: true,
  publicId: true,
  name: true,
  avatarKey: true,
} as const;
const record = {
  requestId: true,
  senderId: true,
  recipientId: true,
  status: true,
  createdAt: true,
  updatedAt: true,
} as const;
@Injectable()
export class PrismaChatRequestStore implements ChatRequestStore {
  constructor(private readonly prisma: PrismaService) {}
  viewer(uid: string) {
    return this.prisma.viewingProfile.findFirst({
      where: { user: { ...active, firebaseUid: uid } },
      select: presentation,
    });
  }
  publicProfile(publicId: string) {
    return this.prisma.viewingProfile.findFirst({
      where: { publicId, user: active },
      select: presentation,
    });
  }
  profile(id: string) {
    return this.prisma.viewingProfile.findFirst({
      where: { id, user: active },
      select: presentation,
    });
  }
  pair(a: string, b: string) {
    return this.prisma.chatRequest.findUnique({
      where: { pairLow_pairHigh: connectionPair(a, b) },
      select: record,
    });
  }
  request(requestId: string) {
    return this.prisma.chatRequest.findUnique({
      where: { requestId },
      select: record,
    });
  }
  async pairBlocked(profileA: string, profileB: string) {
    return (
      (await this.prisma.profileBlock.count({
        where: {
          OR: [
            { blockerProfileId: profileA, blockedProfileId: profileB },
            { blockerProfileId: profileB, blockedProfileId: profileA },
          ],
        },
      })) > 0
    );
  }
  async create(senderId: string, recipientId: string, now: Date) {
    try {
      return await this.prisma.$transaction(async (transaction) => {
        await lockConnectionPair(transaction, senderId, recipientId);
        const blocked = await transaction.profileBlock.count({
          where: {
            OR: [
              { blockerProfileId: senderId, blockedProfileId: recipientId },
              { blockerProfileId: recipientId, blockedProfileId: senderId },
            ],
          },
        });
        if (blocked > 0) return false;
        const request = await transaction.chatRequest.create({
          data: {
            ...connectionPair(senderId, recipientId),
            senderId,
            recipientId,
            createdAt: now,
            updatedAt: now,
          },
          select: { id: true, requestId: true },
        });
        await transaction.notification.create({
          data: {
            recipientProfileId: recipientId,
            actorProfileId: senderId,
            type: "CHAT_REQUEST_RECEIVED",
            title: "Chat request",
            body: "sent you a chat request.",
            chatRequestId: request.id,
            deduplicationKey: `chat-request-received:${request.requestId}`,
          },
          select: { id: true },
        });
        return true;
      });
    } catch (error) {
      if (
        error instanceof Prisma.PrismaClientKnownRequestError &&
        error.code === "P2002"
      )
        return false;
      throw error;
    }
  }
  async restart(
    previous: RequestRecord,
    senderId: string,
    recipientId: string,
    now: Date,
  ) {
    return this.prisma.$transaction(async (transaction) => {
      await lockConnectionPair(transaction, senderId, recipientId);
      const blocked = await transaction.profileBlock.count({
        where: {
          OR: [
            { blockerProfileId: senderId, blockedProfileId: recipientId },
            { blockerProfileId: recipientId, blockedProfileId: senderId },
          ],
        },
      });
      if (blocked > 0) return false;
      const nextRequestId = randomUUID();
      const result = await transaction.chatRequest.updateMany({
        where: {
          requestId: previous.requestId,
          updatedAt: previous.updatedAt,
          status: { in: ["DECLINED", "CANCELLED"] },
        },
        data: {
          requestId: nextRequestId,
          senderId,
          recipientId,
          status: "PENDING",
          createdAt: now,
          updatedAt: now,
        },
      });
      if (result.count === 1) {
        const request = await transaction.chatRequest.findUniqueOrThrow({
          where: { requestId: nextRequestId },
          select: { id: true },
        });
        await transaction.notification.create({
          data: {
            recipientProfileId: recipientId,
            actorProfileId: senderId,
            type: "CHAT_REQUEST_RECEIVED",
            title: "Chat request",
            body: "sent you a chat request.",
            chatRequestId: request.id,
            deduplicationKey: `chat-request-received:${nextRequestId}`,
          },
          select: { id: true },
        });
      }
      return result.count === 1;
    });
  }
  async transition(
    requestId: string,
    status: Exclude<RequestStatus, "PENDING">,
    now: Date,
  ) {
    return this.prisma.$transaction(async (transaction) => {
      const request = await transaction.chatRequest.findUnique({
        where: { requestId },
        select: { id: true, senderId: true, recipientId: true },
      });
      if (!request) return false;
      await lockConnectionPair(
        transaction,
        request.senderId,
        request.recipientId,
      );
      if (status === "ACCEPTED") {
        const blocked = await transaction.profileBlock.count({
          where: {
            OR: [
              {
                blockerProfileId: request.senderId,
                blockedProfileId: request.recipientId,
              },
              {
                blockerProfileId: request.recipientId,
                blockedProfileId: request.senderId,
              },
            ],
          },
        });
        if (blocked > 0) return false;
      }
      const result = await transaction.chatRequest.updateMany({
        where: { requestId, status: "PENDING" },
        data: { status, updatedAt: now },
      });
      if (result.count !== 1) return false;
      await transaction.notification.updateMany({
        where: {
          chatRequestId: request.id,
          type: "CHAT_REQUEST_RECEIVED",
          readAt: null,
        },
        data: { readAt: now },
      });
      if (status === "ACCEPTED") {
        await transaction.notification.create({
          data: {
            recipientProfileId: request.senderId,
            actorProfileId: request.recipientId,
            type: "CHAT_REQUEST_ACCEPTED",
            title: "Chat request accepted",
            body: "accepted your chat request.",
            chatRequestId: request.id,
            deduplicationKey: `chat-request-accepted:${requestId}`,
          },
          select: { id: true },
        });
      }
      return true;
    });
  }
  incoming(recipientId: string, limit: number, after?: PagePosition) {
    return this.prisma.chatRequest.findMany({
      where: {
        recipientId,
        status: "PENDING",
        sender: { user: active },
        ...(after
          ? {
              OR: [
                { createdAt: { lt: after.createdAt } },
                {
                  createdAt: after.createdAt,
                  requestId: { lt: after.requestId },
                },
              ],
            }
          : {}),
      },
      select: { ...record, sender: { select: presentation } },
      orderBy: [{ createdAt: "desc" }, { requestId: "desc" }],
      take: limit + 1,
    });
  }
}
