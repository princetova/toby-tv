import { Inject, Injectable } from '@nestjs/common';
import type { FirebaseIdentity } from '../auth/domain/auth.models.js';
import { ApiHttpException } from '../common/http/api-http.exception.js';
import { ProfileBlockService } from '../profile-blocks/profile-block.service.js';
import {
  CHAT_REQUEST_STORE,
  type ChatRequestStore,
  type PagePosition,
  type RelationshipState,
  type RequestRecord,
  type SocialProfile,
} from './chat-request.models.js';

export const REQUEST_COOLDOWN_MS = 60_000;
const uuid =
  /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;
function unavailable(): never {
  throw new ApiHttpException(
    'CHAT_REQUEST_UNAVAILABLE',
    'This request or profile is unavailable.',
    404,
  );
}
function conflict(): never {
  throw new ApiHttpException(
    'CHAT_REQUEST_CHANGED',
    'This request has changed. Refresh and try again.',
    409,
  );
}

@Injectable()
export class ChatRequestService {
  constructor(
    @Inject(CHAT_REQUEST_STORE) private readonly store: ChatRequestStore,
    private readonly profileBlocks: ProfileBlockService,
  ) {}

  private async viewer(identity: FirebaseIdentity) {
    if (!identity.emailVerified)
      throw new ApiHttpException('FORBIDDEN', 'Access is forbidden.', 403);
    const profile = await this.store.viewer(identity.uid);
    if (!profile)
      throw new ApiHttpException('FORBIDDEN', 'Access is forbidden.', 403);
    return profile;
  }
  private async target(publicId: string) {
    if (!uuid.test(publicId)) unavailable();
    const profile = await this.store.publicProfile(publicId);
    if (!profile) unavailable();
    return profile;
  }
  private response(
    viewer: SocialProfile,
    other: SocialProfile,
    row: RequestRecord | null,
    restricted = false,
  ) {
    let state: RelationshipState = 'NONE';
    if (viewer.id === other.id) state = 'SELF';
    else if (restricted) state = 'RESTRICTED';
    else if (row?.status === 'ACCEPTED') state = 'CONNECTED';
    else if (row?.status === 'PENDING')
      state =
        row.senderId === viewer.id ? 'OUTGOING_PENDING' : 'INCOMING_PENDING';
    return {
      publicProfileId: other.publicId,
      state,
      requestId: row?.status === 'PENDING' ? row.requestId : null,
    };
  }
  async relationship(identity: FirebaseIdentity, publicId: string) {
    const viewer = await this.viewer(identity);
    const other = await this.target(publicId);
    const restricted =
      viewer.id !== other.id &&
      (await this.store.pairBlocked(viewer.id, other.id));
    return this.response(
      viewer,
      other,
      viewer.id === other.id
        ? null
        : await this.store.pair(viewer.id, other.id),
      restricted,
    );
  }
  async send(identity: FirebaseIdentity, publicId: string) {
    const viewer = await this.viewer(identity);
    const other = await this.target(publicId);
    if (viewer.id === other.id)
      throw new ApiHttpException(
        'CHAT_REQUEST_SELF',
        'You cannot send a request to yourself.',
        400,
      );
    if (await this.store.pairBlocked(viewer.id, other.id)) {
      throw new ApiHttpException(
        'SOCIAL_ACTION_UNAVAILABLE',
        'This social action is unavailable.',
        404,
      );
    }
    const row = await this.store.pair(viewer.id, other.id);
    if (row?.status === 'ACCEPTED')
      throw new ApiHttpException(
        'ALREADY_CONNECTED',
        'You are already connected.',
        409,
      );
    if (row?.status === 'PENDING') return this.response(viewer, other, row);
    const now = new Date();
    if (
      row?.status === 'DECLINED' &&
      now.getTime() - row.updatedAt.getTime() < REQUEST_COOLDOWN_MS
    ) {
      throw new ApiHttpException(
        'CHAT_REQUEST_COOLDOWN',
        'Please wait before sending another request.',
        429,
      );
    }
    if (row) await this.store.restart(row, viewer.id, other.id, now);
    else await this.store.create(viewer.id, other.id, now);
    const latest = await this.store.pair(viewer.id, other.id);
    if (
      !latest ||
      (latest.status !== 'PENDING' && latest.status !== 'ACCEPTED')
    )
      conflict();
    return this.response(viewer, other, latest);
  }
  async act(
    identity: FirebaseIdentity,
    requestId: string,
    action: 'accept' | 'decline' | 'cancel',
  ) {
    const viewer = await this.viewer(identity);
    if (!uuid.test(requestId)) unavailable();
    const row = await this.store.request(requestId);
    if (
      !row ||
      (action === 'cancel' ? row.senderId : row.recipientId) !== viewer.id
    )
      unavailable();
    const other = await this.store.profile(
      row.senderId === viewer.id ? row.recipientId : row.senderId,
    );
    if (!other) unavailable();
    if (
      action === 'accept' &&
      (await this.store.pairBlocked(viewer.id, other.id))
    ) {
      conflict();
    }
    const status = {
      accept: 'ACCEPTED',
      decline: 'DECLINED',
      cancel: 'CANCELLED',
    }[action] as 'ACCEPTED' | 'DECLINED' | 'CANCELLED';
    if (row.status !== status) {
      if (row.status !== 'PENDING') conflict();
      await this.store.transition(requestId, status, new Date());
    }
    const latest = await this.store.request(requestId);
    if (!latest || latest.status !== status) conflict();
    return this.response(viewer, other, latest);
  }
  async incoming(
    identity: FirebaseIdentity,
    input: { limit: number; cursor?: string },
  ) {
    const viewer = await this.viewer(identity);
    if (!Number.isInteger(input.limit) || input.limit < 1 || input.limit > 50)
      throw new ApiHttpException('INVALID_PAGE', 'Invalid page.', 400);
    let after: PagePosition | undefined;
    if (input.cursor) {
      try {
        const decoded = JSON.parse(
          Buffer.from(input.cursor, 'base64url').toString('utf8'),
        ) as Record<string, unknown>;
        if (
          input.cursor.length > 512 ||
          decoded.owner !== viewer.publicId ||
          typeof decoded.id !== 'string' ||
          !uuid.test(decoded.id) ||
          typeof decoded.at !== 'string'
        )
          throw new Error();
        const createdAt = new Date(decoded.at);
        if (!Number.isFinite(createdAt.getTime())) throw new Error();
        after = { createdAt, requestId: decoded.id };
      } catch {
        throw new ApiHttpException(
          'INVALID_CURSOR',
          'Invalid page cursor.',
          400,
        );
      }
    }
    const rows = await this.store.incoming(viewer.id, input.limit, after);
    const items = rows.slice(0, input.limit);
    const last = items.at(-1);
    return {
      items: items.map((row) => ({
        requestId: row.requestId,
        createdAt: row.createdAt.toISOString(),
        sender: {
          publicProfileId: row.sender.publicId,
          displayName: row.sender.name,
          avatarRef: row.sender.avatarKey,
        },
      })),
      nextCursor:
        rows.length > input.limit && last
          ? Buffer.from(
              JSON.stringify({
                owner: viewer.publicId,
                at: last.createdAt.toISOString(),
                id: last.requestId,
              }),
            ).toString('base64url')
          : null,
    };
  }
  // Future messaging must call this server-side, never trust a client relationship state.
  async hasAcceptedConnection(
    identity: FirebaseIdentity,
    publicId: string,
  ): Promise<boolean> {
    return this.canProfilesMessage(identity, publicId);
  }

  async canProfilesMessage(
    identity: FirebaseIdentity,
    publicId: string,
  ): Promise<boolean> {
    const viewer = await this.viewer(identity);
    const other = await this.target(publicId);
    return this.profileBlocks.canProfilesMessage(viewer.id, other.id);
  }
}
