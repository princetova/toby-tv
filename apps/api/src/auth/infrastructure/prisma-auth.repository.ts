import { Injectable } from '@nestjs/common';

import { PrismaService } from '../../prisma/prisma.service.js';
import type { AuthUser, NewSessionRecord } from '../domain/auth.models.js';
import type {
  AuthRepository,
  RegistrationPersistence,
} from '../domain/auth.ports.js';

type PrismaUser = {
  id: string;
  displayName: string;
  email: string;
  passwordHash: string;
  status: 'PENDING_VERIFICATION' | 'ACTIVE' | 'DISABLED';
};

function mapUser(user: PrismaUser): AuthUser {
  return user;
}

@Injectable()
export class PrismaAuthRepository implements AuthRepository {
  constructor(private readonly prisma: PrismaService) {}

  async savePendingRegistration(input: RegistrationPersistence) {
    return this.prisma.$transaction(async (transaction) => {
      const existing = await transaction.user.findUnique({
        where: { email: input.email },
      });
      if (existing && existing.status !== 'PENDING_VERIFICATION') {
        return { user: mapUser(existing), verificationIssued: false };
      }

      const user = existing
        ? await transaction.user.update({
            where: { id: existing.id },
            data: {
              displayName: input.displayName,
              passwordHash: input.passwordHash,
              marketingOptIn: input.marketingOptIn,
              termsVersion: input.termsVersion,
              termsAcceptedAt: input.termsAcceptedAt,
            },
          })
        : await transaction.user.create({
            data: {
              displayName: input.displayName,
              email: input.email,
              passwordHash: input.passwordHash,
              marketingOptIn: input.marketingOptIn,
              termsVersion: input.termsVersion,
              termsAcceptedAt: input.termsAcceptedAt,
            },
          });

      await transaction.emailVerificationCode.upsert({
        where: { userId: user.id },
        create: {
          userId: user.id,
          codeHash: input.verificationCodeHash,
          expiresAt: input.verificationExpiresAt,
        },
        update: {
          codeHash: input.verificationCodeHash,
          expiresAt: input.verificationExpiresAt,
          failedAttempts: 0,
          consumedAt: null,
          createdAt: input.termsAcceptedAt,
        },
      });
      return { user: mapUser(user), verificationIssued: true };
    });
  }

  async replaceVerificationChallenge(
    email: string,
    codeHash: string,
    expiresAt: Date,
  ): Promise<AuthUser | null> {
    return this.prisma.$transaction(async (transaction) => {
      const user = await transaction.user.findUnique({ where: { email } });
      if (!user || user.status !== 'PENDING_VERIFICATION') {
        return null;
      }
      await transaction.emailVerificationCode.upsert({
        where: { userId: user.id },
        create: { userId: user.id, codeHash, expiresAt },
        update: {
          codeHash,
          expiresAt,
          failedAttempts: 0,
          consumedAt: null,
          createdAt: new Date(),
        },
      });
      return mapUser(user);
    });
  }

  async findVerification(email: string) {
    const user = await this.prisma.user.findUnique({
      where: { email },
      include: { verificationCode: true },
    });
    if (!user?.verificationCode) {
      return null;
    }
    return {
      id: user.verificationCode.id,
      user: mapUser(user),
      codeHash: user.verificationCode.codeHash,
      expiresAt: user.verificationCode.expiresAt,
      failedAttempts: user.verificationCode.failedAttempts,
      consumedAt: user.verificationCode.consumedAt,
    };
  }

  async recordFailedVerification(id: string): Promise<void> {
    await this.prisma.emailVerificationCode.updateMany({
      where: { id, consumedAt: null },
      data: { failedAttempts: { increment: 1 } },
    });
  }

  async activateUserAndCreateSession(
    userId: string,
    challengeId: string,
    session: NewSessionRecord,
    now: Date,
  ): Promise<AuthUser | null> {
    return this.prisma.$transaction(async (transaction) => {
      const consumed = await transaction.emailVerificationCode.updateMany({
        where: {
          id: challengeId,
          userId,
          consumedAt: null,
          expiresAt: { gt: now },
          failedAttempts: { lt: 5 },
        },
        data: { consumedAt: now },
      });
      if (consumed.count !== 1) {
        return null;
      }
      const user = await transaction.user.update({
        where: { id: userId },
        data: { status: 'ACTIVE', emailVerifiedAt: now },
      });
      await transaction.authSession.create({ data: session });
      return mapUser(user);
    });
  }

  async findUserByEmail(email: string): Promise<AuthUser | null> {
    const user = await this.prisma.user.findUnique({ where: { email } });
    return user ? mapUser(user) : null;
  }

  async findActiveUserById(userId: string): Promise<AuthUser | null> {
    const user = await this.prisma.user.findFirst({
      where: { id: userId, status: 'ACTIVE' },
    });
    return user ? mapUser(user) : null;
  }

  async createSession(session: NewSessionRecord): Promise<void> {
    await this.prisma.authSession.create({ data: session });
  }

  async rotateSession(
    currentRefreshTokenHash: string,
    replacement: NewSessionRecord,
    now: Date,
  ): Promise<AuthUser | null> {
    return this.prisma.$transaction(async (transaction) => {
      const current = await transaction.authSession.findUnique({
        where: { refreshTokenHash: currentRefreshTokenHash },
        include: { user: true },
      });
      if (!current) {
        return null;
      }
      if (current.revokedAt) {
        await transaction.authSession.updateMany({
          where: { familyId: current.familyId, revokedAt: null },
          data: { revokedAt: now },
        });
        return null;
      }
      const claimed = await transaction.authSession.updateMany({
        where: { id: current.id, revokedAt: null },
        data: { revokedAt: now },
      });
      if (claimed.count !== 1) {
        await transaction.authSession.updateMany({
          where: { familyId: current.familyId, revokedAt: null },
          data: { revokedAt: now },
        });
        return null;
      }
      if (current.expiresAt <= now || current.user.status !== 'ACTIVE') {
        return null;
      }

      await transaction.authSession.update({
        where: { id: current.id },
        data: { lastUsedAt: now },
      });
      await transaction.authSession.create({
        data: {
          ...replacement,
          familyId: current.familyId,
          userId: current.userId,
        },
      });
      return mapUser(current.user);
    });
  }

  async revokeSession(refreshTokenHash: string, now: Date): Promise<void> {
    await this.prisma.authSession.updateMany({
      where: { refreshTokenHash, revokedAt: null },
      data: { revokedAt: now },
    });
  }
}
