import { randomUUID } from 'node:crypto';
import { readFileSync } from 'node:fs';

import { validate } from 'class-validator';
import { plainToInstance } from 'class-transformer';
import { filter, firstValueFrom } from 'rxjs';
import { describe, expect, it, vi } from 'vitest';

import type { FirebaseIdentity } from '../src/auth/domain/auth.models.js';
import { AccessTokenGuard } from '../src/auth/presentation/access-token.guard.js';
import {
  ConversationPageDto,
  MessageController,
  MessageHistoryPageDto,
  SendMessageDto,
} from '../src/messaging/message.controller.js';
import {
  MessageImageUnavailableError,
  MessageOperationConflictError,
  MessagingPermissionDeniedError,
  type ConversationPagePosition,
  type ConversationRecord,
  type ConversationReceiptRecord,
  type MessagePagePosition,
  type MessageProfile,
  type MessageStore,
  type PrivateMessageContent,
  type PrivateMessageIdentity,
  type PrivateMessageRecord,
} from '../src/messaging/message.models.js';
import { MessageService } from '../src/messaging/message.service.js';
import { MessageRealtimeService } from '../src/messaging/message-realtime.service.js';
import { PrismaMessageStore } from '../src/messaging/prisma-message.store.js';
import type { PrismaService } from '../src/prisma/prisma.service.js';
import { canProfilesMessageInTransaction } from '../src/profile-blocks/messaging-permission.js';
import type { ProfileBlockService } from '../src/profile-blocks/profile-block.service.js';
import type { SocialMediaService } from '../src/social-media/application/social-media.service.js';
import type { SocialMediaAsset } from '../src/social-media/domain/social-media.models.js';

interface MemoryConversation {
  id: string;
  low: string;
  high: string;
  updatedAt: Date;
  messages: PrivateMessageRecord[];
}

class MemoryMessageStore implements MessageStore {
  profiles: MessageProfile[] = ['a', 'b', 'c'].map((name) => ({
    id: randomUUID(),
    publicId: randomUUID(),
    name,
    avatarKey: `${name}.webp`,
    active: true,
  }));
  accepted = new Set<string>();
  blocked = new Set<string>();
  conversationsByPair = new Map<string, MemoryConversation>();
  operations = new Map<
    string,
    { pair: string; content: string; message: PrivateMessageRecord }
  >();
  unread = new Map<string, number>();
  receipts = new Map<string, ConversationReceiptRecord>();
  reactions = new Map<string, Map<string, string>>();
  preferences = new Map<string, { starred: boolean; pinned: boolean; hidden: boolean }>();

  pair(a: string, b: string) {
    return [a, b].sort().join(':');
  }

  direction(a: string, b: string) {
    return `${a}:${b}`;
  }

  allowed(a: string, b: string) {
    return (
      this.accepted.has(this.pair(a, b)) &&
      !this.blocked.has(this.direction(a, b)) &&
      !this.blocked.has(this.direction(b, a))
    );
  }

  async viewer(firebaseUid: string) {
    return this.profiles.find((profile) => profile.name === firebaseUid) ?? null;
  }

  async publicProfile(publicId: string) {
    return (
      this.profiles.find(
        (profile) => profile.publicId === publicId && profile.active,
      ) ?? null
    );
  }

  async profileByPublicId(publicId: string) {
    return this.profiles.find((profile) => profile.publicId === publicId) ?? null;
  }

  async peerForMessage(viewerId: string, messageId: string) {
    const message = await this.messageForAction(viewerId, messageId);
    if (!message) return null;
    const conversation = [...this.conversationsByPair.values()].find(
      (row) => row.id === message.conversationId,
    )!;
    const peerId = conversation.low === viewerId ? conversation.high : conversation.low;
    return this.profiles.find((profile) => profile.id === peerId) ?? null;
  }

  async existingOperation(input: {
    senderId: string;
    recipientId: string;
    clientOperationId: string;
    identity: PrivateMessageIdentity;
  }) {
    const existing = this.operations.get(
      `${input.senderId}:${input.clientOperationId}`,
    );
    if (!existing) return null;
    if (
      existing.pair !== this.pair(input.senderId, input.recipientId) ||
      existing.content !== this.identityKey(input.identity)
    ) {
      throw new MessageOperationConflictError();
    }
    return existing.message;
  }

  async send(input: {
    senderId: string;
    recipientId: string;
    clientOperationId: string;
    content: PrivateMessageContent;
    now: Date;
  }) {
    const pair = this.pair(input.senderId, input.recipientId);
    const operationKey = `${input.senderId}:${input.clientOperationId}`;
    const existing = this.operations.get(operationKey);
    if (existing) {
      if (
        existing.pair !== pair ||
        existing.content !== this.contentKey(input.content)
      ) {
        throw new MessageOperationConflictError();
      }
      return {
        message: existing.message,
        created: false,
        recipientUnreadCount: this.unread.get(input.recipientId) ?? 0,
        recipientTotalUnreadCount: this.unread.get(input.recipientId) ?? 0,
        notification: null,
      };
    }
    if (!this.allowed(input.senderId, input.recipientId)) {
      throw new MessagingPermissionDeniedError();
    }
    const [low, high] = pair.split(':') as [string, string];
    const conversation =
      this.conversationsByPair.get(pair) ??
      ({
        id: randomUUID(),
        low,
        high,
        updatedAt: input.now,
        messages: [],
      } satisfies MemoryConversation);
    this.conversationsByPair.set(pair, conversation);
    const imageUploadIds = input.content.imageUploadIds ??
      (input.content.imageUploadId ? [input.content.imageUploadId] : []);
    const images = imageUploadIds.map((uploadId) => ({
      uploadId,
      previewRef: `https://cdn.example.test/${uploadId}.png?v=1`,
      mediaRef: `https://cdn.example.test/${uploadId}.png?v=1`,
      width: 1200,
      height: 900,
      altText: 'Photo',
    }));
    const message: PrivateMessageRecord = {
      id: randomUUID(),
      clientOperationId: input.clientOperationId,
      conversationId: conversation.id,
      senderProfileId: input.senderId,
      type: input.content.type,
      body: input.content.body,
      media: input.content.media,
      image: input.content.type === 'IMAGE' ? images[0] ?? null : null,
      images: input.content.type === 'IMAGE' ? images : [],
      replyTo: input.content.replyToMessageId
        ? this.messageForId(input.content.replyToMessageId, input.senderId)
        : null,
      forwarded: input.content.forwardedFromMessageId != null,
      createdAt: input.now,
    };
    conversation.messages.unshift(message);
    conversation.updatedAt = input.now;
    this.operations.set(operationKey, {
      pair,
      content: this.contentKey(input.content),
      message,
    });
    const recipientUnreadCount = (this.unread.get(input.recipientId) ?? 0) + 1;
    this.unread.set(input.recipientId, recipientUnreadCount);
    return {
      message,
      created: true,
      recipientUnreadCount,
      recipientTotalUnreadCount: recipientUnreadCount,
      notification: {
        id: randomUUID(),
        title: 'New message',
        body: 'sent you a message.',
        createdAt: input.now,
      },
    };
  }

