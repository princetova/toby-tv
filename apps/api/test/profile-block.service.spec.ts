import { randomUUID } from 'node:crypto';
import { readFileSync } from 'node:fs';

import { validate } from 'class-validator';
import { describe, expect, it, vi } from 'vitest';

import type { FirebaseIdentity } from '../src/auth/domain/auth.models.js';
import { AccessTokenGuard } from '../src/auth/presentation/access-token.guard.js';
import {
  BlockedProfilesQueryDto,
  ProfileBlockController,
  ProfileBlockParamsDto,
} from '../src/profile-blocks/profile-block.controller.js';
import type {
  BlockPagePosition,
  BlockProfile,
  ProfileBlockStore,
} from '../src/profile-blocks/profile-block.models.js';
import { ProfileBlockService } from '../src/profile-blocks/profile-block.service.js';
import { PrismaProfileBlockStore } from '../src/profile-blocks/prisma-profile-block.store.js';
import type { PrismaService } from '../src/prisma/prisma.service.js';

class MemoryBlockStore implements ProfileBlockStore {
  profiles = ['a', 'b', 'c'].map((name) => ({
    id: randomUUID(),
    publicId: randomUUID(),
    name,
    avatarKey: `${name}.webp`,
    active: true,
  }));
  blocks = new Map<string, Date>();
  relationships = new Map<string, 'PENDING' | 'ACCEPTED' | 'CANCELLED'>();

  pair(a: string, b: string) {
    return [a, b].sort().join(':');
  }

  directed(a: string, b: string) {
    return `${a}:${b}`;
  }

