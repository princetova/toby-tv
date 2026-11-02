import { Inject, Injectable } from '@nestjs/common';

import type { FirebaseIdentity } from '../auth/domain/auth.models.js';
import { ApiHttpException } from '../common/http/api-http.exception.js';
import { ProfileBlockService } from '../profile-blocks/profile-block.service.js';
import { SocialMediaService } from '../social-media/application/social-media.service.js';
import { MessageRealtimeService } from './message-realtime.service.js';
import {
  MESSAGE_STORE,
  MessageImageUnavailableError,
  MessageOperationConflictError,
  MessagingPermissionDeniedError,
  type ConversationPagePosition,
  type MessagePagePosition,
  type MessageProfile,
  type MessageStore,
  type PrivateMessageContent,
  type PrivateMessageIdentity,
  type PrivateMessageRecord,
} from './message.models.js';

export const PRIVATE_MESSAGE_MAX_LENGTH = 2000;
export const PRIVATE_MESSAGE_EDIT_WINDOW_MS = 60_000;
export const PRIVATE_MESSAGE_DELETE_WINDOW_MS = 15 * 60_000;
export const PRIVATE_MESSAGE_REACTIONS = ['👍', '❤️', '😂', '😮', '😢', '🙏'] as const;
const uuid =
  /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;

@Injectable()
export class MessageService {
  constructor(
    @Inject(MESSAGE_STORE) private readonly store: MessageStore,
    private readonly profileBlocks: ProfileBlockService,
    private readonly realtime: MessageRealtimeService,
    private readonly socialMedia: SocialMediaService,
  ) {}

  async send(
    identity: FirebaseIdentity,
    input: {
      recipientPublicProfileId: string;
      clientOperationId: string;
      type: string;
      body?: string;
      media?: { provider: string; mediaId: string };
      imageUploadId?: string;
      imageUploadIds?: string[];
      replyToMessageId?: string;
    },
  ) {
    if (!uuid.test(input.recipientPublicProfileId)) this.unavailable();
    if (!uuid.test(input.clientOperationId)) this.invalidMessage();
    if (!['TEXT', 'IMAGE', 'GIF', 'STICKER'].includes(input.type)) {
      throw new ApiHttpException(
        'MESSAGE_TYPE_UNSUPPORTED',
        'This message type is not supported.',
        400,
      );
    }
    const [viewer, recipient] = await Promise.all([
      this.viewer(identity),
      this.store.publicProfile(input.recipientPublicProfileId),
    ]);
    if (!recipient) this.unavailable();
    if (viewer.id === recipient.id) {
      throw new ApiHttpException(
        'MESSAGE_SELF_NOT_ALLOWED',
        'You cannot message your own profile.',
        400,
      );
    }
    const request = this.requestContent(input);
    try {
      const existing = await this.store.existingOperation({
        senderId: viewer.id,
        recipientId: recipient.id,
        clientOperationId: input.clientOperationId,
        identity: request.identity,
      });
      if (existing) return this.message(existing, viewer.id);
      if (
        (request.media || request.imageUploadIds.length > 0) &&
        !(await this.profileBlocks.canProfilesMessage(viewer.id, recipient.id))
      ) {
        throw new MessagingPermissionDeniedError();
      }
      const content = await this.resolvedContent(request);
      const result = await this.store.send({
        senderId: viewer.id,
        recipientId: recipient.id,
        clientOperationId: input.clientOperationId,
        content,
        now: new Date(),
      });
      if (result.created && result.notification) {
        this.realtime.publish(
          recipient.id,
          this.realtime.event({
            sender: viewer,
            message: result.message,
            recipientUnreadCount: result.recipientUnreadCount,
            recipientTotalUnreadCount: result.recipientTotalUnreadCount,
            notification: result.notification,
          }),
        );
      }
      return this.message(result.message, viewer.id);
    } catch (error) {
      if (error instanceof MessagingPermissionDeniedError) {
        throw new ApiHttpException(
          'MESSAGING_UNAVAILABLE',
          'Messaging is unavailable for this profile.',
          403,
        );
      }
      if (error instanceof MessageOperationConflictError) {
        throw new ApiHttpException(
          'MESSAGE_OPERATION_CONFLICT',
          'This message operation conflicts with an earlier request.',
          409,
        );
      }
      if (error instanceof MessageImageUnavailableError) {
        throw new ApiHttpException(
          'MESSAGE_IMAGE_UPLOAD_UNAVAILABLE',
          'This photo upload is unavailable. Choose the photo again.',
          422,
        );
      }
      throw error;
    }
  }

