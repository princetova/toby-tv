import { Injectable } from '@nestjs/common';

import { PrismaService } from '../prisma/prisma.service.js';
import {
  connectionPair,
  lockConnectionPair,
} from '../chat-requests/connection-pair.js';
import { canProfilesMessageInTransaction } from './messaging-permission.js';
import type {
  BlockPagePosition,
  ProfileBlockStore,
} from './profile-block.models.js';

const activeUser = {
  status: 'ACTIVE' as const,
  emailVerifiedAt: { not: null },
  firebaseUid: { not: null },
};

const blockProfile = {
  id: true,
  publicId: true,
  name: true,
  avatarKey: true,
  user: { select: { status: true } },
} as const;

@Injectable()
export class PrismaProfileBlockStore implements ProfileBlockStore {
  constructor(private readonly prisma: PrismaService) {}

  async viewer(firebaseUid: string) {
    const profile = await this.prisma.viewingProfile.findFirst({
      where: { user: { ...activeUser, firebaseUid } },
      select: blockProfile,
    });
    return profile ? this.mapProfile(profile) : null;
  }

  async publicProfile(publicId: string) {
    const profile = await this.prisma.viewingProfile.findFirst({
      where: { publicId, user: activeUser },
      select: blockProfile,
    });
    return profile ? this.mapProfile(profile) : null;
  }

  async profileByPublicId(publicId: string) {
    const profile = await this.prisma.viewingProfile.findUnique({
      where: { publicId },
      select: blockProfile,
    });
    return profile ? this.mapProfile(profile) : null;
  }

  async pairBlocked(profileA: string, profileB: string) {
    return (
      (await this.prisma.profileBlock.count({
        where: {
          OR: [
            { blockerProfileId: profileA, blockedProfileId: profileB },
            { blockerProfileId: profileB, blockedProfileId: profileA },
          ],
        },
      })) > 0
    );
  }

  async block(blockerId: string, blockedId: string, now: Date) {
    const pair = connectionPair(blockerId, blockedId);
    await this.prisma.$transaction(async (transaction) => {
      await lockConnectionPair(transaction, blockerId, blockedId);
      await transaction.profileBlock.upsert({
        where: {
          blockerProfileId_blockedProfileId: {
            blockerProfileId: blockerId,
            blockedProfileId: blockedId,
          },
        },
        create: {
          blockerProfileId: blockerId,
          blockedProfileId: blockedId,
          createdAt: now,
        },
        update: {},
      });
      const request = await transaction.chatRequest.findUnique({
        where: { pairLow_pairHigh: pair },
        select: { id: true },
      });
      if (!request) return;
      await transaction.chatRequest.updateMany({
        where: {
          id: request.id,
          status: { in: ['PENDING', 'ACCEPTED'] },
        },
        data: { status: 'CANCELLED', updatedAt: now },
      });
      await transaction.notification.updateMany({
        where: {
          chatRequestId: request.id,
          type: { in: ['CHAT_REQUEST_RECEIVED', 'CHAT_REQUEST_ACCEPTED'] },
          readAt: null,
        },
        data: { readAt: now },
      });
    });
  }

  async unblock(blockerId: string, blockedId: string) {
    await this.prisma.$transaction(async (transaction) => {
      await lockConnectionPair(transaction, blockerId, blockedId);
      await transaction.profileBlock.deleteMany({
        where: {
          blockerProfileId: blockerId,
          blockedProfileId: blockedId,
        },
      });
    });
  }

  async blocked(
    blockerId: string,
    limit: number,
    after?: BlockPagePosition,
  ) {
    const rows = await this.prisma.profileBlock.findMany({
      where: {
        blockerProfileId: blockerId,
        ...(after
          ? {
              OR: [
                { createdAt: { lt: after.createdAt } },
                {
                  createdAt: after.createdAt,
                  blockedProfileId: { lt: after.blockedProfileId },
                },
              ],
            }
          : {}),
      },
      select: {
        createdAt: true,
        blocked: { select: blockProfile },
      },
      orderBy: [{ createdAt: 'desc' }, { blockedProfileId: 'desc' }],
      take: limit + 1,
    });
    return rows.map((row) => ({
      createdAt: row.createdAt,
      blocked: this.mapProfile(row.blocked),
    }));
  }

  async canProfilesMessage(profileA: string, profileB: string) {
    return this.prisma.$transaction((transaction) =>
      canProfilesMessageInTransaction(transaction, profileA, profileB),
    );
  }

  private mapProfile(profile: {
    id: string;
    publicId: string;
    name: string;
    avatarKey: string | null;
    user: { status: string };
  }) {
    return {
      id: profile.id,
      publicId: profile.publicId,
      name: profile.name,
      avatarKey: profile.avatarKey,
      active: profile.user.status === 'ACTIVE',
    };
  }
}
