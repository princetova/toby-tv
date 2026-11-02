import type { SocialMediaAsset } from '../social-media/domain/social-media.models.js';

export interface MessageProfile {
  id: string;
  publicId: string;
  name: string;
  avatarKey: string | null;
  active: boolean;
}

export interface PrivateMessageRecord {
  id: string;
  clientOperationId: string;
  conversationId: string;
  senderProfileId: string;
  type: 'TEXT' | 'IMAGE' | 'GIF' | 'STICKER';
  body: string;
  media: SocialMediaAsset | null;
  image?: PrivateMessageImageAsset | null;
  images?: PrivateMessageImageAsset[];
  replyTo?: PrivateMessageReplyPreview | null;
  editedAt?: Date | null;
  deletedForEveryoneAt?: Date | null;
  forwarded?: boolean;
  reactions?: PrivateMessageReactionSummary[];
  myReaction?: string | null;
  starred?: boolean;
  pinned?: boolean;
  createdAt: Date;
}

export interface PrivateMessageReplyPreview {
  id: string;
  type: 'TEXT' | 'IMAGE' | 'GIF' | 'STICKER';
  body: string;
  isMine: boolean;
  unavailable: boolean;
}

export interface PrivateMessageReactionSummary {
  reaction: string;
  count: number;
  reactedByViewer: boolean;
}

export interface PrivateMessageImageAsset {
  readonly uploadId: string;
  readonly mediaRef: string;
  readonly previewRef: string;
  readonly width: number;
  readonly height: number;
  readonly altText?: string;
}

export interface PrivateMessageContent {
  readonly type: 'TEXT' | 'IMAGE' | 'GIF' | 'STICKER';
  readonly body: string;
  readonly media: SocialMediaAsset | null;
  readonly imageUploadId?: string;
  readonly imageUploadIds?: string[];
  readonly replyToMessageId?: string | null;
  readonly forwardedFromMessageId?: string | null;
}

export interface PrivateMessageIdentity {
  readonly type: 'TEXT' | 'IMAGE' | 'GIF' | 'STICKER';
  readonly body: string;
  readonly mediaSource: 'TENOR' | 'TOBY_TV' | null;
  readonly mediaId: string | null;
  readonly imageUploadIds?: string[];
  readonly replyToMessageId?: string | null;
  readonly forwardedFromMessageId?: string | null;
}

export interface ConversationRecord {
  id: string;
  profileLowId: string;
  profileHighId: string;
  updatedAt: Date;
  profileLow: MessageProfile;
  profileHigh: MessageProfile;
  latestMessage: PrivateMessageRecord;
  unreadCount: number;
  deliveryCandidateMessageId: string | null;
}

export interface MessageReceiptCursorRecord {
  messageId: string;
  messageCreatedAt: Date;
  acknowledgedAt: Date;
}

export interface ConversationReceiptRecord {
  deliveredThrough: MessageReceiptCursorRecord | null;
  readThrough: MessageReceiptCursorRecord | null;
}

export interface MessageHistoryRecord {
  messages: PrivateMessageRecord[];
  peerReceipt: ConversationReceiptRecord;
}

export interface MessageNotificationRecord {
  id: string;
  title: string;
  body: string;
  createdAt: Date;
}

export interface SentMessageRecord {
  message: PrivateMessageRecord;
  created: boolean;
  recipientUnreadCount: number;
  recipientTotalUnreadCount: number;
  notification: MessageNotificationRecord | null;
}

export interface MessageReadState {
  conversationId: string;
  unreadCount: number;
  totalUnreadCount: number;
  receipt: ConversationReceiptRecord;
  changed: boolean;
}

export interface PrivateMessageInfoRecord {
  message: PrivateMessageRecord;
  receipt: ConversationReceiptRecord;
}

export interface ConversationPagePosition {
  updatedAt: Date;
  conversationId: string;
}

export interface MessagePagePosition {
  createdAt: Date;
  messageId: string;
}

export class MessagingPermissionDeniedError extends Error {}
export class MessageOperationConflictError extends Error {}
export class MessageImageUnavailableError extends Error {}

export const MESSAGE_STORE = Symbol('MESSAGE_STORE');

export interface MessageStore {
  viewer(firebaseUid: string): Promise<MessageProfile | null>;
  publicProfile(publicId: string): Promise<MessageProfile | null>;
  profileByPublicId(publicId: string): Promise<MessageProfile | null>;
  peerForMessage(viewerId: string, messageId: string): Promise<MessageProfile | null>;
  existingOperation(input: {
    senderId: string;
    recipientId: string;
    clientOperationId: string;
    identity: PrivateMessageIdentity;
  }): Promise<PrivateMessageRecord | null>;
  send(input: {
    senderId: string;
    recipientId: string;
    clientOperationId: string;
    content: PrivateMessageContent;
    now: Date;
  }): Promise<SentMessageRecord>;
  conversations(
    viewerId: string,
    limit: number,
    after?: ConversationPagePosition,
  ): Promise<ConversationRecord[]>;
  history(
    viewerId: string,
    peerId: string,
    limit: number,
    after?: MessagePagePosition,
  ): Promise<MessageHistoryRecord | null>;
  unreadCount(viewerId: string): Promise<number>;
  markDelivered(input: {
    viewerId: string;
    peerId: string;
    throughMessageId: string;
    now: Date;
  }): Promise<MessageReadState | null>;
  markRead(input: {
    viewerId: string;
    peerId: string;
    throughMessageId: string;
    now: Date;
  }): Promise<MessageReadState | null>;
  messageForAction(viewerId: string, messageId: string): Promise<PrivateMessageRecord | null>;
  messageInfo(viewerId: string, messageId: string): Promise<PrivateMessageInfoRecord | null>;
  editMessage(input: { viewerId: string; messageId: string; body: string; now: Date }): Promise<PrivateMessageRecord | null>;
  setReaction(input: { viewerId: string; messageId: string; reaction: string | null; now: Date }): Promise<PrivateMessageRecord | null>;
  setPreference(input: { viewerId: string; messageId: string; kind: 'STAR' | 'PIN'; enabled: boolean; now: Date }): Promise<PrivateMessageRecord | null>;
  deleteMessage(input: { viewerId: string; messageId: string; scope: 'ME' | 'EVERYONE'; now: Date }): Promise<PrivateMessageRecord | null>;
  forwardTargets(viewerId: string, limit: number): Promise<MessageProfile[]>;
}