  async edit(identity: FirebaseIdentity, messageId: string, bodyValue: string) {
    const viewer = await this.viewer(identity);
    if (!uuid.test(messageId)) this.unavailable();
    const body = bodyValue.trim();
    if (!body || body.length > PRIVATE_MESSAGE_MAX_LENGTH) this.invalidMessage();
    const updated = await this.store.editMessage({
      viewerId: viewer.id,
      messageId,
      body,
      now: new Date(),
    });
    if (!updated) {
      throw new ApiHttpException(
        'MESSAGE_EDIT_UNAVAILABLE',
        'This message can no longer be edited.',
        409,
      );
    }
    await this.publishMutation(viewer, updated, 'MESSAGE_UPDATED');
    return this.message(updated, viewer.id);
  }

  async react(
    identity: FirebaseIdentity,
    messageId: string,
    reaction: string | null,
  ) {
    const viewer = await this.viewer(identity);
    if (!uuid.test(messageId)) this.unavailable();
    if (
      reaction !== null &&
      !PRIVATE_MESSAGE_REACTIONS.includes(
        reaction as (typeof PRIVATE_MESSAGE_REACTIONS)[number],
      )
    ) {
      this.invalidMessage();
    }
    const updated = await this.store.setReaction({
      viewerId: viewer.id,
      messageId,
      reaction,
      now: new Date(),
    });
    if (!updated) this.unavailable();
    await this.publishMutation(viewer, updated!, 'MESSAGE_REACTION_UPDATED');
    return this.message(updated!, viewer.id);
  }

  async preference(
    identity: FirebaseIdentity,
    messageId: string,
    kind: 'STAR' | 'PIN',
    enabled: boolean,
  ) {
    const viewer = await this.viewer(identity);
    if (!uuid.test(messageId)) this.unavailable();
    const updated = await this.store.setPreference({
      viewerId: viewer.id,
      messageId,
      kind,
      enabled,
      now: new Date(),
    });
    if (!updated) this.unavailable();
    return this.message(updated!, viewer.id);
  }

  async delete(
    identity: FirebaseIdentity,
    messageId: string,
    scope: 'ME' | 'EVERYONE',
  ) {
    const viewer = await this.viewer(identity);
    if (!uuid.test(messageId)) this.unavailable();
    const updated = await this.store.deleteMessage({
      viewerId: viewer.id,
      messageId,
      scope,
      now: new Date(),
    });
    if (!updated) {
      throw new ApiHttpException(
        'MESSAGE_DELETE_UNAVAILABLE',
        'This message cannot be deleted with that option.',
        409,
      );
    }
    if (scope === 'EVERYONE') {
      await this.publishMutation(viewer, updated, 'MESSAGE_DELETED');
    }
    return { messageId, scope, message: this.message(updated, viewer.id) };
  }

  async info(identity: FirebaseIdentity, messageId: string) {
    const viewer = await this.viewer(identity);
    if (!uuid.test(messageId)) this.unavailable();
    const info = await this.store.messageInfo(viewer.id, messageId);
    if (!info) this.unavailable();
    const receipt = info!.receipt;
    const delivered = receipt.deliveredThrough;
    const read = receipt.readThrough;
    const covers = (
      cursor: { messageId: string; messageCreatedAt: Date } | null,
    ) =>
      cursor !== null &&
      (info!.message.createdAt < cursor.messageCreatedAt ||
        (+info!.message.createdAt === +cursor.messageCreatedAt &&
          info!.message.id <= cursor.messageId));
    return {
      messageId,
      sentAt: info!.message.createdAt.toISOString(),
      deliveredAt: covers(delivered)
        ? delivered!.acknowledgedAt.toISOString()
        : null,
      readAt: covers(read) ? read!.acknowledgedAt.toISOString() : null,
    };
  }

