import { randomUUID } from 'node:crypto';

import { Injectable } from '@nestjs/common';
import type { Prisma } from '../generated/prisma/client.js';

import { connectionPair } from '../chat-requests/connection-pair.js';
import { PrismaService } from '../prisma/prisma.service.js';
import { canProfilesMessageInTransaction } from '../profile-blocks/messaging-permission.js';
import {
  MessageImageUnavailableError,
  MessageOperationConflictError,
  MessagingPermissionDeniedError,
  type ConversationPagePosition,
  type MessagePagePosition,
  type MessageStore,
  type PrivateMessageContent,
  type PrivateMessageIdentity,
  type PrivateMessageRecord,
} from './message.models.js';

const activeUser = {
  status: 'ACTIVE' as const,
  emailVerifiedAt: { not: null },
  firebaseUid: { not: null },
};

const profileSelect = {
  id: true,
  publicId: true,
  name: true,
  avatarKey: true,
  user: { select: { status: true } },
} as const;

const messageSelect = {
  id: true,
  clientOperationId: true,
  conversationId: true,
  senderProfileId: true,
  type: true,
  body: true,
  mediaSource: true,
  mediaId: true,
  mediaPreviewRef: true,
  mediaRef: true,
  mediaWidth: true,
  mediaHeight: true,
  mediaAltText: true,
  replyToMessageId: true,
  forwardedFromMessageId: true,
  editedAt: true,
  deletedForEveryoneAt: true,
  createdAt: true,
  imageUploads: {
    orderBy: { messageOrder: 'asc' as const },
    select: {
      id: true,
      approvedRef: true,
      width: true,
      height: true,
    },
  },
} as const;

@Injectable()
export class PrismaMessageStore implements MessageStore {
  constructor(private readonly prisma: PrismaService) {}

  async viewer(firebaseUid: string) {
    const profile = await this.prisma.viewingProfile.findFirst({
      where: { user: { ...activeUser, firebaseUid } },
      select: profileSelect,
    });
    return profile ? this.mapProfile(profile) : null;
  }

  async publicProfile(publicId: string) {
    const profile = await this.prisma.viewingProfile.findFirst({
      where: { publicId, user: activeUser },
      select: profileSelect,
    });
    return profile ? this.mapProfile(profile) : null;
  }

  async profileByPublicId(publicId: string) {
    const profile = await this.prisma.viewingProfile.findUnique({
      where: { publicId },
      select: profileSelect,
    });
    return profile ? this.mapProfile(profile) : null;
  }

  async peerForMessage(viewerId: string, messageId: string) {
    const message = await this.prisma.privateMessage.findFirst({
      where: {
        id: messageId,
        conversation: {
          OR: [{ profileLowId: viewerId }, { profileHighId: viewerId }],
        },
      },
      select: {
        conversation: {
          select: {
            profileLowId: true,
            profileLow: { select: profileSelect },
            profileHigh: { select: profileSelect },
          },
        },
      },
    });
    if (!message) return null;
    const peer =
      message.conversation.profileLowId === viewerId
        ? message.conversation.profileHigh
        : message.conversation.profileLow;
    return this.mapProfile(peer);
  }

  async existingOperation(input: {
    senderId: string;
    recipientId: string;
    clientOperationId: string;
    identity: PrivateMessageIdentity;
  }) {
    const existing = await this.prisma.privateMessage.findUnique({
      where: {
        senderProfileId_clientOperationId: {
          senderProfileId: input.senderId,
          clientOperationId: input.clientOperationId,
        },
      },
      select: {
        ...messageSelect,
        conversation: {
          select: { profileLowId: true, profileHighId: true },
        },
      },
    });
    if (!existing) return null;
    this.assertSameOperation(
      existing,
      this.conversationPair(input.senderId, input.recipientId),
      input.identity,
    );
    return this.mapMessage(existing, input.senderId);
  }