  async viewer(uid: string) {
    return this.profiles.find((profile) => profile.name === uid) ?? null;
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

  async pairBlocked(a: string, b: string) {
    return (
      this.blocks.has(this.directed(a, b)) ||
      this.blocks.has(this.directed(b, a))
    );
  }

  async block(blockerId: string, blockedId: string, now: Date) {
    this.blocks.set(this.directed(blockerId, blockedId), now);
    const pair = this.pair(blockerId, blockedId);
    if (this.relationships.get(pair) === 'PENDING' ||
        this.relationships.get(pair) === 'ACCEPTED') {
      this.relationships.set(pair, 'CANCELLED');
    }
  }

  async unblock(blockerId: string, blockedId: string) {
    this.blocks.delete(this.directed(blockerId, blockedId));
  }

  async blocked(
    blockerId: string,
    limit: number,
    after?: BlockPagePosition,
  ) {
    return [...this.blocks.entries()]
      .filter(([key]) => key.startsWith(`${blockerId}:`))
      .map(([key, createdAt]) => ({
        createdAt,
        blocked: this.profiles.find(
          (profile) => profile.id === key.split(':')[1],
        )!,
      }))
      .filter(
        (row) =>
          !after ||
          row.createdAt < after.createdAt ||
          (+row.createdAt === +after.createdAt &&
            row.blocked.id < after.blockedProfileId),
      )
      .sort(
        (a, b) =>
          +b.createdAt - +a.createdAt ||
          b.blocked.id.localeCompare(a.blocked.id),
      )
      .slice(0, limit + 1);
  }

  async canProfilesMessage(a: string, b: string) {
    return (
      this.relationships.get(this.pair(a, b)) === 'ACCEPTED' &&
      !(await this.pairBlocked(a, b))
    );
  }
}

const identity = (uid: string): FirebaseIdentity => ({
  uid,
  email: 'fixture@example.test',
  emailVerified: true,
});

function fixture() {
  const store = new MemoryBlockStore();
  const service = new ProfileBlockService(store);
  const [a, b, c] = store.profiles as [
    BlockProfile,
    BlockProfile,
    BlockProfile,
  ];
  return { store, service, a, b, c };
}

describe('Profile block privacy', () => {
  it('blocks a stranger idempotently and returns only generic restricted state', async () => {
    const { store, service, a, b } = fixture();
    expect(await service.block(identity('a'), b.publicId)).toEqual({
      publicProfileId: b.publicId,
      state: 'RESTRICTED',
    });
    await service.block(identity('a'), b.publicId);
    expect(store.blocks.size).toBe(1);
    expect(JSON.stringify(await service.block(identity('a'), b.publicId))).not
      .toMatch(/blocker|blockedBy|timestamp|reason|internal/i);
    expect(await store.pairBlocked(a.id, b.id)).toBe(true);
  });

  it('rejects self-block and requires a verified active server profile', async () => {
    const { service, a, b } = fixture();
    await expect(service.block(identity('a'), a.publicId)).rejects.toMatchObject(
      { status: 400 },
    );
    await expect(service.block(identity('missing'), b.publicId)).rejects
      .toMatchObject({ status: 403 });
    await expect(
      service.block({ ...identity('a'), emailVerified: false }, b.publicId),
    ).rejects.toMatchObject({ status: 403 });
  });

  it('block invalidates pending and accepted state; unblock never resurrects it', async () => {
    for (const previous of ['PENDING', 'ACCEPTED'] as const) {
      const { store, service, a, b } = fixture();
      store.relationships.set(store.pair(a.id, b.id), previous);
      expect(await service.canProfilesMessage(a.id, b.id)).toBe(
        previous === 'ACCEPTED',
      );
      await service.block(identity('a'), b.publicId);
      expect(store.relationships.get(store.pair(a.id, b.id))).toBe('CANCELLED');
      expect(await service.canProfilesMessage(a.id, b.id)).toBe(false);
      expect(await service.unblock(identity('a'), b.publicId)).toEqual({
        publicProfileId: b.publicId,
        state: 'NONE',
      });
      expect(await service.canProfilesMessage(a.id, b.id)).toBe(false);
    }
  });

  it('opposite-direction block also denies messaging and is not removed by viewer unblock', async () => {
    const { store, service, a, b } = fixture();
    store.relationships.set(store.pair(a.id, b.id), 'ACCEPTED');
    await service.block(identity('b'), a.publicId);
    expect(await service.canProfilesMessage(a.id, b.id)).toBe(false);
    expect(await service.unblock(identity('a'), b.publicId)).toEqual({
      publicProfileId: b.publicId,
      state: 'RESTRICTED',
    });
    expect(await store.pairBlocked(a.id, b.id)).toBe(true);
  });

  it('lists only the viewer-owned blocks with bounded pagination and safe fields', async () => {
    const { store, service, a, b, c } = fixture();
    await service.block(identity('a'), b.publicId);
    await service.block(identity('a'), c.publicId);
    await service.block(identity('b'), a.publicId);
    const first = await service.list(identity('a'), { limit: 1 });
    const second = await service.list(identity('a'), {
      limit: 1,
      cursor: first.nextCursor!,
    });
    expect([...first.items, ...second.items]).toHaveLength(2);
    expect(second.nextCursor).toBeNull();
    expect(Object.keys(first.items[0]!).sort()).toEqual([
      'available',
      'avatarRef',
      'displayName',
      'publicProfileId',
    ]);
    expect(JSON.stringify(first)).not.toMatch(
      /firebase|email|blocker|blockedProfileId|createdAt|userId/i,
    );
    await expect(
      service.list(identity('b'), { limit: 1, cursor: first.nextCursor! }),
    ).rejects.toMatchObject({ status: 400 });
  });

  it('masks unavailable profile presentation while retaining safe unblock identity', async () => {
    const { store, service, b } = fixture();
    await service.block(identity('a'), b.publicId);
    store.profiles.find((profile) => profile.publicId === b.publicId)!.active =
      false;
    const item = (await service.list(identity('a'), { limit: 20 })).items[0]!;
    expect(item).toMatchObject({
      publicProfileId: b.publicId,
      displayName: 'Unavailable profile',
      avatarRef: null,
      available: false,
    });
    await expect(
      service.unblock(identity('a'), b.publicId),
    ).resolves.toMatchObject({ state: 'NONE' });
  });

  it('controller is guarded, throttled and rejects spoofed fields', async () => {
    expect(Reflect.getMetadata('__guards__', ProfileBlockController)).toContain(
      AccessTokenGuard,
    );
    expect(
      Reflect.getMetadata(
        'THROTTLER:LIMITdefault',
        ProfileBlockController.prototype.block,
      ),
    ).toBe(10);
    const params = Object.assign(new ProfileBlockParamsDto(), {
      publicProfileId: randomUUID(),
      blockerProfileId: randomUUID(),
    });
    expect(
      (await validate(params, { whitelist: true, forbidNonWhitelisted: true }))
        .length,
    ).toBe(1);
    expect(
      (await validate(Object.assign(new BlockedProfilesQueryDto(), { limit: 51 })))
        .length,
    ).toBe(1);
  });

  it('persistence atomically locks the pair, cancels active relationship and closes request notifications', async () => {
    const requestId = randomUUID();
    const transaction = {
      $executeRaw: vi.fn(async () => 1),
      profileBlock: {
        upsert: vi.fn(async () => ({})),
      },
      chatRequest: {
        findUnique: vi.fn(async () => ({ id: requestId })),
        updateMany: vi.fn(async () => ({ count: 1 })),
      },
      notification: {
        updateMany: vi.fn(async () => ({ count: 2 })),
      },
    };
    const store = new PrismaProfileBlockStore({
      $transaction: (
        operation: (value: typeof transaction) => Promise<unknown>,
      ) => operation(transaction),
    } as unknown as PrismaService);
    await store.block(randomUUID(), randomUUID(), new Date());
    expect(transaction.$executeRaw).toHaveBeenCalledOnce();
    expect(transaction.chatRequest.updateMany).toHaveBeenCalledWith(
      expect.objectContaining({
        where: expect.objectContaining({
          id: requestId,
          status: { in: ['PENDING', 'ACCEPTED'] },
        }),
        data: expect.objectContaining({ status: 'CANCELLED' }),
      }),
    );
    expect(transaction.notification.updateMany).toHaveBeenCalledWith(
      expect.objectContaining({
        where: expect.objectContaining({
          chatRequestId: requestId,
          type: { in: ['CHAT_REQUEST_RECEIVED', 'CHAT_REQUEST_ACCEPTED'] },
        }),
      }),
    );
  });

  it('canonical message capability row-locks the accepted relationship and requires no block', async () => {
    const transaction = {
      $queryRaw: vi.fn(async () => [{ id: randomUUID() }]),
      profileBlock: { count: vi.fn(async () => 0) },
    };
    const store = new PrismaProfileBlockStore({
      $transaction: (
        operation: (value: typeof transaction) => Promise<boolean>,
      ) => operation(transaction),
    } as unknown as PrismaService);
    expect(await store.canProfilesMessage(randomUUID(), randomUUID())).toBe(
      true,
    );
    transaction.profileBlock.count.mockResolvedValue(1);
    expect(await store.canProfilesMessage(randomUUID(), randomUUID())).toBe(
      false,
    );
    expect(transaction.$queryRaw).toHaveBeenCalledTimes(2);
  });

  it('migration is additive with directed uniqueness, pair safety, FKs and indexes', () => {
    const sql = readFileSync(
      'prisma/migrations/20260907000100_profile_blocks_v1/migration.sql',
      'utf8',
    );
    expect(sql).toContain(
      'PRIMARY KEY ("blocker_profile_id", "blocked_profile_id")',
    );
    expect(sql).toContain('profile_blocks_not_self_check');
    expect(sql.match(/FOREIGN KEY/g)).toHaveLength(2);
    expect(sql.match(/CREATE INDEX/g)).toHaveLength(2);
    expect(sql).not.toMatch(
      /DROP TABLE|TRUNCATE|DELETE FROM|DROP COLUMN|ALTER COLUMN/i,
    );
  });
});