  async forwardTargets(identity: FirebaseIdentity) {
    const viewer = await this.viewer(identity);
    const targets = await this.store.forwardTargets(viewer.id, 50);
    return {
      items: targets
        .filter((target) => target.active)
        .map((target) => this.publicProfile(target)),
    };
  }

  async forward(
    identity: FirebaseIdentity,
    messageId: string,
    recipientPublicProfileId: string,
    clientOperationId: string,
  ) {
    const viewer = await this.viewer(identity);
    if (
      !uuid.test(messageId) ||
      !uuid.test(recipientPublicProfileId) ||
      !uuid.test(clientOperationId)
    ) {
      this.unavailable();
    }
    const [source, recipient] = await Promise.all([
      this.store.messageForAction(viewer.id, messageId),
      this.store.publicProfile(recipientPublicProfileId),
    ]);
    if (!source || source.deletedForEveryoneAt || !recipient || recipient.id === viewer.id) {
      this.unavailable();
    }
    if (source.type === 'IMAGE') {
      throw new ApiHttpException(
        'MESSAGE_IMAGE_FORWARD_UNAVAILABLE',
        'Private photos cannot be forwarded.',
        409,
      );
    }
    const content: PrivateMessageContent = {
      type: source.type,
      body: source.type === 'TEXT' ? source.body : '',
      media: source.media,
      forwardedFromMessageId: source.id,
    };
    let result;
    try {
      result = await this.store.send({
        senderId: viewer.id,
        recipientId: recipient.id,
        clientOperationId,
        content,
        now: new Date(),
      });
    } catch (error) {
      if (error instanceof MessagingPermissionDeniedError) {
        throw new ApiHttpException(
          'MESSAGING_UNAVAILABLE',
          'Messaging is unavailable for this profile.',
          403,
        );
      }
      if (error instanceof MessageOperationConflictError) {
        throw new ApiHttpException(
          'MESSAGE_OPERATION_CONFLICT',
          'This message operation conflicts with an earlier request.',
          409,
        );
      }
      throw error;
    }
    if (result.created && result.notification) {
      this.realtime.publish(
        recipient.id,
        this.realtime.event({
          sender: viewer,
          message: result.message,
          recipientUnreadCount: result.recipientUnreadCount,
          recipientTotalUnreadCount: result.recipientTotalUnreadCount,
          notification: result.notification,
        }),
      );
    }
    return this.message(result.message, viewer.id);
  }

  async conversations(
    identity: FirebaseIdentity,
    input: { limit: number; cursor?: string },
  ) {
    const viewer = await this.viewer(identity);
    this.validateLimit(input.limit);
    const after = input.cursor
      ? this.decodeConversationCursor(input.cursor, viewer.publicId)
      : undefined;
    const rows = await this.store.conversations(viewer.id, input.limit, after);
    const items = rows.slice(0, input.limit);
    const last = items.at(-1);
    return {
      items: items.map((row) => {
        const peer =
          row.profileLowId === viewer.id ? row.profileHigh : row.profileLow;
        return {
          conversationId: row.id,
          peer: this.publicProfile(peer),
          latestMessage: this.message(row.latestMessage, viewer.id),
          updatedAt: row.updatedAt.toISOString(),
          unreadCount: row.unreadCount,
          deliveryCandidateMessageId: row.deliveryCandidateMessageId,
        };
      }),
      nextCursor:
        rows.length > input.limit && last
          ? this.encodeCursor({
              owner: viewer.publicId,
              at: last.updatedAt.toISOString(),
              id: last.id,
            })
          : null,
    };
  }

