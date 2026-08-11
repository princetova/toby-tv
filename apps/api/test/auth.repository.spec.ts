import { afterEach, describe, expect, it, vi } from 'vitest';

import { PrismaAuthRepository } from '../src/auth/infrastructure/prisma-auth.repository.js';
import type { PrismaService } from '../src/prisma/prisma.service.js';

const now = new Date('2026-08-11T18:00:00.000Z');

function existingUser(emailVerifiedAt: Date | null) {
  return {
    id: '10000000-0000-4000-8000-000000000001',
    firebaseUid: 'firebase-development-user',
    displayName: 'Toby Viewer',
    email: 'viewer@example.com',
    passwordHash: null,
    status: 'ACTIVE' as const,
    emailVerifiedAt,
    termsVersion: 'v1',
    termsAcceptedAt: now,
    marketingOptIn: false,
    disabledAt: null,
    createdAt: now,
    updatedAt: now,
  };
}

afterEach(() => {
  vi.useRealTimers();
});

describe('PrismaAuthRepository Firebase verification synchronization', () => {
  it('records verification time when a verified profile is synchronized', async () => {
    vi.useFakeTimers();
    vi.setSystemTime(now);
    const update = vi.fn().mockResolvedValue(existingUser(now));
    const transaction = {
      user: {
        findUnique: vi.fn().mockResolvedValue(existingUser(null)),
        update,
        create: vi.fn(),
      },
    };
    const prisma = {
      $transaction: (callback: (tx: typeof transaction) => unknown) =>
        callback(transaction),
    };
    const repository = new PrismaAuthRepository(
      prisma as unknown as PrismaService,
    );

    await repository.syncProfile({
      firebaseUid: 'firebase-development-user',
      email: 'viewer@example.com',
      emailVerified: true,
      displayName: 'Toby Viewer',
      marketingOptIn: false,
      termsVersion: 'v1',
      termsAcceptedAt: now,
    });

    expect(update).toHaveBeenCalledWith(
      expect.objectContaining({
        data: expect.objectContaining({ emailVerifiedAt: now }),
      }),
    );
  });

  it('preserves an existing verification time for a verified returning user', async () => {
    const originalVerification = new Date('2026-08-01T12:00:00.000Z');
    const update = vi.fn().mockResolvedValue(existingUser(originalVerification));
    const prisma = {
      user: {
        findUnique: vi.fn().mockResolvedValue(existingUser(originalVerification)),
        update,
      },
    };
    const repository = new PrismaAuthRepository(
      prisma as unknown as PrismaService,
    );

    await repository.refreshFirebaseIdentity({
      uid: 'firebase-development-user',
      email: 'viewer@example.com',
      emailVerified: true,
    });

    expect(update).toHaveBeenCalledWith(
      expect.objectContaining({
        data: expect.objectContaining({
          emailVerifiedAt: originalVerification,
          status: 'ACTIVE',
        }),
      }),
    );
  });

  it('clears database verification eligibility when Firebase is unverified', async () => {
    const update = vi.fn().mockResolvedValue({
      ...existingUser(null),
      status: 'PENDING_VERIFICATION' as const,
    });
    const prisma = {
      user: {
        findUnique: vi.fn().mockResolvedValue(existingUser(now)),
        update,
      },
    };
    const repository = new PrismaAuthRepository(
      prisma as unknown as PrismaService,
    );

    await repository.refreshFirebaseIdentity({
      uid: 'firebase-development-user',
      email: 'viewer@example.com',
      emailVerified: false,
    });

    expect(update).toHaveBeenCalledWith(
      expect.objectContaining({
        data: expect.objectContaining({
          emailVerifiedAt: null,
          status: 'PENDING_VERIFICATION',
        }),
      }),
    );
  });
});