  async send(input: {
    senderId: string;
    recipientId: string;
    clientOperationId: string;
    content: PrivateMessageContent;
    now: Date;
  }) {
    return this.prisma.$transaction(async (transaction) => {
      const connection = connectionPair(input.senderId, input.recipientId);
      const pair = {
        profileLowId: connection.pairLow,
        profileHighId: connection.pairHigh,
      };
      const existing = await transaction.privateMessage.findUnique({
        where: {
          senderProfileId_clientOperationId: {
            senderProfileId: input.senderId,
            clientOperationId: input.clientOperationId,
          },
        },
        select: {
          ...messageSelect,
          conversation: {
            select: { profileLowId: true, profileHighId: true },
          },
        },
      });
      if (existing) {
        this.assertSameOperation(
          existing,
          pair,
          this.identity(input.content),
        );
        const unread = await this.unreadState(
          transaction,
          existing.conversationId,
          input.recipientId,
        );
        return {
          message: this.mapMessage(existing, input.senderId),
          created: false,
          recipientUnreadCount: unread.conversation,
          recipientTotalUnreadCount: unread.total,
          notification: null,
        };
      }

      const permitted = await canProfilesMessageInTransaction(
        transaction,
        input.senderId,
        input.recipientId,
      );
      if (!permitted) throw new MessagingPermissionDeniedError();

      const requestedImageUploadIds = input.content.imageUploadIds ??
        (input.content.imageUploadId ? [input.content.imageUploadId] : []);
      const imageUploads =
        input.content.type === 'IMAGE' && requestedImageUploadIds.length > 0
          ? await transaction.privateMessageImageUpload.findMany({
              where: {
                id: { in: requestedImageUploadIds },
                senderProfileId: input.senderId,
                recipientProfileId: input.recipientId,
                approvedAt: { not: null },
                approvedRef: { not: null },
                width: { not: null },
                height: { not: null },
                usedAt: null,
                cancelledAt: null,
                expiresAt: { gt: input.now },
              },
              select: {
                id: true,
                approvedRef: true,
                width: true,
                height: true,
              },
            })
          : [];
      if (
        input.content.type === 'IMAGE' &&
        imageUploads.length !== requestedImageUploadIds.length
      ) {
        throw new MessageImageUnavailableError();
      }
      const imageUploadsById = new Map(imageUploads.map((upload) => [upload.id, upload]));
      const orderedImageUploads = requestedImageUploadIds.map(
        (id) => imageUploadsById.get(id)!,
      );
      const primaryImageUpload = orderedImageUploads[0];

      const conversation = await transaction.privateConversation.upsert({
        where: { profileLowId_profileHighId: pair },
        create: { ...pair, createdAt: input.now, updatedAt: input.now },
        update: {},
        select: { id: true },
      });
      await transaction.privateConversationParticipant.createMany({
        data: [
          { conversationId: conversation.id, profileId: input.senderId },
          { conversationId: conversation.id, profileId: input.recipientId },
        ],
        skipDuplicates: true,
      });
      if (input.content.replyToMessageId) {
        const replyTarget = await transaction.privateMessage.findFirst({
          where: {
            id: input.content.replyToMessageId,
            conversationId: conversation.id,
          },
          select: { id: true },
        });
        if (!replyTarget) throw new MessageOperationConflictError();
      }
      const messageId = randomUUID();
      const message = await transaction.privateMessage.upsert({
        where: {
          senderProfileId_clientOperationId: {
            senderProfileId: input.senderId,
            clientOperationId: input.clientOperationId,
          },
        },
        create: {
          id: messageId,
          conversationId: conversation.id,
          senderProfileId: input.senderId,
          clientOperationId: input.clientOperationId,
          type: input.content.type,
          body: input.content.body,
          replyToMessageId: input.content.replyToMessageId ?? null,
          forwardedFromMessageId: input.content.forwardedFromMessageId ?? null,
          ...(input.content.type === 'IMAGE' && primaryImageUpload
            ? {
                mediaSource: null,
                mediaId: primaryImageUpload.id,
                mediaPreviewRef: primaryImageUpload.approvedRef!,
                mediaRef: primaryImageUpload.approvedRef!,
                mediaWidth: primaryImageUpload.width!,
                mediaHeight: primaryImageUpload.height!,
                mediaAltText: 'Photo',
              }
            : input.content.media
            ? {
                mediaSource: input.content.media.source,
                mediaId: input.content.media.mediaId,
                mediaPreviewRef: input.content.media.previewRef,
                mediaRef: input.content.media.mediaRef,
                mediaWidth: input.content.media.width,
                mediaHeight: input.content.media.height,
                mediaAltText: input.content.media.altText ?? null,
              }
            : {}),
          createdAt: input.now,
        },
        update: {},
        select: {
          ...messageSelect,
          conversation: {
            select: { profileLowId: true, profileHighId: true },
          },
        },
      });
      const isNewMessage = message.id === messageId;
      this.assertSameOperation(
        {
          ...message,
          imageUploads: isNewMessage
            ? requestedImageUploadIds.map((id) => ({ id }))
            : (message.imageUploads ?? []),
        },
        pair,
        this.identity(input.content),
      );
      let notification = null;
      if (isNewMessage) {
        if (orderedImageUploads.length > 0) {
          for (const [messageOrder, uploadId] of requestedImageUploadIds.entries()) {
            const claimed = await transaction.privateMessageImageUpload.updateMany({
              where: {
                id: uploadId,
                senderProfileId: input.senderId,
                recipientProfileId: input.recipientId,
                usedAt: null,
                cancelledAt: null,
                messageId: null,
              },
              data: { usedAt: input.now, messageId: message.id, messageOrder },
            });
            if (claimed.count !== 1) throw new MessageImageUnavailableError();
          }
        }
        await transaction.privateConversation.update({
          where: { id: conversation.id },
          data: { updatedAt: input.now },
        });
        await transaction.privateConversationParticipant.update({
          where: {
            conversationId_profileId: {
              conversationId: conversation.id,
              profileId: input.recipientId,
            },
          },
          data: { unreadCount: { increment: 1 }, updatedAt: input.now },
        });
        notification = await transaction.notification.upsert({
          where: { deduplicationKey: `message-received:${message.id}` },
          create: {
            recipientProfileId: input.recipientId,
            actorProfileId: input.senderId,
            type: 'MESSAGE_RECEIVED',
            title: 'New message',
            body: 'sent you a message.',
            deduplicationKey: `message-received:${message.id}`,
            createdAt: input.now,
          },
          update: {},
          select: { id: true, title: true, body: true, createdAt: true },
        });
      }
      const unread = await this.unreadState(
        transaction,
        conversation.id,
        input.recipientId,
      );
      const resolvedMessage = orderedImageUploads.length > 0
        ? { ...message, imageUploads: orderedImageUploads }
        : message;
      return {
        message: this.mapMessage(resolvedMessage, input.senderId),
        created: message.id === messageId,
        recipientUnreadCount: unread.conversation,
        recipientTotalUnreadCount: unread.total,
        notification,
      };
    });
  }