  async history(
    identity: FirebaseIdentity,
    publicProfileId: string,
    input: { limit: number; cursor?: string },
  ) {
    const viewer = await this.viewer(identity);
    this.validateLimit(input.limit);
    if (!uuid.test(publicProfileId)) this.unavailable();
    const peer = await this.store.profileByPublicId(publicProfileId);
    if (!peer) this.unavailable();
    if (viewer.id === peer.id) {
      throw new ApiHttpException(
        'MESSAGE_SELF_NOT_ALLOWED',
        'You cannot message your own profile.',
        400,
      );
    }
    const after = input.cursor
      ? this.decodeMessageCursor(input.cursor, viewer.publicId, peer.publicId)
      : undefined;
    const rows = await this.store.history(
      viewer.id,
      peer.id,
      input.limit,
      after,
    );
    const source = rows?.messages ?? [];
    const items = source.slice(0, input.limit);
    const last = items.at(-1);
    return {
      peer: this.publicProfile(peer),
      canSend:
        peer.active &&
        (await this.profileBlocks.canProfilesMessage(viewer.id, peer.id)),
      items: items.map((message) => this.message(message, viewer.id)),
      receipt: this.receipt(rows?.peerReceipt),
      nextCursor:
        source.length > input.limit && last
          ? this.encodeCursor({
              owner: viewer.publicId,
              peer: peer.publicId,
              at: last.createdAt.toISOString(),
              id: last.id,
            })
          : null,
    };
  }

  async events(identity: FirebaseIdentity) {
    const viewer = await this.viewer(identity);
    return this.realtime.stream(viewer.id);
  }

  async unreadCount(identity: FirebaseIdentity) {
    const viewer = await this.viewer(identity);
    return { count: await this.store.unreadCount(viewer.id) };
  }

  async markDelivered(
    identity: FirebaseIdentity,
    publicProfileId: string,
    throughMessageId: string,
  ) {
    return this.acknowledge(
      identity,
      publicProfileId,
      throughMessageId,
      false,
    );
  }

  async markRead(
    identity: FirebaseIdentity,
    publicProfileId: string,
    throughMessageId: string,
  ) {
    return this.acknowledge(identity, publicProfileId, throughMessageId, true);
  }

  private async acknowledge(
    identity: FirebaseIdentity,
    publicProfileId: string,
    throughMessageId: string,
    read: boolean,
  ) {
    const viewer = await this.viewer(identity);
    if (!uuid.test(publicProfileId) || !uuid.test(throughMessageId)) {
      this.unavailable();
    }
    const peer = await this.store.profileByPublicId(publicProfileId);
    if (!peer || peer.id === viewer.id) this.unavailable();
    const acknowledgement = {
      viewerId: viewer.id,
      peerId: peer.id,
      throughMessageId,
      now: new Date(),
    };
    const result = read
      ? await this.store.markRead(acknowledgement)
      : await this.store.markDelivered(acknowledgement);
    if (!result) this.unavailable();
    if (result.changed) {
      this.realtime.publish(
        peer.id,
        this.realtime.receiptEvent({ viewer, state: result }),
      );
    }
    return {
      conversationId: result.conversationId,
      unreadCount: result.unreadCount,
      totalUnreadCount: result.totalUnreadCount,
      receipt: this.receipt(result.receipt),
    };
  }

  private async viewer(identity: FirebaseIdentity) {
    if (!identity.emailVerified) this.forbidden();
    const profile = await this.store.viewer(identity.uid);
    if (!profile) this.forbidden();
    return profile!;
  }

  private publicProfile(profile: MessageProfile) {
    return {
      publicProfileId: profile.publicId,
      displayName: profile.active ? profile.name : 'Unavailable profile',
      avatarRef: profile.active ? profile.avatarKey : null,
      available: profile.active,
    };
  }

  private message(message: PrivateMessageRecord, viewerId: string) {
    const deleted = message.deletedForEveryoneAt !== null && message.deletedForEveryoneAt !== undefined;
    return {
      id: message.id,
      type: message.type,
      body: !deleted && message.type === 'TEXT' ? message.body : null,
      media: deleted ? null : message.media,
      image: deleted ? null : message.image ?? null,
      images: deleted ? [] : message.images ?? (message.image ? [message.image] : []),
      replyTo: message.replyTo
        ? {
            id: message.replyTo.id,
            type: message.replyTo.type,
            body:
              message.replyTo.unavailable || message.replyTo.type !== 'TEXT'
                ? null
                : message.replyTo.body,
            isMine: message.replyTo.isMine,
            unavailable: message.replyTo.unavailable,
          }
        : null,
      editedAt: message.editedAt?.toISOString() ?? null,
      deletedForEveryone: deleted,
      forwarded: message.forwarded ?? false,
      reactions: message.reactions ?? [],
      myReaction: message.myReaction ?? null,
      starred: message.starred ?? false,
      pinned: message.pinned ?? false,
      createdAt: message.createdAt.toISOString(),
      isMine: message.senderProfileId === viewerId,
    };
  }

