import { Injectable, type MessageEvent } from '@nestjs/common';
import { Observable, interval, map, merge } from 'rxjs';

import type {
  MessageProfile,
  MessageReadState,
  PrivateMessageImageAsset,
  PrivateMessageRecord,
} from './message.models.js';
import type { SocialMediaAsset } from '../social-media/domain/social-media.models.js';

export interface CommittedMessageEvent {
  type: 'MESSAGE_CREATED';
  conversationId: string;
  peer: {
    publicProfileId: string;
    displayName: string;
    avatarRef: string | null;
    available: boolean;
  };
  message: {
    id: string;
    type: 'TEXT' | 'IMAGE' | 'GIF' | 'STICKER';
    body: string | null;
    media: SocialMediaAsset | null;
    image: PrivateMessageImageAsset | null;
    replyTo: PrivateMessageRecord['replyTo'];
    editedAt: string | null;
    deletedForEveryone: boolean;
    forwarded: boolean;
    reactions: PrivateMessageRecord['reactions'];
    myReaction: null;
    starred: false;
    pinned: false;
    createdAt: string;
    isMine: false;
  };
  conversationUnreadCount: number;
  totalUnreadCount: number;
  notification: {
    id: string;
    type: 'MESSAGE_RECEIVED';
    title: string;
    body: string;
    read: false;
    createdAt: string;
    actor: {
      publicProfileId: string;
      displayName: string;
      avatarRef: string | null;
    };
    action: {
      kind: 'PRIVATE_CONVERSATION';
      publicProfileId: string;
    };
  };
}

export interface ConversationReceiptUpdatedEvent {
  type: 'CONVERSATION_RECEIPT_UPDATED';
  conversationId: string;
  peer: {
    publicProfileId: string;
    displayName: string;
    avatarRef: string | null;
    available: boolean;
  };
  receipt: {
    deliveredThrough: {
      messageId: string;
      messageCreatedAt: string;
      acknowledgedAt: string;
    } | null;
    readThrough: {
      messageId: string;
      messageCreatedAt: string;
      acknowledgedAt: string;
    } | null;
  };
}

export interface MessageMutationEvent {
  type: 'MESSAGE_UPDATED' | 'MESSAGE_DELETED' | 'MESSAGE_REACTION_UPDATED';
  conversationId: string;
  peer: {
    publicProfileId: string;
    displayName: string;
    avatarRef: string | null;
    available: boolean;
  };
  messageId: string;
  message?: {
    id: string;
    type: 'TEXT' | 'IMAGE' | 'GIF' | 'STICKER';
    body: string | null;
    media: SocialMediaAsset | null;
    image: PrivateMessageImageAsset | null;
    replyTo: PrivateMessageRecord['replyTo'];
    editedAt: string | null;
    deletedForEveryone: boolean;
    forwarded: boolean;
    reactions: PrivateMessageRecord['reactions'];
    myReaction: null;
    starred: false;
    pinned: false;
    createdAt: string;
    isMine: false;
  };
  reactions?: PrivateMessageRecord['reactions'];
}

type RealtimeMessageEvent =
  | CommittedMessageEvent
  | ConversationReceiptUpdatedEvent
  | MessageMutationEvent;

@Injectable()
export class MessageRealtimeService {
  private readonly listeners = new Map<
    string,
    Set<(event: RealtimeMessageEvent) => void>
  >();

  stream(profileId: string): Observable<MessageEvent> {
    const committed = new Observable<MessageEvent>((subscriber) => {
      const listener = (event: RealtimeMessageEvent) =>
        subscriber.next({ type: event.type, data: event });
      const listeners = this.listeners.get(profileId) ?? new Set();
      listeners.add(listener);
      this.listeners.set(profileId, listeners);
      subscriber.next({ type: 'CONNECTED', data: { type: 'CONNECTED' } });
      return () => {
        listeners.delete(listener);
        if (listeners.size === 0) this.listeners.delete(profileId);
      };
    });
    const heartbeat = interval(25_000).pipe(
      map((): MessageEvent => ({ type: 'HEARTBEAT', data: { type: 'HEARTBEAT' } })),
    );
    return merge(committed, heartbeat);
  }