  async conversations(
    viewerId: string,
    limit: number,
    after?: ConversationPagePosition,
  ) {
    const rows = await this.prisma.privateConversation.findMany({
      where: {
        AND: [
          { OR: [{ profileLowId: viewerId }, { profileHighId: viewerId }] },
          ...(after
            ? [
                {
                  OR: [
                    { updatedAt: { lt: after.updatedAt } },
                    {
                      updatedAt: after.updatedAt,
                      id: { lt: after.conversationId },
                    },
                  ],
                },
              ]
            : []),
        ],
      },
      select: {
        id: true,
        profileLowId: true,
        profileHighId: true,
        updatedAt: true,
        profileLow: { select: profileSelect },
        profileHigh: { select: profileSelect },
        messages: {
          where: {
            preferences: {
              none: { profileId: viewerId, hiddenAt: { not: null } },
            },
          },
          select: {
            ...messageSelect,
            reactions: { select: { profileId: true, reaction: true } },
            preferences: {
              where: { profileId: viewerId },
              select: { profileId: true, starredAt: true, pinnedAt: true },
            },
            replyTo: {
              select: {
                id: true,
                senderProfileId: true,
                type: true,
                body: true,
                deletedForEveryoneAt: true,
                preferences: {
                  where: { profileId: viewerId },
                  select: { hiddenAt: true },
                },
              },
            },
          },
          orderBy: [{ createdAt: 'desc' }, { id: 'desc' }],
          take: 1,
        },
        participants: {
          where: { profileId: viewerId },
          select: { unreadCount: true, lastDeliveredMessageId: true },
          take: 1,
        },
      },
      orderBy: [{ updatedAt: 'desc' }, { id: 'desc' }],
      take: limit + 1,
    });
    return rows
      .filter((row) => row.messages.length === 1)
      .map((row) => ({
        id: row.id,
        profileLowId: row.profileLowId,
        profileHighId: row.profileHighId,
        updatedAt: row.updatedAt,
        profileLow: this.mapProfile(row.profileLow),
        profileHigh: this.mapProfile(row.profileHigh),
        latestMessage: this.mapMessage(row.messages[0]!, viewerId),
        unreadCount: row.participants[0]?.unreadCount ?? 0,
        deliveryCandidateMessageId:
          row.messages[0]!.senderProfileId !== viewerId &&
          row.participants[0]?.lastDeliveredMessageId !== row.messages[0]!.id
            ? row.messages[0]!.id
            : null,
      }));
  }