  private requestContent(input: {
    type: string;
    body?: string;
    media?: { provider: string; mediaId: string };
    imageUploadId?: string;
    imageUploadIds?: string[];
    replyToMessageId?: string;
  }): {
    identity: PrivateMessageIdentity;
    media: { type: 'GIF' | 'STICKER'; provider: string; mediaId: string } | null;
    imageUploadIds: string[];
  } {
    if (input.replyToMessageId && !uuid.test(input.replyToMessageId)) {
      this.invalidMessage();
    }
    if (input.type === 'TEXT') {
      if (
        input.media !== undefined ||
        input.imageUploadId !== undefined ||
        input.imageUploadIds !== undefined
      ) {
        this.invalidMessage();
      }
      const body = input.body?.trim() ?? '';
      if (body.length === 0 || body.length > PRIVATE_MESSAGE_MAX_LENGTH) {
        this.invalidMessage();
      }
      return {
        identity: {
          type: 'TEXT',
          body,
          mediaSource: null,
          mediaId: null,
          replyToMessageId: input.replyToMessageId ?? null,
        },
        media: null,
        imageUploadIds: [],
      };
    }
    if (input.type === 'IMAGE') {
      const imageUploadIds = input.imageUploadIds ??
        (input.imageUploadId ? [input.imageUploadId] : []);
      if (
        (input.body?.trim() ?? '').length > 0 ||
        input.media !== undefined ||
        (input.imageUploadId !== undefined && input.imageUploadIds !== undefined) ||
        imageUploadIds.length < 1 ||
        imageUploadIds.length > 10 ||
        new Set(imageUploadIds).size !== imageUploadIds.length ||
        imageUploadIds.some((value) => !uuid.test(value))
      ) {
        this.invalidMessage();
      }
      return {
        identity: {
          type: 'IMAGE',
          body: '',
          mediaSource: null,
          mediaId: imageUploadIds[0]!,
          imageUploadIds,
          replyToMessageId: input.replyToMessageId ?? null,
        },
        media: null,
        imageUploadIds,
      };
    }
    if (input.imageUploadId !== undefined || input.imageUploadIds !== undefined) {
      this.invalidMessage();
    }
    if ((input.body?.trim() ?? '').length > 0 || !input.media) {
      this.invalidMessage();
    }
    const type = input.type as 'GIF' | 'STICKER';
    const expectedSource = type === 'GIF' ? 'TENOR' : 'TOBY_TV';
    const mediaId = input.media.mediaId.trim();
    if (
      input.media.provider !== expectedSource ||
      mediaId.length === 0 ||
      mediaId.length > 128
    ) {
      this.invalidMessage();
    }
    return {
      identity: {
        type,
        body: '',
        mediaSource: expectedSource,
        mediaId,
        replyToMessageId: input.replyToMessageId ?? null,
      },
      media: { type, provider: expectedSource, mediaId },
      imageUploadIds: [],
    };
  }

  private async resolvedContent(request: {
    identity: PrivateMessageIdentity;
    media: { type: 'GIF' | 'STICKER'; provider: string; mediaId: string } | null;
    imageUploadIds: string[];
  }): Promise<PrivateMessageContent> {
    if (request.imageUploadIds.length > 0) {
      return {
        type: 'IMAGE',
        body: '',
        media: null,
        imageUploadId: request.imageUploadIds[0],
        imageUploadIds: request.imageUploadIds,
        replyToMessageId: request.identity.replyToMessageId,
      };
    }
    if (!request.media) {
      return {
        type: 'TEXT',
        body: request.identity.body,
        media: null,
        replyToMessageId: request.identity.replyToMessageId,
      };
    }
    const media = await this.socialMedia.resolve(request.media);
    if (
      media.type !== request.identity.type ||
      media.source !== request.identity.mediaSource ||
      media.mediaId !== request.identity.mediaId
    ) {
      this.invalidMessage();
    }
    return {
      type: request.media.type,
      body: '',
      media,
      replyToMessageId: request.identity.replyToMessageId,
    };
  }

