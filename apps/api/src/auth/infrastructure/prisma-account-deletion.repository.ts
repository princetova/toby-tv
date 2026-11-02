import { randomUUID } from 'node:crypto';

import { Injectable } from '@nestjs/common';

import { ApiHttpException } from '../../common/http/api-http.exception.js';
import { PrismaService } from '../../prisma/prisma.service.js';
import type {
  AccountDeletionRepository,
  AccountDeletionSnapshot,
} from '../domain/auth.ports.js';

@Injectable()
export class PrismaAccountDeletionRepository
  implements AccountDeletionRepository
{
  constructor(private readonly prisma: PrismaService) {}

  async prepare(firebaseUid: string): Promise<AccountDeletionSnapshot> {
    return this.prisma.$transaction(async (tx) => {
      const user = await tx.user.findUnique({
        where: { firebaseUid },
        select: {
          id: true,
          deletionRequestedAt: true,
          administrator: { select: { id: true } },
          viewingProfile: {
            select: {
              id: true,
              avatarKey: true,
              avatarUploads: { select: { storageKey: true } },
              sentImageUploads: {
                select: {
                  temporaryStorageKey: true,
                  approvedStorageKey: true,
                },
              },
            },
          },
        },
      });
      if (!user) {
        return {
          userId: null,
          profileId: null,
          avatarReference: null,
          storageKeys: [],
        };
      }
      if (user.administrator) {
        throw new ApiHttpException(
          'ADMIN_ACCOUNT_DELETION_REQUIRES_TRANSFER',
          'Administrator accounts cannot be deleted in the app. Transfer or remove administrator access first.',
          409,
        );
      }

      const now = new Date();
      const profile = user.viewingProfile;
      const storageKeys = profile
        ? [
            ...profile.avatarUploads.map((upload) => upload.storageKey),
            ...profile.sentImageUploads.flatMap((upload) => [
              upload.temporaryStorageKey,
              ...(upload.approvedStorageKey
                ? [upload.approvedStorageKey]
                : []),
            ]),
          ]
        : [];

      await tx.user.update({
        where: { id: user.id },
        data: {
          status: 'DELETION_PENDING',
          displayName: 'Deleted account',
          email: `deleted+${user.id}@deleted.invalid`,
          passwordHash: null,
          emailVerifiedAt: null,
          marketingOptIn: false,
          deletionRequestedAt: user.deletionRequestedAt ?? now,
        },
      });

      if (profile) {
        const profileId = profile.id;
        await tx.viewingProfile.update({
          where: { id: profileId },
          data: {
            publicId: randomUUID(),
            name: 'Deleted viewer',
            avatarKey: null,
            publicBio: null,
          },
        });
        await Promise.all([
          tx.myListEntry.deleteMany({ where: { profileId } }),
          tx.watchProgress.deleteMany({ where: { profileId } }),
          tx.movieMicroReviewSelection.deleteMany({ where: { profileId } }),
          tx.episodeMicroReviewSelection.deleteMany({ where: { profileId } }),
          tx.blindBoxPick.deleteMany({ where: { profileId } }),
          tx.commentLike.deleteMany({ where: { profileId } }),
          tx.privateMessageReaction.deleteMany({ where: { profileId } }),
          tx.privateMessagePreference.deleteMany({ where: { profileId } }),
          tx.privateConversationParticipant.deleteMany({ where: { profileId } }),
          tx.profileBlock.deleteMany({
            where: {
              OR: [
                { blockerProfileId: profileId },
                { blockedProfileId: profileId },
              ],
            },
          }),
          tx.chatRequest.deleteMany({
            where: {
              OR: [{ senderId: profileId }, { recipientId: profileId }],
            },
          }),
          tx.notification.deleteMany({
            where: { recipientProfileId: profileId },
          }),
          tx.notification.updateMany({
            where: { actorProfileId: profileId },
            data: {
              actorProfileId: null,
              title: 'TOBY TV',
              body: 'An account associated with this notification was deleted.',
            },
          }),
          tx.comment.updateMany({
            where: { profileId },
            data: {
              body: '[deleted account]',
              mediaType: null,
              mediaSource: null,
              mediaId: null,
              mediaPreviewRef: null,
              mediaRef: null,
              mediaWidth: null,
              mediaHeight: null,
              mediaAltText: null,
              moderationState: 'DELETED',
              editedAt: now,
            },
          }),
          tx.privateMessage.updateMany({
            where: { senderProfileId: profileId },
            data: {
              body: '',
              mediaSource: null,
              mediaId: null,
              mediaPreviewRef: null,
              mediaRef: null,
              mediaWidth: null,
              mediaHeight: null,
              mediaAltText: null,
              deletedForEveryoneAt: now,
            },
          }),
        ]);
      }
      await Promise.all([
        tx.emailVerificationCode.deleteMany({ where: { userId: user.id } }),
        tx.authSession.deleteMany({ where: { userId: user.id } }),
      ]);

      return {
        userId: user.id,
        profileId: profile?.id ?? null,
        avatarReference: profile?.avatarKey ?? null,
        storageKeys,
      };
    });
  }

  async removePreparedData(snapshot: AccountDeletionSnapshot): Promise<void> {
    if (!snapshot.profileId) return;
    await this.prisma.$transaction([
      this.prisma.profileAvatarUpload.deleteMany({
        where: { profileId: snapshot.profileId },
      }),
      this.prisma.privateMessageImageUpload.deleteMany({
        where: { senderProfileId: snapshot.profileId },
      }),
    ]);
  }

  async finalize(userId: string, firebaseUid: string): Promise<void> {
    await this.prisma.user.updateMany({
      where: {
        id: userId,
        OR: [{ firebaseUid }, { firebaseUid: null }],
        status: { in: ['DELETION_PENDING', 'DELETED'] },
      },
      data: {
        firebaseUid: null,
        status: 'DELETED',
        deletedAt: new Date(),
      },
    });
  }
}