  publish(profileId: string, event: RealtimeMessageEvent) {
    for (const listener of this.listeners.get(profileId) ?? []) listener(event);
  }

  event(input: {
    sender: MessageProfile;
    message: PrivateMessageRecord;
    recipientUnreadCount: number;
    recipientTotalUnreadCount: number;
    notification: {
      id: string;
      title: string;
      body: string;
      createdAt: Date;
    };
  }): CommittedMessageEvent {
    return {
      type: 'MESSAGE_CREATED',
      conversationId: input.message.conversationId,
      peer: {
        publicProfileId: input.sender.publicId,
        displayName: input.sender.name,
        avatarRef: input.sender.avatarKey,
        available: input.sender.active,
      },
      message: {
        id: input.message.id,
        type: input.message.type,
        body: input.message.type === 'TEXT' ? input.message.body : null,
        media: input.message.media,
        image: input.message.image ?? null,
        replyTo: input.message.replyTo ?? null,
        editedAt: input.message.editedAt?.toISOString() ?? null,
        deletedForEveryone: false,
        forwarded: input.message.forwarded ?? false,
        reactions: input.message.reactions ?? [],
        myReaction: null,
        starred: false,
        pinned: false,
        createdAt: input.message.createdAt.toISOString(),
        isMine: false,
      },
      conversationUnreadCount: input.recipientUnreadCount,
      totalUnreadCount: input.recipientTotalUnreadCount,
      notification: {
        id: input.notification.id,
        type: 'MESSAGE_RECEIVED',
        title: input.notification.title,
        body: input.notification.body,
        read: false,
        createdAt: input.notification.createdAt.toISOString(),
        actor: {
          publicProfileId: input.sender.publicId,
          displayName: input.sender.name,
          avatarRef: input.sender.avatarKey,
        },
        action: {
          kind: 'PRIVATE_CONVERSATION',
          publicProfileId: input.sender.publicId,
        },
      },
    };
  }

  receiptEvent(input: {
    viewer: MessageProfile;
    state: MessageReadState;
  }): ConversationReceiptUpdatedEvent {
    const cursor = (
      value: MessageReadState['receipt']['deliveredThrough'],
    ) =>
      value
        ? {
            messageId: value.messageId,
            messageCreatedAt: value.messageCreatedAt.toISOString(),
            acknowledgedAt: value.acknowledgedAt.toISOString(),
          }
        : null;
    return {
      type: 'CONVERSATION_RECEIPT_UPDATED',
      conversationId: input.state.conversationId,
      peer: {
        publicProfileId: input.viewer.publicId,
        displayName: input.viewer.name,
        avatarRef: input.viewer.avatarKey,
        available: input.viewer.active,
      },
      receipt: {
        deliveredThrough: cursor(input.state.receipt.deliveredThrough),
        readThrough: cursor(input.state.receipt.readThrough),
      },
    };
  }

  mutationEvent(input: {
    type: MessageMutationEvent['type'];
    actor: MessageProfile;
    message: PrivateMessageRecord;
  }): MessageMutationEvent {
    const base = {
      type: input.type,
      conversationId: input.message.conversationId,
      peer: {
        publicProfileId: input.actor.publicId,
        displayName: input.actor.name,
        avatarRef: input.actor.avatarKey,
        available: input.actor.active,
      },
      messageId: input.message.id,
    };
    if (input.type === 'MESSAGE_REACTION_UPDATED') {
      return { ...base, reactions: input.message.reactions ?? [] };
    }
    const deleted = input.message.deletedForEveryoneAt !== null;
    return {
      ...base,
      message: {
        id: input.message.id,
        type: input.message.type,
        body: !deleted && input.message.type === 'TEXT' ? input.message.body : null,
        media: deleted ? null : input.message.media,
        image: deleted ? null : input.message.image ?? null,
        replyTo: input.message.replyTo ?? null,
        editedAt: input.message.editedAt?.toISOString() ?? null,
        deletedForEveryone: deleted,
        forwarded: input.message.forwarded ?? false,
        reactions: input.message.reactions ?? [],
        myReaction: null,
        starred: false,
        pinned: false,
        createdAt: input.message.createdAt.toISOString(),
        isMine: false,
      },
    };
  }
}