  private async publishMutation(
    viewer: MessageProfile,
    message: PrivateMessageRecord,
    type: 'MESSAGE_UPDATED' | 'MESSAGE_DELETED' | 'MESSAGE_REACTION_UPDATED',
  ) {
    const peer = await this.store.peerForMessage(viewer.id, message.id);
    if (!peer) return;
    this.realtime.publish(
      peer.id,
      this.realtime.mutationEvent({ type, actor: viewer, message }),
    );
  }

  private receipt(
    receipt?: {
      deliveredThrough: {
        messageId: string;
        messageCreatedAt: Date;
        acknowledgedAt: Date;
      } | null;
      readThrough: {
        messageId: string;
        messageCreatedAt: Date;
        acknowledgedAt: Date;
      } | null;
    },
  ) {
    const cursor = (
      value:
        | {
            messageId: string;
            messageCreatedAt: Date;
            acknowledgedAt: Date;
          }
        | null
        | undefined,
    ) =>
      value
        ? {
            messageId: value.messageId,
            messageCreatedAt: value.messageCreatedAt.toISOString(),
            acknowledgedAt: value.acknowledgedAt.toISOString(),
          }
        : null;
    return {
      deliveredThrough: cursor(receipt?.deliveredThrough),
      readThrough: cursor(receipt?.readThrough),
    };
  }

  private validateLimit(limit: number) {
    if (!Number.isInteger(limit) || limit < 1 || limit > 50) {
      throw new ApiHttpException('INVALID_PAGE', 'Invalid page.', 400);
    }
  }

  private encodeCursor(value: Record<string, string>) {
    return Buffer.from(JSON.stringify(value)).toString('base64url');
  }

  private decodeConversationCursor(
    value: string,
    owner: string,
  ): ConversationPagePosition {
    const decoded = this.decodeCursor(value);
    if (decoded.owner !== owner) this.invalidCursor();
    return {
      updatedAt: this.cursorDate(decoded.at),
      conversationId: this.cursorUuid(decoded.id),
    };
  }

  private decodeMessageCursor(
    value: string,
    owner: string,
    peer: string,
  ): MessagePagePosition {
    const decoded = this.decodeCursor(value);
    if (decoded.owner !== owner || decoded.peer !== peer) this.invalidCursor();
    return {
      createdAt: this.cursorDate(decoded.at),
      messageId: this.cursorUuid(decoded.id),
    };
  }

  private decodeCursor(value: string): Record<string, unknown> {
    try {
      if (value.length > 512) throw new Error();
      const decoded = JSON.parse(
        Buffer.from(value, 'base64url').toString('utf8'),
      );
      if (!decoded || typeof decoded !== 'object') throw new Error();
      return decoded as Record<string, unknown>;
    } catch {
      this.invalidCursor();
    }
  }

  private cursorDate(value: unknown) {
    if (typeof value !== 'string') this.invalidCursor();
    const date = new Date(value);
    if (!Number.isFinite(date.getTime())) this.invalidCursor();
    return date;
  }

  private cursorUuid(value: unknown) {
    if (typeof value !== 'string' || !uuid.test(value)) this.invalidCursor();
    return value;
  }

  private invalidCursor(): never {
    throw new ApiHttpException('INVALID_CURSOR', 'Invalid page cursor.', 400);
  }

  private invalidMessage(): never {
    throw new ApiHttpException(
      'INVALID_MESSAGE',
      `Send text containing 1-${PRIVATE_MESSAGE_MAX_LENGTH} characters or one valid media item.`,
      400,
    );
  }

  private forbidden(): never {
    throw new ApiHttpException('FORBIDDEN', 'Access is forbidden.', 403);
  }

  private unavailable(): never {
    throw new ApiHttpException(
      'PROFILE_NOT_AVAILABLE',
      'This profile is unavailable.',
      404,
    );
  }
}