  async history(
    viewerId: string,
    peerId: string,
    limit: number,
    after?: MessagePagePosition,
  ) {
    const conversation = await this.prisma.privateConversation.findUnique({
      where: {
        profileLowId_profileHighId: this.conversationPair(viewerId, peerId),
      },
      select: { id: true },
    });
    if (!conversation) return null;
    const [rows, receipt] = await Promise.all([
      this.prisma.privateMessage.findMany({
        where: {
          conversationId: conversation.id,
          preferences: {
            none: { profileId: viewerId, hiddenAt: { not: null } },
          },
          ...(after
            ? {
                OR: [
                  { createdAt: { lt: after.createdAt } },
                  {
                    createdAt: after.createdAt,
                    id: { lt: after.messageId },
                  },
                ],
              }
            : {}),
        },
        select: {
          ...messageSelect,
          reactions: { select: { profileId: true, reaction: true } },
          preferences: {
            where: { profileId: viewerId },
            select: { profileId: true, starredAt: true, pinnedAt: true },
          },
          replyTo: {
            select: {
              id: true,
              senderProfileId: true,
              type: true,
              body: true,
              deletedForEveryoneAt: true,
              preferences: {
                where: { profileId: viewerId },
                select: { hiddenAt: true },
              },
            },
          },
        },
        orderBy: [{ createdAt: 'desc' }, { id: 'desc' }],
        take: limit + 1,
      }),
      this.receiptState(this.prisma, conversation.id, peerId),
    ]);
    return {
      messages: rows.map((row) => this.mapMessage(row, viewerId)),
      peerReceipt: receipt,
    };
  }

  async unreadCount(viewerId: string) {
    const result = await this.prisma.privateConversationParticipant.aggregate({
      where: { profileId: viewerId },
      _sum: { unreadCount: true },
    });
    return result._sum.unreadCount ?? 0;
  }

  async messageForAction(viewerId: string, messageId: string) {
    return this.actionMessage(viewerId, messageId);
  }

  async messageInfo(viewerId: string, messageId: string) {
    const message = await this.actionMessage(viewerId, messageId);
    if (!message || message.senderProfileId !== viewerId) return null;
    const conversation = await this.prisma.privateConversation.findUnique({
      where: { id: message.conversationId },
      select: { profileLowId: true, profileHighId: true },
    });
    if (!conversation) return null;
    const peerId =
      conversation.profileLowId === viewerId
        ? conversation.profileHighId
        : conversation.profileLowId;
    return {
      message,
      receipt: await this.receiptState(
        this.prisma,
        message.conversationId,
        peerId,
      ),
    };
  }

  async editMessage(input: {
    viewerId: string;
    messageId: string;
    body: string;
    now: Date;
  }) {
    const earliest = new Date(input.now.getTime() - 60_000);
    const updated = await this.prisma.privateMessage.updateMany({
      where: {
        id: input.messageId,
        senderProfileId: input.viewerId,
        type: 'TEXT',
        deletedForEveryoneAt: null,
        createdAt: { gte: earliest, lte: input.now },
      },
      data: { body: input.body, editedAt: input.now },
    });
    return updated.count === 1
      ? this.actionMessage(input.viewerId, input.messageId)
      : null;
  }

  async setReaction(input: {
    viewerId: string;
    messageId: string;
    reaction: string | null;
    now: Date;
  }) {
    const message = await this.actionMessage(input.viewerId, input.messageId);
    if (!message || message.deletedForEveryoneAt) return null;
    if (input.reaction === null) {
      await this.prisma.privateMessageReaction.deleteMany({
        where: { messageId: input.messageId, profileId: input.viewerId },
      });
    } else {
      await this.prisma.privateMessageReaction.upsert({
        where: {
          messageId_profileId: {
            messageId: input.messageId,
            profileId: input.viewerId,
          },
        },
        create: {
          messageId: input.messageId,
          profileId: input.viewerId,
          reaction: input.reaction,
          createdAt: input.now,
          updatedAt: input.now,
        },
        update: { reaction: input.reaction, updatedAt: input.now },
      });
    }
    return this.actionMessage(input.viewerId, input.messageId);
  }

  async setPreference(input: {
    viewerId: string;
    messageId: string;
    kind: 'STAR' | 'PIN';
    enabled: boolean;
    now: Date;
  }) {
    const message = await this.actionMessage(input.viewerId, input.messageId);
    if (!message) return null;
    const field = input.kind === 'STAR' ? 'starredAt' : 'pinnedAt';
    await this.prisma.privateMessagePreference.upsert({
      where: {
        messageId_profileId: {
          messageId: input.messageId,
          profileId: input.viewerId,
        },
      },
      create: {
        messageId: input.messageId,
        profileId: input.viewerId,
        [field]: input.enabled ? input.now : null,
        createdAt: input.now,
        updatedAt: input.now,
      },
      update: { [field]: input.enabled ? input.now : null, updatedAt: input.now },
    });
    return this.actionMessage(input.viewerId, input.messageId);
  }

