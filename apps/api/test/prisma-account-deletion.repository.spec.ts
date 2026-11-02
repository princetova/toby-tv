import { describe, expect, it, vi } from 'vitest';

import type { PrismaService } from '../src/prisma/prisma.service.js';
import { PrismaAccountDeletionRepository } from '../src/auth/infrastructure/prisma-account-deletion.repository.js';

function model() {
  return {
    findUnique: vi.fn(),
    update: vi.fn().mockResolvedValue({}),
    updateMany: vi.fn().mockResolvedValue({ count: 1 }),
    deleteMany: vi.fn().mockResolvedValue({ count: 1 }),
  };
}

function fixture() {
  const tx = {
    user: model(),
    viewingProfile: model(),
    myListEntry: model(),
    watchProgress: model(),
    movieMicroReviewSelection: model(),
    episodeMicroReviewSelection: model(),
    blindBoxPick: model(),
    commentLike: model(),
    privateMessageReaction: model(),
    privateMessagePreference: model(),
    privateConversationParticipant: model(),
    profileBlock: model(),
    chatRequest: model(),
    notification: model(),
    comment: model(),
    privateMessage: model(),
    emailVerificationCode: model(),
    authSession: model(),
    profileAvatarUpload: model(),
    privateMessageImageUpload: model(),
  };
  const prisma = {
    ...tx,
    $transaction: vi.fn(async (value: unknown) => {
      if (typeof value === 'function') {
        return (value as (client: typeof tx) => unknown)(tx);
      }
      return Promise.all(value as Promise<unknown>[]);
    }),
  } as unknown as PrismaService;
  return {
    tx,
    repository: new PrismaAccountDeletionRepository(prisma),
  };
}

describe('PrismaAccountDeletionRepository', () => {
  it('anonymizes identity and removes owner-scoped personal state', async () => {
    const value = fixture();
    value.tx.user.findUnique.mockResolvedValue({
      id: 'user-id',
      deletionRequestedAt: null,
      administrator: null,
      viewingProfile: {
        id: 'profile-id',
        avatarKey: 'https://media.example.test/profile-avatars/avatar.png?v=1',
        avatarUploads: [{ storageKey: 'profile-avatars/pending/avatar.png' }],
        sentImageUploads: [
          {
            temporaryStorageKey: 'social/messages/images/pending/photo.png',
            approvedStorageKey: 'social/messages/images/photo.png',
          },
        ],
      },
    });

    const snapshot = await value.repository.prepare('firebase-viewer');

    expect(snapshot).toMatchObject({
      userId: 'user-id',
      profileId: 'profile-id',
      storageKeys: [
        'profile-avatars/pending/avatar.png',
        'social/messages/images/pending/photo.png',
        'social/messages/images/photo.png',
      ],
    });
    expect(value.tx.user.update).toHaveBeenCalledWith(
      expect.objectContaining({
        where: { id: 'user-id' },
        data: expect.objectContaining({
          status: 'DELETION_PENDING',
          displayName: 'Deleted account',
          email: 'deleted+user-id@deleted.invalid',
          emailVerifiedAt: null,
          marketingOptIn: false,
        }),
      }),
    );
    expect(value.tx.viewingProfile.update).toHaveBeenCalledWith(
      expect.objectContaining({
        where: { id: 'profile-id' },
        data: expect.objectContaining({
          name: 'Deleted viewer',
          avatarKey: null,
          publicBio: null,
        }),
      }),
    );
    expect(value.tx.myListEntry.deleteMany).toHaveBeenCalledWith({
      where: { profileId: 'profile-id' },
    });
    expect(value.tx.watchProgress.deleteMany).toHaveBeenCalledWith({
      where: { profileId: 'profile-id' },
    });
    expect(value.tx.comment.updateMany).toHaveBeenCalledWith(
      expect.objectContaining({
        where: { profileId: 'profile-id' },
        data: expect.objectContaining({
          body: '[deleted account]',
          moderationState: 'DELETED',
          mediaRef: null,
        }),
      }),
    );
    expect(value.tx.privateMessage.updateMany).toHaveBeenCalledWith(
      expect.objectContaining({
        where: { senderProfileId: 'profile-id' },
        data: expect.objectContaining({ body: '', mediaRef: null }),
      }),
    );
  });

  it('refuses administrator deletion before changing any account data', async () => {
    const value = fixture();
    value.tx.user.findUnique.mockResolvedValue({
      id: 'admin-user-id',
      deletionRequestedAt: null,
      administrator: { id: 'admin-id' },
      viewingProfile: null,
    });

    await expect(value.repository.prepare('admin-firebase')).rejects.toMatchObject({
      code: 'ADMIN_ACCOUNT_DELETION_REQUIRES_TRANSFER',
      status: 409,
    });
    expect(value.tx.user.update).not.toHaveBeenCalled();
  });

  it('finalizes a retry-safe tombstone without deleting the retained record', async () => {
    const value = fixture();

    await value.repository.finalize('user-id', 'firebase-viewer');

    expect(value.tx.user.updateMany).toHaveBeenCalledWith({
      where: {
        id: 'user-id',
        OR: [{ firebaseUid: 'firebase-viewer' }, { firebaseUid: null }],
        status: { in: ['DELETION_PENDING', 'DELETED'] },
      },
      data: {
        firebaseUid: null,
        status: 'DELETED',
        deletedAt: expect.any(Date),
      },
    });
    expect(value.tx.user.deleteMany).not.toHaveBeenCalled();
  });
});
