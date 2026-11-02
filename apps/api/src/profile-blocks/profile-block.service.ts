import { Inject, Injectable } from '@nestjs/common';

import type { FirebaseIdentity } from '../auth/domain/auth.models.js';
import { ApiHttpException } from '../common/http/api-http.exception.js';
import {
  PROFILE_BLOCK_STORE,
  type BlockPagePosition,
  type ProfileBlockStore,
} from './profile-block.models.js';

const uuid =
  /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;

@Injectable()
export class ProfileBlockService {
  constructor(
    @Inject(PROFILE_BLOCK_STORE)
    private readonly store: ProfileBlockStore,
  ) {}

  async block(identity: FirebaseIdentity, publicProfileId: string) {
    const viewer = await this.viewer(identity);
    const other = await this.target(publicProfileId);
    if (viewer.id === other.id) {
      throw new ApiHttpException(
        'PROFILE_BLOCK_SELF',
        'You cannot block your own profile.',
        400,
      );
    }
    await this.store.block(viewer.id, other.id, new Date());
    return { publicProfileId: other.publicId, state: 'RESTRICTED' as const };
  }

  async unblock(identity: FirebaseIdentity, publicProfileId: string) {
    const viewer = await this.viewer(identity);
    if (!uuid.test(publicProfileId)) this.unavailable();
    const other = await this.store.profileByPublicId(publicProfileId);
    if (!other) this.unavailable();
    if (viewer.id === other.id) this.unavailable();
    await this.store.unblock(viewer.id, other.id);
    return {
      publicProfileId: other.publicId,
      state: (await this.store.pairBlocked(viewer.id, other.id))
        ? ('RESTRICTED' as const)
        : ('NONE' as const),
    };
  }

  async list(
    identity: FirebaseIdentity,
    input: { limit: number; cursor?: string },
  ) {
    const viewer = await this.viewer(identity);
    if (!Number.isInteger(input.limit) || input.limit < 1 || input.limit > 50) {
      throw new ApiHttpException('INVALID_PAGE', 'Invalid page.', 400);
    }
    const after = input.cursor
      ? this.decodeCursor(input.cursor, viewer.publicId)
      : undefined;
    const rows = await this.store.blocked(viewer.id, input.limit, after);
    const items = rows.slice(0, input.limit);
    const last = items.at(-1);
    return {
      items: items.map((row) => ({
        publicProfileId: row.blocked.publicId,
        displayName: row.blocked.active
          ? row.blocked.name
          : 'Unavailable profile',
        avatarRef: row.blocked.active ? row.blocked.avatarKey : null,
        available: row.blocked.active,
      })),
      nextCursor:
        rows.length > input.limit && last
          ? Buffer.from(
              JSON.stringify({
                owner: viewer.publicId,
                at: last.createdAt.toISOString(),
                id: last.blocked.id,
              }),
            ).toString('base64url')
          : null,
    };
  }

  async isRestricted(profileA: string, profileB: string) {
    return this.store.pairBlocked(profileA, profileB);
  }

  async canProfilesMessage(profileA: string, profileB: string) {
    if (profileA === profileB) return false;
    return this.store.canProfilesMessage(profileA, profileB);
  }

  private async viewer(identity: FirebaseIdentity) {
    if (!identity.emailVerified) this.forbidden();
    const profile = await this.store.viewer(identity.uid);
    if (!profile) this.forbidden();
    return profile!;
  }

  private async target(publicProfileId: string) {
    if (!uuid.test(publicProfileId)) this.unavailable();
    const profile = await this.store.publicProfile(publicProfileId);
    if (!profile) this.unavailable();
    return profile!;
  }

  private decodeCursor(value: string, owner: string): BlockPagePosition {
    try {
      if (value.length > 512) throw new Error();
      const decoded = JSON.parse(
        Buffer.from(value, 'base64url').toString('utf8'),
      ) as Record<string, unknown>;
      if (
        decoded.owner !== owner ||
        typeof decoded.id !== 'string' ||
        !uuid.test(decoded.id) ||
        typeof decoded.at !== 'string'
      ) {
        throw new Error();
      }
      const createdAt = new Date(decoded.at);
      if (!Number.isFinite(createdAt.getTime())) throw new Error();
      return { createdAt, blockedProfileId: decoded.id };
    } catch {
      throw new ApiHttpException('INVALID_CURSOR', 'Invalid page cursor.', 400);
    }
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