  async deleteMessage(input: {
    viewerId: string;
    messageId: string;
    scope: 'ME' | 'EVERYONE';
    now: Date;
  }) {
    const message = await this.actionMessage(input.viewerId, input.messageId);
    if (!message) return null;
    if (input.scope === 'ME') {
      await this.prisma.privateMessagePreference.upsert({
        where: {
          messageId_profileId: {
            messageId: input.messageId,
            profileId: input.viewerId,
          },
        },
        create: {
          messageId: input.messageId,
          profileId: input.viewerId,
          hiddenAt: input.now,
          createdAt: input.now,
          updatedAt: input.now,
        },
        update: { hiddenAt: input.now, updatedAt: input.now },
      });
      return message;
    }
    const earliest = new Date(input.now.getTime() - 15 * 60_000);
    const deleted = await this.prisma.privateMessage.updateMany({
      where: {
        id: input.messageId,
        senderProfileId: input.viewerId,
        deletedForEveryoneAt: null,
        createdAt: { gte: earliest, lte: input.now },
      },
      data: { deletedForEveryoneAt: input.now },
    });
    return deleted.count === 1
      ? this.actionMessage(input.viewerId, input.messageId)
      : null;
  }

  async forwardTargets(viewerId: string, limit: number) {
    const requests = await this.prisma.chatRequest.findMany({
      where: {
        status: 'ACCEPTED',
        OR: [{ senderId: viewerId }, { recipientId: viewerId }],
      },
      select: {
        senderId: true,
        recipientId: true,
        sender: { select: profileSelect },
        recipient: { select: profileSelect },
      },
      orderBy: { updatedAt: 'desc' },
      take: limit * 2,
    });
    const peers = requests.map((request) =>
      request.senderId === viewerId ? request.recipient : request.sender,
    );
    const peerIds = [...new Set(peers.map((profile) => profile.id))];
    const blocks = peerIds.length
      ? await this.prisma.profileBlock.findMany({
          where: {
            OR: [
              { blockerProfileId: viewerId, blockedProfileId: { in: peerIds } },
              { blockedProfileId: viewerId, blockerProfileId: { in: peerIds } },
            ],
          },
          select: { blockerProfileId: true, blockedProfileId: true },
        })
      : [];
    const blocked = new Set(
      blocks.map((block) =>
        block.blockerProfileId === viewerId
          ? block.blockedProfileId
          : block.blockerProfileId,
      ),
    );
    return peers
      .filter((profile) => !blocked.has(profile.id))
      .slice(0, limit)
      .map((profile) => this.mapProfile(profile));
  }

  async markDelivered(input: {
    viewerId: string;
    peerId: string;
    throughMessageId: string;
    now: Date;
  }) {
    return this.acknowledge(input, false);
  }

  async markRead(input: {
    viewerId: string;
    peerId: string;
    throughMessageId: string;
    now: Date;
  }) {
    return this.acknowledge(input, true);
  }

