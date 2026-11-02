import { describe, expect, it, vi } from 'vitest';

import { AdminUsersService } from '../src/admin/application/admin-users.service.js';
import type { AdminIdentity } from '../src/admin/domain/admin.models.js';
import { AdminGuard } from '../src/admin/presentation/admin.guard.js';
import type { PrismaService } from '../src/prisma/prisma.service.js';

const actor: AdminIdentity = {
  id: '10000000-0000-4000-8000-000000000001',
  userId: '20000000-0000-4000-8000-000000000001',
  role: 'CONTENT_ADMIN',
};

const firstProfile = {
  publicId: '30000000-0000-4000-8000-000000000003',
  name: 'Ada',
  avatarKey: 'https://avatars.example.test/ada.webp',
  createdAt: new Date('2026-10-20T10:00:00.000Z'),
  user: { status: 'ACTIVE' as const },
};

const secondProfile = {
  publicId: '30000000-0000-4000-8000-000000000002',
  name: 'Toby',
  avatarKey: null,
  createdAt: new Date('2026-10-19T10:00:00.000Z'),
  user: { status: 'PENDING_VERIFICATION' as const },
};

const thirdProfile = {
  publicId: '30000000-0000-4000-8000-000000000001',
  name: 'Nia',
  avatarKey: null,
  createdAt: new Date('2026-10-18T10:00:00.000Z'),
  user: { status: 'DISABLED' as const },
};

describe('AdminUsersService', () => {
  it('returns privacy-safe aggregate account and profile totals', async () => {
    const userCount = vi.fn().mockResolvedValue(5);
    const profileCount = vi.fn().mockResolvedValue(4);
    const service = new AdminUsersService({
      user: { count: userCount },
      viewingProfile: { count: profileCount },
      $transaction: (operations: Array<Promise<unknown>>) =>
        Promise.all(operations),
    } as unknown as PrismaService);

    await expect(service.summary(actor)).resolves.toEqual({
      registeredAccounts: 5,
      viewingProfiles: 4,
    });
    expect(userCount).toHaveBeenCalledWith({
      where: { status: { not: 'DELETED' } },
    });
    expect(profileCount).toHaveBeenCalledWith({
      where: { user: { status: { not: 'DELETED' } } },
    });
  });

  it('searches profile names and returns a bounded cursor page', async () => {
    const findMany = vi
      .fn()
      .mockResolvedValue([firstProfile, secondProfile, thirdProfile]);
    const service = new AdminUsersService({
      viewingProfile: { findMany },
    } as unknown as PrismaService);

    const result = await service.list(actor, { query: 'ad', limit: 2 });

    expect(result.items).toEqual([
      {
        id: firstProfile.publicId,
        profileName: 'Ada',
        avatarUrl: firstProfile.avatarKey,
        createdAt: firstProfile.createdAt,
        status: 'ACTIVE',
      },
      {
        id: secondProfile.publicId,
        profileName: 'Toby',
        avatarUrl: null,
        createdAt: secondProfile.createdAt,
        status: 'PENDING_VERIFICATION',
      },
    ]);
    expect(result.nextCursor).toEqual(expect.any(String));
    expect(findMany).toHaveBeenCalledWith(
      expect.objectContaining({
        where: expect.objectContaining({
          name: { contains: 'ad', mode: 'insensitive' },
          user: { status: { not: 'DELETED' } },
        }),
        take: 3,
        orderBy: [{ createdAt: 'desc' }, { publicId: 'desc' }],
      }),
    );
  });

  it('uses an explicit projection that excludes sensitive account data', async () => {
    const findMany = vi.fn().mockResolvedValue([firstProfile]);
    const service = new AdminUsersService({
      viewingProfile: { findMany },
    } as unknown as PrismaService);

    const result = await service.list(actor, { limit: 20 });
    const query = findMany.mock.calls[0]?.[0];
    expect(query.select).toEqual({
      publicId: true,
      name: true,
      avatarKey: true,
      createdAt: true,
      user: { select: { status: true } },
    });
    const serialized = JSON.stringify({ query, result });
    for (const forbidden of [
      'email',
      'firebaseUid',
      'passwordHash',
      'refreshToken',
      'phone',
      'lastUsedAt',
    ]) {
      expect(serialized).not.toContain(forbidden);
    }
  });

  it('uses the returned cursor to request the following boundary', async () => {
    const findMany = vi
      .fn()
      .mockResolvedValueOnce([firstProfile, secondProfile])
      .mockResolvedValueOnce([]);
    const service = new AdminUsersService({
      viewingProfile: { findMany },
    } as unknown as PrismaService);
    const first = await service.list(actor, { limit: 1 });

    await expect(
      service.list(actor, { limit: 1, cursor: first.nextCursor! }),
    ).resolves.toEqual({ items: [], nextCursor: null });
    expect(findMany.mock.calls[1]?.[0].where.OR).toEqual([
      { createdAt: { lt: firstProfile.createdAt } },
      {
        createdAt: firstProfile.createdAt,
        publicId: { lt: firstProfile.publicId },
      },
    ]);
  });

  it('returns a stable empty page and rejects malformed cursors', async () => {
    const service = new AdminUsersService({
      viewingProfile: { findMany: vi.fn().mockResolvedValue([]) },
    } as unknown as PrismaService);

    await expect(service.list(actor, { limit: 20 })).resolves.toEqual({
      items: [],
      nextCursor: null,
    });
    await expect(
      service.list(actor, { limit: 20, cursor: 'not-a-cursor' }),
    ).rejects.toMatchObject({ status: 400 });
  });
});

describe('Admin user endpoint authorization', () => {
  it('rejects an unauthenticated request before database access', async () => {
    const findFirst = vi.fn();
    const guard = new AdminGuard({
      administrator: { findFirst },
    } as unknown as PrismaService);
    const context = {
      switchToHttp: () => ({ getRequest: () => ({}) }),
    } as never;

    await expect(guard.canActivate(context)).rejects.toMatchObject({
      status: 401,
    });
    expect(findFirst).not.toHaveBeenCalled();
  });

  it('rejects a signed-in non-admin with a generic forbidden response', async () => {
    const guard = new AdminGuard({
      administrator: { findFirst: vi.fn().mockResolvedValue(null) },
    } as unknown as PrismaService);
    const request = {
      firebaseIdentity: {
        uid: 'viewer',
        email: 'hidden@example.test',
        emailVerified: true,
      },
    };
    const context = {
      switchToHttp: () => ({ getRequest: () => request }),
    } as never;

    await expect(guard.canActivate(context)).rejects.toMatchObject({
      status: 403,
      response: {
        code: 'FORBIDDEN',
        message: 'You do not have permission to perform this action.',
      },
    });
  });

  it('accepts an active administrator and attaches only admin identity', async () => {
    const administrator = { ...actor };
    const guard = new AdminGuard({
      administrator: { findFirst: vi.fn().mockResolvedValue(administrator) },
    } as unknown as PrismaService);
    const request: Record<string, unknown> = {
      firebaseIdentity: {
        uid: 'admin',
        email: 'hidden@example.test',
        emailVerified: true,
      },
    };
    const context = {
      switchToHttp: () => ({ getRequest: () => request }),
    } as never;

    await expect(guard.canActivate(context)).resolves.toBe(true);
    expect(request.adminIdentity).toEqual(administrator);
  });
});
