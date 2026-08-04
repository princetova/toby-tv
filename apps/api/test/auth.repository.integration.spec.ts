import { createHash, randomUUID } from 'node:crypto';

import { afterAll, beforeAll, beforeEach, describe, expect, it } from 'vitest';

import type { AppConfig } from '../src/config/app-config.js';
import { PrismaService } from '../src/prisma/prisma.service.js';
import type { NewSessionRecord } from '../src/auth/domain/auth.models.js';
import { PrismaAuthRepository } from '../src/auth/infrastructure/prisma-auth.repository.js';
import { assertTestDatabaseResetAllowed } from './support/test-database-reset-guard.js';

const testDatabaseUrl = process.env.TEST_DATABASE_URL;
const approvedTestDatabaseUrl = testDatabaseUrl
  ? assertTestDatabaseResetAllowed({
      databaseUrl: testDatabaseUrl,
      allowReset: process.env.ALLOW_TEST_DATABASE_RESET,
    })
  : undefined;
const describeWithPostgres = approvedTestDatabaseUrl ? describe : describe.skip;

function testConfig(databaseUrl: string): AppConfig {
  return {
    environment: 'test',
    port: 3000,
    corsOrigins: [],
    databaseUrl,
    auth: {
      accessTokenSecret: 'a'.repeat(32),
      accessTokenTtlSeconds: 900,
      refreshTokenTtlDays: 30,
      verificationCodeTtlMinutes: 15,
      verificationCodePepper: 'b'.repeat(32),
      issuer: 'test',
      audience: 'test',
      termsVersion: '2026-08-03',
    },
    email: { provider: 'console', fromAddress: 'test@example.invalid' },
  };
}

function tokenHash(label: string): string {
  return createHash('sha256').update(label).digest('hex');
}

function sessionRecord(input: {
  userId: string;
  refreshTokenHash: string;
  expiresAt: Date;
  familyId?: string;
}): NewSessionRecord {
  return {
    id: randomUUID(),
    familyId: input.familyId ?? randomUUID(),
    userId: input.userId,
    refreshTokenHash: input.refreshTokenHash,
    expiresAt: input.expiresAt,
  };
}