  private async acknowledge(
    input: {
      viewerId: string;
      peerId: string;
      throughMessageId: string;
      now: Date;
    },
    read: boolean,
  ) {
    return this.prisma.$transaction(async (transaction) => {
      const conversation = await transaction.privateConversation.findUnique({
        where: {
          profileLowId_profileHighId: this.conversationPair(
            input.viewerId,
            input.peerId,
          ),
        },
        select: { id: true },
      });
      if (!conversation) return null;
      const through = await transaction.privateMessage.findFirst({
        where: {
          id: input.throughMessageId,
          conversationId: conversation.id,
          senderProfileId: input.peerId,
        },
        select: { id: true, createdAt: true },
      });
      if (!through) return null;
      await transaction.privateConversationParticipant.upsert({
        where: {
          conversationId_profileId: {
            conversationId: conversation.id,
            profileId: input.viewerId,
          },
        },
        create: {
          conversationId: conversation.id,
          profileId: input.viewerId,
        },
        update: {},
      });
      await transaction.$queryRaw`
        SELECT "profile_id"
        FROM "private_conversation_participants"
        WHERE "conversation_id" = ${conversation.id}::uuid
          AND "profile_id" = ${input.viewerId}::uuid
        FOR UPDATE
      `;
      const participant = await transaction.privateConversationParticipant.findUniqueOrThrow({
        where: {
          conversationId_profileId: {
            conversationId: conversation.id,
            profileId: input.viewerId,
          },
        },
        select: {
          unreadCount: true,
          lastDeliveredMessageId: true,
          lastDeliveredAt: true,
          lastReadMessageId: true,
          lastReadAt: true,
        },
      });
      const existingIds = [
        participant.lastDeliveredMessageId,
        participant.lastReadMessageId,
      ].filter((value): value is string => value !== null);
      const cursorMessages = existingIds.length
        ? await transaction.privateMessage.findMany({
            where: { conversationId: conversation.id, id: { in: existingIds } },
            select: { id: true, createdAt: true },
          })
        : [];
      const byId = new Map(cursorMessages.map((message) => [message.id, message]));
      const deliveredAdvanced = this.isAfter(
        through,
        participant.lastDeliveredMessageId
          ? byId.get(participant.lastDeliveredMessageId)
          : undefined,
      );
      const readAdvanced =
        read &&
        this.isAfter(
          through,
          participant.lastReadMessageId
            ? byId.get(participant.lastReadMessageId)
            : undefined,
        );
      const effectiveRead = readAdvanced
        ? through
        : participant.lastReadMessageId
          ? byId.get(participant.lastReadMessageId)
          : undefined;
      const remaining = readAdvanced
        ? await transaction.privateMessage.count({
            where: {
              conversationId: conversation.id,
              senderProfileId: input.peerId,
              OR: [
                { createdAt: { gt: through.createdAt } },
                { createdAt: through.createdAt, id: { gt: through.id } },
              ],
            },
          })
        : participant.unreadCount;
      const data: Prisma.PrivateConversationParticipantUpdateInput = {
        ...(deliveredAdvanced
          ? {
              lastDeliveredMessageId: through.id,
              lastDeliveredAt: input.now,
            }
          : {}),
        ...(readAdvanced
          ? {
              unreadCount: remaining,
              lastReadMessageId: through.id,
              lastReadAt: input.now,
            }
          : {}),
        ...(deliveredAdvanced || readAdvanced ? { updatedAt: input.now } : {}),
      };
      if (deliveredAdvanced || readAdvanced) {
        await transaction.privateConversationParticipant.update({
          where: {
            conversationId_profileId: {
              conversationId: conversation.id,
              profileId: input.viewerId,
            },
          },
          data,
        });
      }
      const deliveredMessage = deliveredAdvanced
        ? through
        : participant.lastDeliveredMessageId
          ? byId.get(participant.lastDeliveredMessageId)
          : undefined;
      return {
        conversationId: conversation.id,
        unreadCount: remaining,
        totalUnreadCount: await this.totalUnread(transaction, input.viewerId),
        receipt: {
          deliveredThrough:
            deliveredMessage &&
            (deliveredAdvanced ? input.now : participant.lastDeliveredAt)
              ? {
                  messageId: deliveredMessage.id,
                  messageCreatedAt: deliveredMessage.createdAt,
                  acknowledgedAt: deliveredAdvanced
                    ? input.now
                    : participant.lastDeliveredAt!,
                }
              : null,
          readThrough:
            effectiveRead &&
            (readAdvanced ? input.now : participant.lastReadAt)
              ? {
                  messageId: effectiveRead.id,
                  messageCreatedAt: effectiveRead.createdAt,
                  acknowledgedAt: readAdvanced
                    ? input.now
                    : participant.lastReadAt!,
                }
              : null,
        },
        changed: deliveredAdvanced || readAdvanced,
      };
    });
  }

  private async receiptState(
    client: Prisma.TransactionClient | PrismaService,
    conversationId: string,
    profileId: string,
  ) {
    const participant = await client.privateConversationParticipant.findUnique({
      where: { conversationId_profileId: { conversationId, profileId } },
      select: {
        lastDeliveredMessageId: true,
        lastDeliveredAt: true,
        lastReadMessageId: true,
        lastReadAt: true,
      },
    });
    if (!participant) return { deliveredThrough: null, readThrough: null };
    const ids = [
      participant.lastDeliveredMessageId,
      participant.lastReadMessageId,
    ].filter((value): value is string => value !== null);
    const messages = ids.length
      ? await client.privateMessage.findMany({
          where: { conversationId, id: { in: ids } },
          select: { id: true, createdAt: true },
        })
      : [];
    const byId = new Map(messages.map((message) => [message.id, message]));
    const cursor = (messageId: string | null, acknowledgedAt: Date | null) => {
      const message = messageId ? byId.get(messageId) : undefined;
      return message && acknowledgedAt
        ? { messageId: message.id, messageCreatedAt: message.createdAt, acknowledgedAt }
        : null;
    };
    return {
      deliveredThrough: cursor(
        participant.lastDeliveredMessageId,
        participant.lastDeliveredAt,
      ),
      readThrough: cursor(participant.lastReadMessageId, participant.lastReadAt),
    };
  }

  private async actionMessage(viewerId: string, messageId: string) {
    const message = await this.prisma.privateMessage.findFirst({
      where: {
        id: messageId,
        conversation: {
          OR: [{ profileLowId: viewerId }, { profileHighId: viewerId }],
        },
        preferences: {
          none: { profileId: viewerId, hiddenAt: { not: null } },
        },
      },
      select: {
        ...messageSelect,
        reactions: { select: { profileId: true, reaction: true } },
        preferences: {
          where: { profileId: viewerId },
          select: { profileId: true, starredAt: true, pinnedAt: true },
        },
        replyTo: {
          select: {
            id: true,
            senderProfileId: true,
            type: true,
            body: true,
            deletedForEveryoneAt: true,
            preferences: {
              where: { profileId: viewerId },
              select: { hiddenAt: true },
            },
          },
        },
      },
    });
    return message ? this.mapMessage(message, viewerId) : null;
  }

