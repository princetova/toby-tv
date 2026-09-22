import { Injectable } from '@nestjs/common';

import { PrismaService } from '../../prisma/prisma.service.js';
import type {
  AuthUser,
  FirebaseIdentity,
  ProfileSyncInput,
  UserStatus,
} from '../domain/auth.models.js';
import type { AuthRepository } from '../domain/auth.ports.js';

type PrismaUser = {
  id: string;
  firebaseUid: string | null;
  displayName: string;
  email: string;
  status: UserStatus;
};

function mapUser(user: PrismaUser): AuthUser {
  return user;
}

@Injectable()
export class PrismaAuthRepository implements AuthRepository {
  constructor(private readonly prisma: PrismaService) {}

  async syncProfile(input: ProfileSyncInput): Promise<AuthUser> {
    return this.prisma.$transaction(async (transaction) => {
      const byUid = await transaction.user.findUnique({
        where: { firebaseUid: input.firebaseUid },
      });
      const byEmail = byUid
        ? null
        : await transaction.user.findUnique({ where: { email: input.email } });
      const existing = byUid ?? byEmail;

      if (
        existing?.firebaseUid &&
        existing.firebaseUid !== input.firebaseUid
      ) {
        throw new Error('FIREBASE_IDENTITY_CONFLICT');
      }

      if (existing) {
        const user = await transaction.user.update({
          where: { id: existing.id },
          data: {
            firebaseUid: input.firebaseUid,
            displayName: input.displayName,
            email: input.email,
            marketingOptIn: input.marketingOptIn,
            emailVerifiedAt: input.emailVerified
              ? existing.emailVerifiedAt ?? new Date()
              : null,
            status: ['DISABLED', 'DELETION_PENDING', 'DELETED'].includes(
              existing.status,
            )
              ? existing.status
              : input.emailVerified
                ? 'ACTIVE'
                : 'PENDING_VERIFICATION',
          },
        });
        return mapUser(user);
      }

      const user = await transaction.user.create({
        data: {
          firebaseUid: input.firebaseUid,
          displayName: input.displayName,
          email: input.email,
          passwordHash: null,
          status: input.emailVerified ? 'ACTIVE' : 'PENDING_VERIFICATION',
          emailVerifiedAt: input.emailVerified ? new Date() : null,
          termsVersion: input.termsVersion,
          termsAcceptedAt: input.termsAcceptedAt,
          marketingOptIn: input.marketingOptIn,
        },
      });
      return mapUser(user);
    });
  }

  async findByFirebaseUid(firebaseUid: string): Promise<AuthUser | null> {
    const user = await this.prisma.user.findUnique({ where: { firebaseUid } });
    return user ? mapUser(user) : null;
  }

  async refreshFirebaseIdentity(
    identity: FirebaseIdentity,
  ): Promise<AuthUser | null> {
    const existing = await this.prisma.user.findUnique({
      where: { firebaseUid: identity.uid },
    });
    if (!existing) {
      return null;
    }
    if (
      ['DISABLED', 'DELETION_PENDING', 'DELETED'].includes(existing.status)
    ) {
      return mapUser(existing);
    }
    const user = await this.prisma.user.update({
      where: { id: existing.id },
      data: {
        email: identity.email,
        emailVerifiedAt: identity.emailVerified
          ? existing.emailVerifiedAt ?? new Date()
          : null,
        status: identity.emailVerified
          ? 'ACTIVE'
          : 'PENDING_VERIFICATION',
      },
    });
    return mapUser(user);
  }
}