describeWithPostgres('PrismaAuthRepository refresh rotation', () => {
  let prisma: PrismaService;
  let repository: PrismaAuthRepository;

  beforeAll(() => {
    prisma = new PrismaService(testConfig(approvedTestDatabaseUrl!));
    repository = new PrismaAuthRepository(prisma);
  });

  beforeEach(async () => {
    await prisma.user.deleteMany();
  });

  afterAll(async () => {
    await prisma?.$disconnect();
  });

  async function createUser(status: 'ACTIVE' | 'DISABLED' = 'ACTIVE') {
    return prisma.user.create({
      data: {
        displayName: 'Toby Viewer',
        email: `${randomUUID()}@example.com`,
        passwordHash: 'not-used-by-this-test',
        status,
        emailVerifiedAt: status === 'ACTIVE' ? new Date() : null,
        termsVersion: '2026-08-03',
        termsAcceptedAt: new Date(),
      },
    });
  }

  async function createCurrentSession(input?: {
    status?: 'ACTIVE' | 'DISABLED';
    expiresAt?: Date;
  }) {
    const user = await createUser(input?.status);
    const current = sessionRecord({
      userId: user.id,
      refreshTokenHash: tokenHash(`current:${randomUUID()}`),
      expiresAt:
        input?.expiresAt ?? new Date('2026-09-02T12:00:00.000Z'),
    });
    await repository.createSession(current);
    return { user, current };
  }

  it('rotates a valid session and preserves its user and family', async () => {
    const now = new Date('2026-08-03T12:00:00.000Z');
    const { user, current } = await createCurrentSession();
    const replacement = sessionRecord({
      userId: randomUUID(),
      refreshTokenHash: tokenHash('successful replacement'),
      expiresAt: new Date('2026-09-02T12:00:00.000Z'),
    });

    const result = await repository.rotateSession(
      current.refreshTokenHash,
      replacement,
      now,
    );

    expect(result?.id).toBe(user.id);
    const storedCurrent = await prisma.authSession.findUniqueOrThrow({
      where: { id: current.id },
    });
    const storedReplacement = await prisma.authSession.findUniqueOrThrow({
      where: { id: replacement.id },
    });
    expect(storedCurrent.revokedAt).toEqual(now);
    expect(storedCurrent.lastUsedAt).toEqual(now);
    expect(storedReplacement.userId).toBe(user.id);
    expect(storedReplacement.familyId).toBe(current.familyId);
    expect(storedReplacement.revokedAt).toBeNull();
  });

  it('revokes the active family after sequential reuse', async () => {
    const now = new Date('2026-08-03T12:00:00.000Z');
    const { current } = await createCurrentSession();
    const firstReplacement = sessionRecord({
      userId: randomUUID(),
      refreshTokenHash: tokenHash('sequential first'),
      expiresAt: new Date('2026-09-02T12:00:00.000Z'),
    });

    expect(
      await repository.rotateSession(
        current.refreshTokenHash,
        firstReplacement,
        now,
      ),
    ).not.toBeNull();
    const reused = await repository.rotateSession(
      current.refreshTokenHash,
      sessionRecord({
        userId: randomUUID(),
        refreshTokenHash: tokenHash('sequential second'),
        expiresAt: new Date('2026-09-02T12:00:00.000Z'),
      }),
      new Date(now.getTime() + 1_000),
    );

    expect(reused).toBeNull();
    expect(
      await prisma.authSession.count({
        where: { familyId: current.familyId, revokedAt: null },
      }),
    ).toBe(0);
  });

  it('allows only one concurrent claim and revokes its successor family', async () => {
    const now = new Date('2026-08-03T12:00:00.000Z');
    const { current } = await createCurrentSession();
    const attempts = ['concurrent first', 'concurrent second'].map((label) =>
      repository.rotateSession(
        current.refreshTokenHash,
        sessionRecord({
          userId: randomUUID(),
          refreshTokenHash: tokenHash(label),
          expiresAt: new Date('2026-09-02T12:00:00.000Z'),
        }),
        now,
      ),
    );

    const results = await Promise.all(attempts);

    expect(results.filter((result) => result !== null)).toHaveLength(1);
    expect(
      await prisma.authSession.count({
        where: { familyId: current.familyId },
      }),
    ).toBe(2);
    expect(
      await prisma.authSession.count({
        where: { familyId: current.familyId, revokedAt: null },
      }),
    ).toBe(0);
  });

  it('rejects and revokes an expired session without a successor', async () => {
    const now = new Date('2026-08-03T12:00:00.000Z');
    const { current } = await createCurrentSession({
      expiresAt: new Date(now.getTime() - 1),
    });
    const replacement = sessionRecord({
      userId: randomUUID(),
      refreshTokenHash: tokenHash('expired replacement'),
      expiresAt: new Date('2026-09-02T12:00:00.000Z'),
    });

    expect(
      await repository.rotateSession(
        current.refreshTokenHash,
        replacement,
        now,
      ),
    ).toBeNull();
    expect(
      await prisma.authSession.findUniqueOrThrow({
        where: { id: current.id },
      }),
    ).toMatchObject({ revokedAt: now });
    expect(
      await prisma.authSession.findUnique({ where: { id: replacement.id } }),
    ).toBeNull();
  });

  it('rejects and revokes a disabled user session without a successor', async () => {
    const now = new Date('2026-08-03T12:00:00.000Z');
    const { current } = await createCurrentSession({ status: 'DISABLED' });
    const replacement = sessionRecord({
      userId: randomUUID(),
      refreshTokenHash: tokenHash('disabled replacement'),
      expiresAt: new Date('2026-09-02T12:00:00.000Z'),
    });

    expect(
      await repository.rotateSession(
        current.refreshTokenHash,
        replacement,
        now,
      ),
    ).toBeNull();
    expect(
      await prisma.authSession.findUniqueOrThrow({
        where: { id: current.id },
      }),
    ).toMatchObject({ revokedAt: now });
    expect(
      await prisma.authSession.findUnique({ where: { id: replacement.id } }),
    ).toBeNull();
  });
});