  private isAfter(
    candidate: { id: string; createdAt: Date },
    current?: { id: string; createdAt: Date },
  ) {
    return (
      current === undefined ||
      candidate.createdAt > current.createdAt ||
      (+candidate.createdAt === +current.createdAt && candidate.id > current.id)
    );
  }

  private async unreadState(
    transaction: Prisma.TransactionClient,
    conversationId: string,
    profileId: string,
  ) {
    const participant =
      await transaction.privateConversationParticipant.findUnique({
        where: {
          conversationId_profileId: { conversationId, profileId },
        },
        select: { unreadCount: true },
      });
    return {
      conversation: participant?.unreadCount ?? 0,
      total: await this.totalUnread(transaction, profileId),
    };
  }

  private async totalUnread(
    transaction: Prisma.TransactionClient,
    profileId: string,
  ) {
    const result = await transaction.privateConversationParticipant.aggregate({
      where: { profileId },
      _sum: { unreadCount: true },
    });
    return result._sum.unreadCount ?? 0;
  }

  private assertSameOperation(
    message: {
      type: string;
      body: string;
      mediaSource: string | null;
      mediaId: string | null;
      imageUploads: { id: string }[];
      replyToMessageId: string | null;
      forwardedFromMessageId: string | null;
      conversation: { profileLowId: string; profileHighId: string };
    },
    pair: { profileLowId: string; profileHighId: string },
    identity: PrivateMessageIdentity,
  ) {
    if (
      message.type !== identity.type ||
      message.body !== identity.body ||
      message.mediaSource !== identity.mediaSource ||
      message.mediaId !== identity.mediaId ||
      !this.sameImageUploads(message.imageUploads, identity.imageUploadIds ?? []) ||
      message.replyToMessageId !== (identity.replyToMessageId ?? null) ||
      message.forwardedFromMessageId !==
        (identity.forwardedFromMessageId ?? null) ||
      message.conversation.profileLowId !== pair.profileLowId ||
      message.conversation.profileHighId !== pair.profileHighId
    ) {
      throw new MessageOperationConflictError();
    }
  }

  private sameImageUploads(actual: { id: string }[], expected: string[]) {
    if (actual.length !== expected.length) return false;
    const actualIds = new Set(actual.map((upload) => upload.id));
    return expected.every((id) => actualIds.has(id));
  }

  private identity(content: PrivateMessageContent): PrivateMessageIdentity {
    const imageUploadIds = content.imageUploadIds ??
      (content.imageUploadId ? [content.imageUploadId] : []);
    return {
      type: content.type,
      body: content.body,
      mediaSource: content.media?.source ?? null,
      mediaId: imageUploadIds[0] ?? content.media?.mediaId ?? null,
      imageUploadIds,
      replyToMessageId: content.replyToMessageId ?? null,
      forwardedFromMessageId: content.forwardedFromMessageId ?? null,
    };
  }