  async conversations(
    viewerId: string,
    limit: number,
    after?: ConversationPagePosition,
  ) {
    return [...this.conversationsByPair.values()]
      .filter((row) => row.low === viewerId || row.high === viewerId)
      .filter(
        (row) =>
          !after ||
          row.updatedAt < after.updatedAt ||
          (+row.updatedAt === +after.updatedAt && row.id < after.conversationId),
      )
      .sort(
        (a, b) => +b.updatedAt - +a.updatedAt || b.id.localeCompare(a.id),
      )
      .slice(0, limit + 1)
      .map((row): ConversationRecord => ({
        id: row.id,
        profileLowId: row.low,
        profileHighId: row.high,
        updatedAt: row.updatedAt,
        profileLow: this.profiles.find((profile) => profile.id === row.low)!,
        profileHigh: this.profiles.find((profile) => profile.id === row.high)!,
        latestMessage: row.messages[0]!,
        unreadCount: this.unread.get(viewerId) ?? 0,
        deliveryCandidateMessageId:
          row.messages[0]!.senderProfileId !== viewerId &&
          this.receipts.get(`${row.id}:${viewerId}`)?.deliveredThrough
            ?.messageId !== row.messages[0]!.id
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
    const row = this.conversationsByPair.get(this.pair(viewerId, peerId));
    if (!row || (row.low !== viewerId && row.high !== viewerId)) return null;
    return {
      messages: row.messages
        .filter(
          (message) =>
            !after ||
            message.createdAt < after.createdAt ||
            (+message.createdAt === +after.createdAt &&
              message.id < after.messageId),
        )
        .slice(0, limit + 1),
      peerReceipt:
        this.receipts.get(`${row.id}:${peerId}`) ?? {
          deliveredThrough: null,
          readThrough: null,
        },
    };
  }

  async unreadCount(viewerId: string) {
    return this.unread.get(viewerId) ?? 0;
  }

  async messageForAction(viewerId: string, messageId: string) {
    const conversation = [...this.conversationsByPair.values()].find(
      (row) =>
        (row.low === viewerId || row.high === viewerId) &&
        row.messages.some((message) => message.id === messageId),
    );
    const source = conversation?.messages.find((message) => message.id === messageId);
    if (!source) return null;
    const preference = this.preferences.get(`${messageId}:${viewerId}`);
    if (preference?.hidden) return null;
    const reactions = this.reactions.get(messageId) ?? new Map();
    const counts = new Map<string, number>();
    for (const value of reactions.values()) counts.set(value, (counts.get(value) ?? 0) + 1);
    return {
      ...source,
      reactions: [...counts].map(([reaction, count]) => ({
        reaction,
        count,
        reactedByViewer: reactions.get(viewerId) === reaction,
      })),
      myReaction: reactions.get(viewerId) ?? null,
      starred: preference?.starred ?? false,
      pinned: preference?.pinned ?? false,
    };
  }

  async messageInfo(viewerId: string, messageId: string) {
    const message = await this.messageForAction(viewerId, messageId);
    if (!message || message.senderProfileId !== viewerId) return null;
    const conversation = [...this.conversationsByPair.values()].find(
      (row) => row.id === message.conversationId,
    )!;
    const peerId = conversation.low === viewerId ? conversation.high : conversation.low;
    return {
      message,
      receipt:
        this.receipts.get(`${conversation.id}:${peerId}`) ?? {
          deliveredThrough: null,
          readThrough: null,
        },
    };
  }

  async editMessage(input: { viewerId: string; messageId: string; body: string; now: Date }) {
    const message = await this.messageForAction(input.viewerId, input.messageId);
    if (
      !message ||
      message.senderProfileId !== input.viewerId ||
      message.type !== 'TEXT' ||
      input.now.getTime() - message.createdAt.getTime() > 60_000
    ) return null;
    const stored = this.rawMessage(input.messageId)!;
    stored.body = input.body;
    stored.editedAt = input.now;
    return this.messageForAction(input.viewerId, input.messageId);
  }

  async setReaction(input: { viewerId: string; messageId: string; reaction: string | null; now: Date }) {
    const message = await this.messageForAction(input.viewerId, input.messageId);
    if (!message || message.deletedForEveryoneAt) return null;
    const values = this.reactions.get(input.messageId) ?? new Map<string, string>();
    if (input.reaction === null) values.delete(input.viewerId);
    else values.set(input.viewerId, input.reaction);
    this.reactions.set(input.messageId, values);
    return this.messageForAction(input.viewerId, input.messageId);
  }

  async setPreference(input: { viewerId: string; messageId: string; kind: 'STAR' | 'PIN'; enabled: boolean; now: Date }) {
    const message = await this.messageForAction(input.viewerId, input.messageId);
    if (!message) return null;
    const key = `${input.messageId}:${input.viewerId}`;
    const value = this.preferences.get(key) ?? { starred: false, pinned: false, hidden: false };
    if (input.kind === 'STAR') value.starred = input.enabled;
    else value.pinned = input.enabled;
    this.preferences.set(key, value);
    return this.messageForAction(input.viewerId, input.messageId);
  }

  async deleteMessage(input: { viewerId: string; messageId: string; scope: 'ME' | 'EVERYONE'; now: Date }) {
    const message = await this.messageForAction(input.viewerId, input.messageId);
    if (!message) return null;
    if (input.scope === 'ME') {
      const key = `${input.messageId}:${input.viewerId}`;
      const value = this.preferences.get(key) ?? { starred: false, pinned: false, hidden: false };
      value.hidden = true;
      this.preferences.set(key, value);
      return message;
    }
    if (
      message.senderProfileId !== input.viewerId ||
      input.now.getTime() - message.createdAt.getTime() > 15 * 60_000
    ) return null;
    const stored = this.rawMessage(input.messageId)!;
    stored.deletedForEveryoneAt = input.now;
    for (const conversation of this.conversationsByPair.values()) {
      for (const candidate of conversation.messages) {
        if (candidate.replyTo?.id === message.id) {
          candidate.replyTo = { ...candidate.replyTo, body: '', unavailable: true };
        }
      }
    }
    return this.messageForAction(input.viewerId, input.messageId);
  }

  async forwardTargets(viewerId: string, limit: number) {
    return this.profiles
      .filter((profile) => profile.id !== viewerId && this.allowed(viewerId, profile.id))
      .slice(0, limit);
  }

  async markRead(input: {
    viewerId: string;
    peerId: string;
    throughMessageId: string;
    now: Date;
  }) {
    return this.acknowledge(input, true);
  }

  async markDelivered(input: {
    viewerId: string;
    peerId: string;
    throughMessageId: string;
    now: Date;
  }) {
    return this.acknowledge(input, false);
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
    const conversation = this.conversationsByPair.get(
      this.pair(input.viewerId, input.peerId),
    );
    const through = conversation?.messages.find(
      (item) =>
        item.id === input.throughMessageId &&
        item.senderProfileId === input.peerId,
    );
    if (!conversation || !through) return null;
    const key = `${conversation.id}:${input.viewerId}`;
    const current =
      this.receipts.get(key) ??
      ({ deliveredThrough: null, readThrough: null } satisfies ConversationReceiptRecord);
    const cursor = {
      messageId: through.id,
      messageCreatedAt: through.createdAt,
      acknowledgedAt: input.now,
    };
    const isAfter = (
      candidate: typeof cursor,
      existing: ConversationReceiptRecord['deliveredThrough'],
    ) =>
      existing === null ||
      candidate.messageCreatedAt > existing.messageCreatedAt ||
      (+candidate.messageCreatedAt === +existing.messageCreatedAt &&
        candidate.messageId > existing.messageId);
    const deliveredAdvanced = isAfter(cursor, current.deliveredThrough);
    const readAdvanced = read && isAfter(cursor, current.readThrough);
    const receipt = {
      deliveredThrough: deliveredAdvanced ? cursor : current.deliveredThrough,
      readThrough: readAdvanced ? cursor : current.readThrough,
    };
    this.receipts.set(key, receipt);
    if (readAdvanced) {
      const remaining = conversation.messages.filter(
        (message) =>
          message.senderProfileId === input.peerId &&
          (message.createdAt > through.createdAt ||
            (+message.createdAt === +through.createdAt && message.id > through.id)),
      ).length;
      this.unread.set(input.viewerId, remaining);
    }
    return {
      conversationId: conversation.id,
      unreadCount: this.unread.get(input.viewerId) ?? 0,
      totalUnreadCount: this.unread.get(input.viewerId) ?? 0,
      receipt,
      changed: deliveredAdvanced || readAdvanced,
    };
  }

  private contentKey(content: PrivateMessageContent) {
    return this.identityKey({
      type: content.type,
      body: content.body,
      mediaSource: content.media?.source ?? null,
      mediaId:
        content.imageUploadIds?.[0] ??
        content.imageUploadId ??
        content.media?.mediaId ??
        null,
      imageUploadIds:
        content.imageUploadIds ??
        (content.imageUploadId ? [content.imageUploadId] : []),
      replyToMessageId: content.replyToMessageId ?? null,
      forwardedFromMessageId: content.forwardedFromMessageId ?? null,
    });
  }

  private identityKey(identity: PrivateMessageIdentity) {
    return [
      identity.type,
      identity.body,
      identity.mediaSource ?? '',
      identity.mediaId ?? '',
      (identity.imageUploadIds ?? []).join(','),
      identity.replyToMessageId ?? '',
      identity.forwardedFromMessageId ?? '',
    ].join(':');
  }

  private messageForId(messageId: string, viewerId: string) {
    const message = this.rawMessage(messageId);
    return message
      ? {
          id: message.id,
          type: message.type,
          body: message.type === 'TEXT' ? message.body : '',
          isMine: message.senderProfileId === viewerId,
          unavailable: Boolean(message.deletedForEveryoneAt),
        }
      : null;
  }

  private rawMessage(messageId: string) {
    return [...this.conversationsByPair.values()]
      .flatMap((conversation) => conversation.messages)
      .find((candidate) => candidate.id === messageId);
  }
}

const identity = (uid: string): FirebaseIdentity => ({
  uid,
  email: 'fixture@example.test',
  emailVerified: true,
});

const resolvedMedia = (
  type: 'GIF' | 'STICKER',
  mediaId = type === 'GIF' ? 'gif-1' : randomUUID(),
): SocialMediaAsset => ({
  type,
  source: type === 'GIF' ? 'TENOR' : 'TOBY_TV',
  mediaId,
  previewRef:
    type === 'GIF'
      ? `https://media.tenor.com/${mediaId}/tiny.gif`
      : `https://cdn.example.test/social/stickers/${mediaId}-preview.webp`,
  mediaRef:
    type === 'GIF'
      ? `https://media.tenor.com/${mediaId}/full.gif`
      : `https://cdn.example.test/social/stickers/${mediaId}.webp`,
  width: 320,
  height: 240,
  altText: type === 'GIF' ? 'Reaction GIF' : 'TOBY TV sticker',
});

function fixture() {
  const store = new MemoryMessageStore();
  const blocks = {
    canProfilesMessage: async (a: string, b: string) => store.allowed(a, b),
  } as unknown as ProfileBlockService;
  const realtime = new MessageRealtimeService();
  const socialMedia = {
    resolve: vi.fn(
      async (input: { type: string; mediaId: string }) =>
        resolvedMedia(input.type as 'GIF' | 'STICKER', input.mediaId),
    ),
  } as unknown as SocialMediaService;
  const service = new MessageService(store, blocks, realtime, socialMedia);
  const [a, b, c] = store.profiles as [
    MessageProfile,
    MessageProfile,
    MessageProfile,
  ];
  return { store, service, realtime, socialMedia, a, b, c };
}

const send = (recipientPublicProfileId: string, overrides = {}) => ({
  recipientPublicProfileId,
  clientOperationId: randomUUID(),
  type: 'TEXT',
  body: 'Hello',
  ...overrides,
});

const sendMedia = (
  recipientPublicProfileId: string,
  type: 'GIF' | 'STICKER',
  mediaId = type === 'GIF' ? 'gif-1' : randomUUID(),
  overrides = {},
) => ({
  recipientPublicProfileId,
  clientOperationId: randomUUID(),
  type,
  media: {
    provider: type === 'GIF' ? 'TENOR' : 'TOBY_TV',
    mediaId,
  },
  ...overrides,
});

const sendImage = (
  recipientPublicProfileId: string,
  imageUploadId = randomUUID(),
  overrides = {},
) => ({
  recipientPublicProfileId,
  clientOperationId: randomUUID(),
  type: 'IMAGE',
  imageUploadId,
  ...overrides,
});

describe('private text messaging', () => {
  it('keeps grouped image ordering compatible with message ON DELETE SET NULL', () => {
    const migration = readFileSync(
      new URL(
        '../prisma/migrations/20260918000200_grouped_image_set_null_safety/migration.sql',
        import.meta.url,
      ),
      'utf8',
    );
    expect(migration).toContain('"message_order" IS NULL OR "message_order" BETWEEN 0 AND 9');
    expect(migration).toContain('"message_id" IS NULL OR "message_order" IS NOT NULL');
    expect(migration).not.toMatch(/DROP\s+(TABLE|COLUMN)|TRUNCATE|DELETE\s+FROM|UPDATE\s+"/i);
    const schema = readFileSync(new URL('../prisma/schema.prisma', import.meta.url), 'utf8');
    expect(schema).toMatch(/message\s+PrivateMessage\?\s+@relation\([^\n]+onDelete: SetNull/);
  });

  it('allows a connected pair, derives sender and returns safe confirmed text', async () => {
    const { store, service, a, b } = fixture();
    store.accepted.add(store.pair(a.id, b.id));
    const result = await service.send(identity('a'), send(b.publicId, { body: '  Hello  ' }));
    expect(result).toMatchObject({ type: 'TEXT', body: 'Hello', isMine: true });
    expect(JSON.stringify(result)).not.toMatch(/senderProfileId|firebase|email|operation/i);
  });

  it('resolves and persists canonical GIF and Sticker messages without trusting client URLs', async () => {
    for (const type of ['GIF', 'STICKER'] as const) {
      const { store, service, socialMedia, a, b } = fixture();
      store.accepted.add(store.pair(a.id, b.id));
      const input = sendMedia(b.publicId, type) as ReturnType<
        typeof sendMedia
      > & { mediaRef?: string; previewRef?: string };
      input.mediaRef = 'https://malicious.example/media.gif';
      input.previewRef = 'https://malicious.example/preview.gif';
      const result = await service.send(identity('a'), input);
      expect(result).toMatchObject({
        type,
        body: null,
        isMine: true,
        media: {
          type,
          source: type === 'GIF' ? 'TENOR' : 'TOBY_TV',
          mediaId: input.media.mediaId,
        },
      });
      expect(JSON.stringify(result)).not.toContain('malicious.example');
      expect(socialMedia.resolve).toHaveBeenCalledWith({
        type,
        provider: input.media.provider,
        mediaId: input.media.mediaId,
      });
      expect(
        store.conversationsByPair.get(store.pair(a.id, b.id))!.messages[0]!
          .media,
      ).toEqual(result.media);
    }
  });

  it('deduplicates media retries and rejects operation reuse with different media', async () => {
    const { store, service, realtime, socialMedia, a, b } = fixture();
    store.accepted.add(store.pair(a.id, b.id));
    const publish = vi.spyOn(realtime, 'publish');
    const operation = sendMedia(b.publicId, 'GIF');
    const first = await service.send(identity('a'), operation);
    const duplicate = await service.send(identity('a'), operation);
    expect(duplicate.id).toBe(first.id);
    expect(store.conversationsByPair.get(store.pair(a.id, b.id))!.messages).toHaveLength(1);
    expect(await service.unreadCount(identity('b'))).toEqual({ count: 1 });
    expect(publish).toHaveBeenCalledTimes(1);
    expect(socialMedia.resolve).toHaveBeenCalledTimes(1);
    await expect(
      service.send(identity('a'), {
        ...operation,
        media: { ...operation.media, mediaId: 'different-gif' },
      }),
    ).rejects.toMatchObject({ status: 409 });
  });

  it('renders persisted GIF and Sticker history without provider or catalogue resolution', async () => {
    for (const type of ['GIF', 'STICKER'] as const) {
      const { store, service, socialMedia, a, b } = fixture();
      store.accepted.add(store.pair(a.id, b.id));
      await service.send(identity('a'), sendMedia(b.publicId, type));
      vi.mocked(socialMedia.resolve).mockClear();
      const history = await service.history(identity('b'), a.publicId, {
        limit: 40,
      });
      expect(history.items[0]).toMatchObject({ type, body: null });
      expect(socialMedia.resolve).not.toHaveBeenCalled();
    }
  });

  it('media messages use the existing realtime, unread and receipt pipeline', async () => {
    const { store, service, a, b } = fixture();
    store.accepted.add(store.pair(a.id, b.id));
    const receiver = await service.events(identity('b'));
    const event = firstValueFrom(
      receiver.pipe(filter((value) => value.type === 'MESSAGE_CREATED')),
    );
    const confirmed = await service.send(
      identity('a'),
      sendMedia(b.publicId, 'STICKER'),
    );
    expect((await event).data).toMatchObject({
      message: { id: confirmed.id, type: 'STICKER', body: null },
      conversationUnreadCount: 1,
      notification: { body: 'sent you a message.' },
    });
    expect(
      (await service.markDelivered(identity('b'), a.publicId, confirmed.id))
        .receipt.deliveredThrough!.messageId,
    ).toBe(confirmed.id);
    expect(
      (await service.markRead(identity('b'), a.publicId, confirmed.id)).receipt
        .readThrough!.messageId,
    ).toBe(confirmed.id);
  });

  it('sends one approved IMAGE identity through the existing idempotent pipeline', async () => {
    const { store, service, realtime, socialMedia, a, b } = fixture();
    store.accepted.add(store.pair(a.id, b.id));
    const publish = vi.spyOn(realtime, 'publish');
    const input = sendImage(b.publicId);
    const first = await service.send(identity('a'), input);
    const retried = await service.send(identity('a'), input);
    expect(first).toMatchObject({
      type: 'IMAGE',
      body: null,
      media: null,
      image: {
        uploadId: input.imageUploadId,
        width: 1200,
        height: 900,
      },
    });
    expect(retried.id).toBe(first.id);
    expect(await service.unreadCount(identity('b'))).toEqual({ count: 1 });
    expect(publish).toHaveBeenCalledTimes(1);
    expect(socialMedia.resolve).not.toHaveBeenCalled();
    expect(
      (await service.markDelivered(identity('b'), a.publicId, first.id)).receipt
        .deliveredThrough!.messageId,
    ).toBe(first.id);
    expect(
      (await service.markRead(identity('b'), a.publicId, first.id)).receipt
        .readThrough!.messageId,
    ).toBe(first.id);
  });

  it('sends multiple approved images as one ordered idempotent message', async () => {
    const { store, service, realtime, a, b } = fixture();
    store.accepted.add(store.pair(a.id, b.id));
    const publish = vi.spyOn(realtime, 'publish');
    const imageUploadIds = [randomUUID(), randomUUID(), randomUUID()];
    const input = {
      recipientPublicProfileId: b.publicId,
      clientOperationId: randomUUID(),
      type: 'IMAGE' as const,
      imageUploadIds,
    };

    const first = await service.send(identity('a'), input);
    const retried = await service.send(identity('a'), input);

    expect(first).toMatchObject({
      type: 'IMAGE',
      image: { uploadId: imageUploadIds[0] },
    });
    expect(first.images.map((image) => image.uploadId)).toEqual(imageUploadIds);
    expect(retried.id).toBe(first.id);
    expect(
      store.conversationsByPair.get(store.pair(a.id, b.id))!.messages,
    ).toHaveLength(1);
    expect(publish).toHaveBeenCalledTimes(1);
  });

  it('rejects duplicate or oversized grouped image selections', async () => {
    const { store, service, a, b } = fixture();
    store.accepted.add(store.pair(a.id, b.id));
    const repeated = randomUUID();

    await expect(
      service.send(identity('a'), {
        recipientPublicProfileId: b.publicId,
        clientOperationId: randomUUID(),
        type: 'IMAGE',
        imageUploadIds: [repeated, repeated],
      }),
    ).rejects.toMatchObject({ status: 400 });
    await expect(
      service.send(identity('a'), {
        recipientPublicProfileId: b.publicId,
        clientOperationId: randomUUID(),
        type: 'IMAGE',
        imageUploadIds: Array.from({ length: 11 }, () => randomUUID()),
      }),
    ).rejects.toMatchObject({ status: 400 });
  });

  it('rechecks messaging permission before final IMAGE creation', async () => {
    const { store, service, a, b } = fixture();
    store.accepted.add(store.pair(a.id, b.id));
    const input = sendImage(b.publicId);
    store.blocked.add(store.direction(b.id, a.id));
    await expect(service.send(identity('a'), input)).rejects.toMatchObject({
      status: 403,
    });
    expect(store.conversationsByPair.size).toBe(0);
  });

  it('rejects unconnected, pending and blocked pairs in both directions', async () => {
    for (const mode of ['unconnected', 'blocked-a', 'blocked-b'] as const) {
      const { store, service, a, b } = fixture();
      if (mode !== 'unconnected') store.accepted.add(store.pair(a.id, b.id));
      if (mode === 'blocked-a') store.blocked.add(store.direction(a.id, b.id));
      if (mode === 'blocked-b') store.blocked.add(store.direction(b.id, a.id));
      await expect(service.send(identity('a'), send(b.publicId))).rejects.toMatchObject({
        status: 403,
      });
    }
  });

  it('rejects media before external resolution when messaging permission is absent', async () => {
    const { service, socialMedia, b } = fixture();
    await expect(
      service.send(identity('a'), sendMedia(b.publicId, 'GIF')),
    ).rejects.toMatchObject({ status: 403 });
    expect(socialMedia.resolve).not.toHaveBeenCalled();
  });

  it('rejects self messaging, unavailable recipients and unverified identities', async () => {
    const { service, a } = fixture();
    await expect(service.send(identity('a'), send(a.publicId))).rejects.toMatchObject({ status: 400 });
    await expect(service.send(identity('a'), send(randomUUID()))).rejects.toMatchObject({ status: 404 });
    await expect(
      service.send({ ...identity('a'), emailVerified: false }, send(a.publicId)),
    ).rejects.toMatchObject({ status: 403 });
  });

  it('deduplicates a sender operation and rejects conflicting reuse', async () => {
    const { store, service, a, b, c } = fixture();
    store.accepted.add(store.pair(a.id, b.id));
    store.accepted.add(store.pair(a.id, c.id));
    const operation = send(b.publicId);
    const first = await service.send(identity('a'), operation);
    const duplicate = await service.send(identity('a'), operation);
    expect(duplicate.id).toBe(first.id);
    expect(store.conversationsByPair.get(store.pair(a.id, b.id))!.messages).toHaveLength(1);
    await expect(
      service.send(identity('a'), { ...operation, recipientPublicProfileId: c.publicId }),
    ).rejects.toMatchObject({ status: 409 });
  });

  it('emits one committed receiver event and one notification for an idempotent send', async () => {
    const { store, service, realtime, a, b } = fixture();
    store.accepted.add(store.pair(a.id, b.id));
    const publish = vi.spyOn(realtime, 'publish');
    const receiver = await service.events(identity('b'));
    const event = firstValueFrom(
      receiver.pipe(filter((value) => value.type === 'MESSAGE_CREATED')),
    );
    const operation = send(b.publicId);
    const first = await service.send(identity('a'), operation);
    const duplicate = await service.send(identity('a'), operation);
    expect(duplicate.id).toBe(first.id);
    expect((await event).data).toMatchObject({
      type: 'MESSAGE_CREATED',
      conversationUnreadCount: 1,
      totalUnreadCount: 1,
      notification: {
        type: 'MESSAGE_RECEIVED',
        body: 'sent you a message.',
      },
    });
    expect(publish).toHaveBeenCalledTimes(1);
    expect(JSON.stringify((await service.unreadCount(identity('b'))))).not.toMatch(
      /firebase|email|body/i,
    );
  });

  it('keeps a committed message SENT until the recipient acknowledges synchronization', async () => {
    const { store, service, a, b } = fixture();
    store.accepted.add(store.pair(a.id, b.id));
    const receiver = await service.events(identity('b'));
    const emitted = firstValueFrom(
      receiver.pipe(filter((value) => value.type === 'MESSAGE_CREATED')),
    );
    await service.send(identity('a'), send(b.publicId));
    await emitted;
    const history = await service.history(identity('a'), b.publicId, {
      limit: 40,
    });
    expect(history.receipt).toEqual({
      deliveredThrough: null,
      readThrough: null,
    });
  });

  it('delivery acknowledgement is authenticated, emits to the sender and does not imply Read', async () => {
    const { store, service, realtime, a, b, c } = fixture();
    store.accepted.add(store.pair(a.id, b.id));
    const confirmed = await service.send(identity('a'), send(b.publicId));
    const senderStream = await service.events(identity('a'));
    const unrelatedStream = await service.events(identity('c'));
    const senderReceipt = firstValueFrom(
      senderStream.pipe(
        filter((value) => value.type === 'CONVERSATION_RECEIPT_UPDATED'),
      ),
    );
    const unrelated = vi.fn();
    const subscription = unrelatedStream
      .pipe(filter((value) => value.type === 'CONVERSATION_RECEIPT_UPDATED'))
      .subscribe(unrelated);
    const publish = vi.spyOn(realtime, 'publish');
    const result = await service.markDelivered(
      identity('b'),
      a.publicId,
      confirmed.id,
    );
    expect(result.receipt.deliveredThrough).toMatchObject({
      messageId: confirmed.id,
    });
    expect(result.receipt.readThrough).toBeNull();
    const receiptEvent = (await senderReceipt).data;
    expect(receiptEvent).toMatchObject({
      type: 'CONVERSATION_RECEIPT_UPDATED',
      receipt: {
        deliveredThrough: { messageId: confirmed.id },
        readThrough: null,
      },
    });
    expect(JSON.stringify(receiptEvent)).not.toMatch(
      /firebaseUid|email|senderProfileId|recipientProfileId|lastSeen|socket/i,
    );
    expect(publish).toHaveBeenCalledWith(a.id, expect.any(Object));
    expect(unrelated).not.toHaveBeenCalled();
    subscription.unsubscribe();
  });

  it('conversation reconciliation exposes only an unacknowledged latest incoming delivery candidate', async () => {
    const { store, service, a, b } = fixture();
    store.accepted.add(store.pair(a.id, b.id));
    const confirmed = await service.send(identity('a'), send(b.publicId));
    const before = await service.conversations(identity('b'), { limit: 20 });
    expect(before.items[0]!.deliveryCandidateMessageId).toBe(confirmed.id);
    await service.markDelivered(identity('b'), a.publicId, confirmed.id);
    const after = await service.conversations(identity('b'), { limit: 20 });
    expect(after.items[0]!.deliveryCandidateMessageId).toBeNull();
  });

  it('Read implies Delivered and stale acknowledgements cannot regress either cursor', async () => {
    const { store, service, a, b } = fixture();
    store.accepted.add(store.pair(a.id, b.id));
    const first = await service.send(identity('a'), send(b.publicId, { body: 'M1' }));
    await new Promise((resolve) => setTimeout(resolve, 2));
    const second = await service.send(identity('a'), send(b.publicId, { body: 'M2' }));
    await new Promise((resolve) => setTimeout(resolve, 2));
    const third = await service.send(identity('a'), send(b.publicId, { body: 'M3' }));

    const read = await service.markRead(identity('b'), a.publicId, third.id);
    expect(read).toMatchObject({ unreadCount: 0, totalUnreadCount: 0 });
    expect(read.receipt.deliveredThrough!.messageId).toBe(third.id);
    expect(read.receipt.readThrough!.messageId).toBe(third.id);

    const staleDelivery = await service.markDelivered(
      identity('b'),
      a.publicId,
      first.id,
    );
    const staleRead = await service.markRead(identity('b'), a.publicId, second.id);
    expect(staleDelivery.receipt.deliveredThrough!.messageId).toBe(third.id);
    expect(staleRead.receipt.readThrough!.messageId).toBe(third.id);
    expect(staleRead.unreadCount).toBe(0);
  });

  it('rejects receipt acknowledgement for another conversation or an own message', async () => {
    const { store, service, a, b, c } = fixture();
    store.accepted.add(store.pair(a.id, b.id));
    store.accepted.add(store.pair(a.id, c.id));
    const toB = await service.send(identity('a'), send(b.publicId));
    await expect(
      service.markDelivered(identity('c'), a.publicId, toB.id),
    ).rejects.toMatchObject({ status: 404 });
    await expect(
      service.markRead(identity('a'), b.publicId, toB.id),
    ).rejects.toMatchObject({ status: 404 });
  });

  it('acknowledges only an owned conversation through a confirmed message', async () => {
    const { store, service, a, b, c } = fixture();
    store.accepted.add(store.pair(a.id, b.id));
    const confirmed = await service.send(identity('a'), send(b.publicId));
    expect(await service.unreadCount(identity('b'))).toEqual({ count: 1 });
    await expect(
      service.markRead(identity('c'), b.publicId, confirmed.id),
    ).rejects.toMatchObject({ status: 404 });
    await expect(
      service.markRead(identity('b'), a.publicId, confirmed.id),
    ).resolves.toMatchObject({ unreadCount: 0, totalUnreadCount: 0 });
  });

  it('rejects unauthenticated realtime identity before joining a profile stream', async () => {
    const { service } = fixture();
    await expect(
      service.events({ ...identity('a'), emailVerified: false }),
    ).rejects.toMatchObject({ status: 403 });
  });

  it('validates text and rejects incomplete or unsupported media content', async () => {
    const { store, service, socialMedia, a, b } = fixture();
    store.accepted.add(store.pair(a.id, b.id));
    for (const body of ['   ', 'x'.repeat(2001)]) {
      await expect(service.send(identity('a'), send(b.publicId, { body }))).rejects.toMatchObject({ status: 400 });
    }
    await expect(
      service.send(identity('a'), send(b.publicId, { type: 'GIF' })),
    ).rejects.toMatchObject({ status: 400 });
    await expect(
      service.send(identity('a'), send(b.publicId, { type: 'IMAGE' })),
    ).rejects.toMatchObject({ status: 400 });
    await expect(
      service.send(identity('a'), {
        ...sendMedia(b.publicId, 'GIF'),
        media: { provider: 'TOBY_TV', mediaId: 'gif-1' },
      }),
    ).rejects.toMatchObject({ status: 400 });
    expect(socialMedia.resolve).not.toHaveBeenCalled();
  });

  it('creates one conversation per unordered pair and reuses it after reconnect', async () => {
    const { store, service, a, b } = fixture();
    store.accepted.add(store.pair(a.id, b.id));
    await service.send(identity('a'), send(b.publicId));
    store.accepted.delete(store.pair(a.id, b.id));
    await expect(service.send(identity('b'), send(a.publicId))).rejects.toMatchObject({ status: 403 });
    store.accepted.add(store.pair(a.id, b.id));
    await service.send(identity('b'), send(a.publicId));
    expect(store.conversationsByPair).toHaveLength(1);
    expect([...store.conversationsByPair.values()][0]!.messages).toHaveLength(2);
  });

  it('lists only viewer conversations with current safe peer presentation and pagination', async () => {
    const { store, service, a, b, c } = fixture();
    store.accepted.add(store.pair(a.id, b.id));
    store.accepted.add(store.pair(a.id, c.id));
    await service.send(identity('a'), send(b.publicId));
    await new Promise((resolve) => setTimeout(resolve, 2));
    await service.send(identity('a'), send(c.publicId));
    const first = await service.conversations(identity('a'), { limit: 1 });
    expect((await service.conversations(identity('b'), { limit: 20 })).items).toHaveLength(1);
    b.active = false;
    const second = await service.conversations(identity('a'), {
      limit: 1,
      cursor: first.nextCursor!,
    });
    expect([...first.items, ...second.items]).toHaveLength(2);
    expect(first.items[0]!.peer.publicProfileId).toBe(c.publicId);
    expect(JSON.stringify(first)).not.toMatch(/firebase|email|profileLowId|profileHighId/i);
    expect(second.items[0]!.peer).toMatchObject({
      displayName: 'Unavailable profile',
      avatarRef: null,
      available: false,
    });
  });

  it('paginates deterministic newest-first history and marks only viewer messages as mine', async () => {
    const { store, service, a, b } = fixture();
    store.accepted.add(store.pair(a.id, b.id));
    await service.send(identity('a'), send(b.publicId, { body: 'one' }));
    await new Promise((resolve) => setTimeout(resolve, 2));
    await service.send(identity('b'), send(a.publicId, { body: 'two' }));
    const first = await service.history(identity('a'), b.publicId, { limit: 1 });
    const second = await service.history(identity('a'), b.publicId, {
      limit: 1,
      cursor: first.nextCursor!,
    });
    expect(first.items[0]).toMatchObject({ body: 'two', isMine: false });
    expect(second.items[0]).toMatchObject({ body: 'one', isMine: true });
  });

  it('keeps history visible but disables send after block or connection revocation', async () => {
    const { store, service, a, b } = fixture();
    store.accepted.add(store.pair(a.id, b.id));
    const confirmed = await service.send(identity('a'), send(b.publicId));
    await service.markRead(identity('b'), a.publicId, confirmed.id);
    store.blocked.add(store.direction(b.id, a.id));
    const history = await service.history(identity('a'), b.publicId, { limit: 40 });
    expect(history.items).toHaveLength(1);
    expect(history.canSend).toBe(false);
    expect(history.receipt.readThrough).toMatchObject({
      messageId: confirmed.id,
    });
  });

  it('cannot read another profile pair through a chosen peer route', async () => {
    const { store, service, a, b, c } = fixture();
    store.accepted.add(store.pair(a.id, b.id));
    await service.send(identity('a'), send(b.publicId));
    const unrelated = await service.history(identity('c'), b.publicId, {
      limit: 40,
    });
    expect(unrelated.items).toEqual([]);
    expect(unrelated.receipt).toEqual({
      deliveredThrough: null,
      readThrough: null,
    });
    expect(unrelated.canSend).toBe(false);
    expect(JSON.stringify(unrelated)).not.toContain('Hello');
  });

  it('guards and throttles endpoints while DTOs reject spoofing and invalid limits', async () => {
    expect(Reflect.getMetadata('__guards__', MessageController)).toContain(AccessTokenGuard);
    expect(Reflect.getMetadata('THROTTLER:LIMITdefault', MessageController.prototype.send)).toBe(30);
    const dto = Object.assign(new SendMessageDto(), send(randomUUID()), { senderProfileId: randomUUID() });
    expect((await validate(dto, { whitelist: true, forbidNonWhitelisted: true }))).toHaveLength(1);
    const injectedMedia = plainToInstance(SendMessageDto, {
      ...sendMedia(randomUUID(), 'GIF'),
      media: {
        provider: 'TENOR',
        mediaId: 'gif-1',
        mediaRef: 'https://malicious.example/file.gif',
      },
    });
    expect(
      await validate(injectedMedia, {
        whitelist: true,
        forbidNonWhitelisted: true,
      }),
    ).not.toHaveLength(0);
    const injectedImage = plainToInstance(SendMessageDto, {
      ...sendImage(randomUUID()),
      imageUrl: 'https://malicious.example/private.jpg',
      senderProfileId: randomUUID(),
    });
    expect(
      await validate(injectedImage, {
        whitelist: true,
        forbidNonWhitelisted: true,
      }),
    ).toHaveLength(2);
    expect(await validate(Object.assign(new ConversationPageDto(), { limit: 51 }))).not.toHaveLength(0);
    expect(new MessageHistoryPageDto().limit).toBe(40);
  });

  it('stores safe reply references and degrades deleted originals to unavailable', async () => {
    const { store, service, a, b } = fixture();
    store.accepted.add(store.pair(a.id, b.id));
    const original = await service.send(identity('a'), send(b.publicId));
    const reply = await service.send(
      identity('b'),
      send(a.publicId, { replyToMessageId: original.id, body: 'Reply' }),
    );
    expect(reply.replyTo).toMatchObject({
      id: original.id,
      body: 'Hello',
      isMine: false,
      unavailable: false,
    });
    await service.delete(identity('a'), original.id, 'EVERYONE');
    const history = await service.history(identity('b'), a.publicId, {
      limit: 40,
    });
    expect(history.items.find((item) => item.id === original.id)).toMatchObject({
      body: null,
      deletedForEveryone: true,
      media: null,
      image: null,
    });
  });

  it('adds, changes and removes one reaction per participant', async () => {
    const { store, service, a, b } = fixture();
    store.accepted.add(store.pair(a.id, b.id));
    const sent = await service.send(identity('a'), send(b.publicId));
    await service.react(identity('b'), sent.id, '❤️');
    const changed = await service.react(identity('b'), sent.id, '😂');
    expect(changed.reactions).toEqual([
      { reaction: '😂', count: 1, reactedByViewer: true },
    ]);
    const removed = await service.react(identity('b'), sent.id, null);
    expect(removed.reactions).toEqual([]);
    await expect(service.react(identity('b'), sent.id, '🔥')).rejects.toMatchObject({
      status: 400,
    });
  });

  it('enforces sender-only TEXT editing and the server 60-second window', async () => {
    const { store, service, a, b } = fixture();
    store.accepted.add(store.pair(a.id, b.id));
    const sent = await service.send(identity('a'), send(b.publicId));
    const edited = await service.edit(identity('a'), sent.id, 'Updated');
    expect(edited).toMatchObject({
      body: 'Updated',
      editedAt: expect.any(String),
    });
    await expect(service.edit(identity('b'), sent.id, 'Spoofed')).rejects.toMatchObject({
      status: 409,
    });
    const stored = store.conversationsByPair.get(store.pair(a.id, b.id))!.messages[0]!;
    stored.createdAt = new Date(Date.now() - 61_000);
    await expect(service.edit(identity('a'), sent.id, 'Too late')).rejects.toMatchObject({
      status: 409,
    });
    stored.createdAt = new Date();
    stored.type = 'GIF';
    await expect(service.edit(identity('a'), sent.id, 'No media edit')).rejects.toMatchObject({
      status: 409,
    });
  });

  it('keeps personal pin/star state isolated and delete-for-me participant scoped', async () => {
    const { store, service, a, b } = fixture();
    store.accepted.add(store.pair(a.id, b.id));
    const sent = await service.send(identity('a'), send(b.publicId));
    expect(await service.preference(identity('a'), sent.id, 'STAR', true)).toMatchObject({
      starred: true,
    });
    expect(await service.preference(identity('a'), sent.id, 'PIN', true)).toMatchObject({
      pinned: true,
    });
    expect(await store.messageForAction(b.id, sent.id)).toMatchObject({
      starred: false,
      pinned: false,
    });
    await service.delete(identity('b'), sent.id, 'ME');
    expect(await store.messageForAction(b.id, sent.id)).toBeNull();
    expect(await store.messageForAction(a.id, sent.id)).not.toBeNull();
  });

  it('returns truthful own-message receipt info without exposing it to peers', async () => {
    const { store, service, a, b } = fixture();
    store.accepted.add(store.pair(a.id, b.id));
    const sent = await service.send(identity('a'), send(b.publicId));
    await service.markDelivered(identity('b'), a.publicId, sent.id);
    await service.markRead(identity('b'), a.publicId, sent.id);
    expect(await service.info(identity('a'), sent.id)).toMatchObject({
      messageId: sent.id,
      sentAt: expect.any(String),
      deliveredAt: expect.any(String),
      readAt: expect.any(String),
    });
    await expect(service.info(identity('b'), sent.id)).rejects.toMatchObject({
      status: 404,
    });
  });

  it('forwards supported content through normal authorization and rejects images or blocks', async () => {
    const { store, service, a, b, c } = fixture();
    store.accepted.add(store.pair(a.id, b.id));
    store.accepted.add(store.pair(a.id, c.id));
    const sent = await service.send(identity('a'), send(b.publicId));
    expect(
      await service.forward(identity('a'), sent.id, c.publicId, randomUUID()),
    ).toMatchObject({ body: 'Hello', forwarded: true });
    store.blocked.add(store.direction(c.id, a.id));
    await expect(
      service.forward(identity('a'), sent.id, c.publicId, randomUUID()),
    ).rejects.toMatchObject({ status: 403 });
    const stored = store.conversationsByPair.get(store.pair(a.id, b.id))!.messages[0]!;
    stored.type = 'IMAGE';
    await expect(
      service.forward(identity('a'), sent.id, c.publicId, randomUUID()),
    ).rejects.toMatchObject({ status: 409 });
  });

  it('rejects message actions from a third profile', async () => {
    const { store, service, a, b } = fixture();
    store.accepted.add(store.pair(a.id, b.id));
    const sent = await service.send(identity('a'), send(b.publicId));
    await expect(service.react(identity('c'), sent.id, '👍')).rejects.toMatchObject({
      status: 404,
    });
    await expect(service.delete(identity('c'), sent.id, 'ME')).rejects.toMatchObject({
      status: 409,
    });
  });

  it('uses an accepted-row share lock rather than the relationship advisory lock for capability reads', async () => {
    const transaction = {
      $queryRaw: vi.fn(async () => [{ id: randomUUID() }]),
      profileBlock: { count: vi.fn(async () => 0) },
    };
    expect(
      await canProfilesMessageInTransaction(transaction as never, randomUUID(), randomUUID()),
    ).toBe(true);
    expect(transaction.$queryRaw).toHaveBeenCalledOnce();
    const source = readFileSync('src/profile-blocks/messaging-permission.ts', 'utf8');
    expect(source).toContain('FOR SHARE');
    expect(source).not.toContain('pg_advisory_xact_lock');
  });

  it('migration is additive with pair/idempotency uniqueness, checks, FKs and paging indexes', () => {
    const sql = readFileSync(
      'prisma/migrations/20260908000100_private_text_messaging_v1/migration.sql',
      'utf8',
    );
    expect(sql).toContain('private_conversations_profile_low_id_profile_high_id_key');
    expect(sql).toContain('private_messages_sender_profile_id_client_operation_id_key');
    expect(sql).toContain('private_conversations_distinct_profiles_check');
    expect(sql).toContain('private_messages_non_empty_body_check');
    expect(sql.match(/FOREIGN KEY/g)).toHaveLength(4);
    expect(sql.match(/CREATE (?:UNIQUE )?INDEX/g)!.length).toBeGreaterThanOrEqual(6);
    expect(sql).not.toMatch(/DROP TABLE|TRUNCATE|DELETE FROM|DROP COLUMN|ALTER COLUMN/i);
  });

  it('realtime unread migration is additive, backfills existing pairs as read and adds indexes', () => {
    const sql = readFileSync(
      'prisma/migrations/20260909000100_realtime_unread_message_notifications/migration.sql',
      'utf8',
    );
    expect(sql).toContain("ADD VALUE IF NOT EXISTS 'MESSAGE_RECEIVED'");
    expect(sql.match(/INSERT INTO "private_conversation_participants"/g)).toHaveLength(2);
    expect(sql).toContain('private_conversation_participants_unread_count_check');
    expect(sql.match(/CREATE INDEX/g)).toHaveLength(2);
    expect(sql.match(/FOREIGN KEY/g)).toHaveLength(2);
    expect(sql).not.toMatch(/DROP TABLE|TRUNCATE|DELETE FROM|DROP COLUMN|ALTER COLUMN/i);
  });

  it('delivery receipt migration is additive and leaves existing history unacknowledged', () => {
    const sql = readFileSync(
      'prisma/migrations/20260910000100_message_delivery_receipts/migration.sql',
      'utf8',
    );
    expect(sql).toContain('ADD COLUMN "last_delivered_message_id" UUID');
    expect(sql).toContain('ADD COLUMN "last_delivered_at" TIMESTAMPTZ(3)');
    expect(sql).toContain(
      'private_messages_conversation_id_sender_profile_id_created_at_id_idx',
    );
    expect(sql).not.toMatch(
      /UPDATE |INSERT INTO|DROP TABLE|TRUNCATE|DELETE FROM|DROP COLUMN|ALTER COLUMN/i,
    );
  });

  it('media message migration preserves text and enforces canonical one-item media content', () => {
    const sql = readFileSync(
      'prisma/migrations/20260911000100_gif_sticker_messages/migration.sql',
      'utf8',
    );
    expect(sql).toContain('ADD COLUMN "media_source" "SocialMediaSource"');
    expect(sql).toContain('private_messages_content_check');
    expect(sql).toContain('"type" = \'TEXT\'');
    expect(sql).toContain('"type" = \'GIF\'');
    expect(sql).toContain('"media_source" = \'TENOR\'');
    expect(sql).toContain('"type" = \'STICKER\'');
    expect(sql).toContain('"media_source" = \'TOBY_TV\'');
    expect(sql).not.toMatch(
      /DROP TABLE|TRUNCATE|DELETE FROM|DROP COLUMN|ALTER COLUMN/i,
    );
  });

  it('message-actions migration is additive, relational and indexed', () => {
    const sql = readFileSync(
      'prisma/migrations/20260913000100_private_message_actions/migration.sql',
      'utf8',
    );
    expect(sql).toContain('private_message_reactions');
    expect(sql).toContain('private_message_preferences');
    expect(sql).toContain('reply_to_message_id');
    expect(sql).toContain('edited_at');
    expect(sql).toContain('deleted_for_everyone_at');
    expect(sql).toContain('PRIMARY KEY ("message_id", "profile_id")');
    expect(sql.match(/CREATE (?:UNIQUE )?INDEX/g)!.length).toBeGreaterThanOrEqual(6);
    expect(sql).not.toMatch(/DROP TABLE|TRUNCATE|DELETE FROM|DROP COLUMN|ALTER COLUMN/i);
  });

  it('grouped-image migration preserves rows while replacing one-to-one ownership', () => {
    const sql = readFileSync(
      'prisma/migrations/20260918000100_grouped_private_message_images/migration.sql',
      'utf8',
    );
    expect(sql).toContain('ADD COLUMN "message_order" INTEGER');
    expect(sql).toContain('SET "message_order" = 0');
    expect(sql).toContain('DROP INDEX "private_message_image_uploads_message_id_key"');
    expect(sql).toContain(
      'private_message_image_uploads_message_id_message_order_id_idx',
    );
    expect(sql).toContain('private_message_image_uploads_message_order_check');
    expect(sql).not.toMatch(/DROP TABLE|TRUNCATE|DELETE FROM|DROP COLUMN|ALTER COLUMN/i);
  });
});

describe('private message persistence events', () => {
  it('commits recipient unread state and one privacy-safe notification with the message', async () => {
    const senderId = randomUUID();
    const recipientId = randomUUID();
    const conversationId = randomUUID();
    const now = new Date('2026-09-05T08:00:00Z');
    const transaction = {
      $queryRaw: vi.fn(async () => [{ id: randomUUID() }]),
      profileBlock: { count: vi.fn(async () => 0) },
      privateMessage: {
        findUnique: vi.fn(async () => null),
        upsert: vi.fn(async ({ create }: { create: Record<string, unknown> }) => ({
          mediaSource: null,
          mediaId: null,
          mediaPreviewRef: null,
          mediaRef: null,
          mediaWidth: null,
          mediaHeight: null,
          mediaAltText: null,
          ...create,
          conversation: {
            profileLowId: [senderId, recipientId].sort()[0],
            profileHighId: [senderId, recipientId].sort()[1],
          },
        })),
      },
      privateConversation: {
        upsert: vi.fn(async () => ({ id: conversationId })),
        update: vi.fn(async () => ({})),
      },
      privateConversationParticipant: {
        createMany: vi.fn(async () => ({ count: 2 })),
        update: vi.fn(async () => ({})),
        findUnique: vi.fn(async () => ({ unreadCount: 1 })),
        aggregate: vi.fn(async () => ({ _sum: { unreadCount: 1 } })),
      },
      notification: {
        upsert: vi.fn(async () => ({
          id: randomUUID(),
          title: 'New message',
          body: 'sent you a message.',
          createdAt: now,
        })),
      },
    };
    const prisma = {
      $transaction: vi.fn(
        async (operation: (value: typeof transaction) => unknown) =>
          operation(transaction),
      ),
    };
    const store = new PrismaMessageStore(
      prisma as unknown as PrismaService,
    );
    const result = await store.send({
      senderId,
      recipientId,
      clientOperationId: randomUUID(),
      content: { type: 'TEXT', body: 'Private text', media: null },
      now,
    });
    expect(result).toMatchObject({
      created: true,
      recipientUnreadCount: 1,
      recipientTotalUnreadCount: 1,
    });
    expect(transaction.privateConversationParticipant.update).toHaveBeenCalledWith(
      expect.objectContaining({
        data: { unreadCount: { increment: 1 }, updatedAt: now },
      }),
    );
    expect(transaction.notification.upsert).toHaveBeenCalledOnce();
    expect(transaction.notification.upsert).toHaveBeenCalledWith(
      expect.objectContaining({
        create: expect.objectContaining({
          recipientProfileId: recipientId,
          actorProfileId: senderId,
          type: 'MESSAGE_RECEIVED',
          body: 'sent you a message.',
        }),
      }),
    );
    expect(JSON.stringify(transaction.notification.upsert.mock.calls)).not.toContain(
      'Private text',
    );
  });

  it('claims one approved owner/recipient image upload inside the final message transaction', async () => {
    const senderId = randomUUID();
    const recipientId = randomUUID();
    const conversationId = randomUUID();
    const uploadId = randomUUID();
    const now = new Date('2026-09-12T08:00:00Z');
    const transaction = {
      $queryRaw: vi.fn(async () => [{ id: randomUUID() }]),
      profileBlock: { count: vi.fn(async () => 0) },
      privateMessageImageUpload: {
        findMany: vi.fn(async () => [{
          id: uploadId,
          approvedRef: 'https://cdn.example.test/social/messages/images/a.png?v=1',
          width: 1200,
          height: 900,
        }]),
        updateMany: vi.fn(async () => ({ count: 1 })),
      },
      privateMessage: {
        findUnique: vi.fn(async () => null),
        upsert: vi.fn(async ({ create }: { create: Record<string, unknown> }) => ({
          ...create,
          conversation: {
            profileLowId: [senderId, recipientId].sort()[0],
            profileHighId: [senderId, recipientId].sort()[1],
          },
        })),
      },
      privateConversation: {
        upsert: vi.fn(async () => ({ id: conversationId })),
        update: vi.fn(async () => ({})),
      },
      privateConversationParticipant: {
        createMany: vi.fn(async () => ({ count: 2 })),
        update: vi.fn(async () => ({})),
        findUnique: vi.fn(async () => ({ unreadCount: 1 })),
        aggregate: vi.fn(async () => ({ _sum: { unreadCount: 1 } })),
      },
      notification: {
        upsert: vi.fn(async () => ({
          id: randomUUID(),
          title: 'New message',
          body: 'sent you a message.',
          createdAt: now,
        })),
      },
    };
    const prisma = {
      $transaction: vi.fn(
        async (operation: (value: typeof transaction) => unknown) =>
          operation(transaction),
      ),
    };
    const store = new PrismaMessageStore(prisma as unknown as PrismaService);
    const result = await store.send({
      senderId,
      recipientId,
      clientOperationId: randomUUID(),
      content: {
        type: 'IMAGE',
        body: '',
        media: null,
        imageUploadId: uploadId,
      },
      now,
    });
    expect(result.message).toMatchObject({
      type: 'IMAGE',
      image: {
        uploadId,
        mediaRef: 'https://cdn.example.test/social/messages/images/a.png?v=1',
      },
    });
    expect(transaction.privateMessage.upsert).toHaveBeenCalledWith(
      expect.objectContaining({
        create: expect.objectContaining({
          type: 'IMAGE',
          body: '',
          mediaSource: null,
          mediaId: uploadId,
          mediaAltText: 'Photo',
        }),
      }),
    );
    expect(transaction.privateMessageImageUpload.updateMany).toHaveBeenCalledWith(
      expect.objectContaining({
        where: expect.objectContaining({
          id: uploadId,
          senderProfileId: senderId,
          recipientProfileId: recipientId,
          usedAt: null,
          messageId: null,
        }),
        data: expect.objectContaining({ messageId: expect.any(String), usedAt: now }),
      }),
    );
  });

  it('rejects an already-claimed image upload instead of creating a second message', async () => {
    const senderId = randomUUID();
    const recipientId = randomUUID();
    const transaction = {
      $queryRaw: vi.fn(async () => [{ id: randomUUID() }]),
      profileBlock: { count: vi.fn(async () => 0) },
      privateMessageImageUpload: { findMany: vi.fn(async () => []) },
      privateMessage: { findUnique: vi.fn(async () => null) },
    };
    const prisma = {
      $transaction: vi.fn(
        async (operation: (value: typeof transaction) => unknown) =>
          operation(transaction),
      ),
    };
    const store = new PrismaMessageStore(prisma as unknown as PrismaService);
    await expect(
      store.send({
        senderId,
        recipientId,
        clientOperationId: randomUUID(),
        content: {
          type: 'IMAGE',
          body: '',
          media: null,
          imageUploadId: randomUUID(),
        },
        now: new Date(),
      }),
    ).rejects.toBeInstanceOf(MessageImageUnavailableError);
  });
});