  private mapMessage(message: {
    id: string;
    clientOperationId: string;
    conversationId: string;
    senderProfileId: string;
    type: string;
    body: string;
    mediaSource: string | null;
    mediaId: string | null;
    mediaPreviewRef: string | null;
    mediaRef: string | null;
    mediaWidth: number | null;
    mediaHeight: number | null;
    mediaAltText: string | null;
    replyToMessageId: string | null;
    forwardedFromMessageId: string | null;
    editedAt: Date | null;
    deletedForEveryoneAt: Date | null;
    createdAt: Date;
    imageUploads?: {
      id: string;
      approvedRef: string | null;
      width: number | null;
      height: number | null;
    }[];
    reactions?: { profileId: string; reaction: string }[];
    preferences?: { profileId: string; starredAt: Date | null; pinnedAt: Date | null }[];
    replyTo?: {
      id: string;
      senderProfileId: string;
      type: string;
      body: string;
      deletedForEveryoneAt: Date | null;
      preferences?: { hiddenAt: Date | null }[];
    } | null;
  }, viewerId?: string): PrivateMessageRecord {
    const deleted = message.deletedForEveryoneAt != null;
    const preference = message.preferences?.find(
      (value) => value.profileId === viewerId,
    );
    const reactions = new Map<string, { count: number; mine: boolean }>();
    for (const value of message.reactions ?? []) {
      const current = reactions.get(value.reaction) ?? { count: 0, mine: false };
      current.count++;
      if (value.profileId === viewerId) current.mine = true;
      reactions.set(value.reaction, current);
    }
    const common = {
      replyTo: message.replyTo
        ? {
            id: message.replyTo.id,
            type: message.replyTo.type as PrivateMessageRecord['type'],
            body:
              message.replyTo.deletedForEveryoneAt ||
              message.replyTo.preferences?.some((value) => value.hiddenAt)
                ? ''
                : message.replyTo.type === 'TEXT'
                  ? message.replyTo.body
                  : '',
            isMine: message.replyTo.senderProfileId === viewerId,
            unavailable:
              message.replyTo.deletedForEveryoneAt !== null ||
              message.replyTo.preferences?.some((value) => value.hiddenAt !== null) === true,
          }
        : null,
      editedAt: message.editedAt,
      deletedForEveryoneAt: message.deletedForEveryoneAt,
      forwarded: message.forwardedFromMessageId != null,
      reactions: [...reactions.entries()].map(([reaction, value]) => ({
        reaction,
        count: value.count,
        reactedByViewer: value.mine,
      })),
      myReaction:
        message.reactions?.find((value) => value.profileId === viewerId)?.reaction ?? null,
      starred: preference?.starredAt !== null && preference?.starredAt !== undefined,
      pinned: preference?.pinnedAt !== null && preference?.pinnedAt !== undefined,
    };
    if (deleted) {
      return {
        id: message.id,
        clientOperationId: message.clientOperationId,
        conversationId: message.conversationId,
        senderProfileId: message.senderProfileId,
        type: message.type as PrivateMessageRecord['type'],
        body: '',
        media: null,
        image: null,
        createdAt: message.createdAt,
        ...common,
      };
    }
    if (message.type === 'TEXT') {
      return {
        id: message.id,
        clientOperationId: message.clientOperationId,
        conversationId: message.conversationId,
        senderProfileId: message.senderProfileId,
        type: 'TEXT',
        body: message.body,
        media: null,
        image: null,
        createdAt: message.createdAt,
        ...common,
      };
    }
    if (
      message.type === 'IMAGE' &&
      message.mediaSource === null &&
      message.mediaId !== null &&
      message.mediaPreviewRef !== null &&
      message.mediaRef !== null &&
      message.mediaWidth !== null &&
      message.mediaHeight !== null
    ) {
      return {
        id: message.id,
        clientOperationId: message.clientOperationId,
        conversationId: message.conversationId,
        senderProfileId: message.senderProfileId,
        type: 'IMAGE',
        body: '',
        media: null,
        image: {
          uploadId: message.mediaId,
          previewRef: message.mediaPreviewRef,
          mediaRef: message.mediaRef,
          width: message.mediaWidth,
          height: message.mediaHeight,
          ...(message.mediaAltText ? { altText: message.mediaAltText } : {}),
        },
        images: (message.imageUploads ?? [])
          .filter(
            (upload) =>
              upload.approvedRef !== null &&
              upload.width !== null &&
              upload.height !== null,
          )
          .map((upload) => ({
            uploadId: upload.id,
            previewRef: upload.approvedRef!,
            mediaRef: upload.approvedRef!,
            width: upload.width!,
            height: upload.height!,
            altText: 'Photo',
          })),
        createdAt: message.createdAt,
        ...common,
      };
    }
    if (
      (message.type !== 'GIF' && message.type !== 'STICKER') ||
      message.mediaSource !==
        (message.type === 'GIF' ? 'TENOR' : 'TOBY_TV') ||
      message.mediaId === null ||
      message.mediaPreviewRef === null ||
      message.mediaRef === null ||
      message.mediaWidth === null ||
      message.mediaHeight === null
    ) {
      throw new MessageOperationConflictError();
    }
    return {
      id: message.id,
      clientOperationId: message.clientOperationId,
      conversationId: message.conversationId,
      senderProfileId: message.senderProfileId,
      type: message.type,
      body: '',
      media: {
        type: message.type,
        source: message.mediaSource,
        mediaId: message.mediaId,
        previewRef: message.mediaPreviewRef,
        mediaRef: message.mediaRef,
        width: message.mediaWidth,
        height: message.mediaHeight,
        ...(message.mediaAltText ? { altText: message.mediaAltText } : {}),
      },
      image: null,
      createdAt: message.createdAt,
      ...common,
    };
  }

  private mapProfile(profile: {
    id: string;
    publicId: string;
    name: string;
    avatarKey: string | null;
    user: { status: string };
  }) {
    return {
      id: profile.id,
      publicId: profile.publicId,
      name: profile.name,
      avatarKey: profile.avatarKey,
      active: profile.user.status === 'ACTIVE',
    };
  }

  private conversationPair(profileA: string, profileB: string) {
    const pair = connectionPair(profileA, profileB);
    return { profileLowId: pair.pairLow, profileHighId: pair.pairHigh };
  }
}
