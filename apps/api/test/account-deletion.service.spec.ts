import { describe, expect, it, vi } from 'vitest';

import { S3ArtworkStorage } from '../src/admin/infrastructure/s3-artwork.storage.js';
import { AccountDeletionService } from '../src/auth/application/account-deletion.service.js';
import type { FirebaseIdentity } from '../src/auth/domain/auth.models.js';
import type {
  AccountDeletionRepository,
  AccountDeletionSnapshot,
  FirebaseAccountAdmin,
} from '../src/auth/domain/auth.ports.js';
import { ApiHttpException } from '../src/common/http/api-http.exception.js';
import type { AppConfig } from '../src/config/app-config.js';

const identity: FirebaseIdentity = {
  uid: 'firebase-viewer',
  email: 'viewer@example.com',
  emailVerified: true,
};

const snapshot: AccountDeletionSnapshot = {
  userId: 'user-id',
  profileId: 'profile-id',
  avatarReference:
    'https://media.example.test/profile-avatars/avatar.png?v=1',
  storageKeys: [
    'profile-avatars/pending/avatar.png',
    'social/messages/images/photo.png',
  ],
};

class FakeDeletionRepository implements AccountDeletionRepository {
  preparedWith?: string;
  removed?: AccountDeletionSnapshot;
  finalized?: { userId: string; firebaseUid: string };
  prepareError?: Error;

  async prepare(firebaseUid: string) {
    this.preparedWith = firebaseUid;
    if (this.prepareError) throw this.prepareError;
    return snapshot;
  }

  async removePreparedData(value: AccountDeletionSnapshot) {
    this.removed = value;
  }

  async finalize(userId: string, firebaseUid: string) {
    this.finalized = { userId, firebaseUid };
  }
}

class FakeFirebaseAdmin implements FirebaseAccountAdmin {
  deleted: string[] = [];
  failure?: Error;

  async deleteUser(firebaseUid: string) {
    if (this.failure) throw this.failure;
    this.deleted.push(firebaseUid);
  }
}

function fixture() {
  const repository = new FakeDeletionRepository();
  const firebase = new FakeFirebaseAdmin();
  const config = {
    artworkStorage: {
      enabled: true,
      endpoint: 'https://storage.example.test',
      region: 'auto',
      bucket: 'toby-tv',
      accessKeyId: 'test',
      secretAccessKey: 'test',
      publicBaseUrl: 'https://media.example.test',
      forcePathStyle: true,
      uploadTokenTtlSeconds: 300,
      maxFileSizeBytes: 1024,
    },
  } as AppConfig;
  const storage = new S3ArtworkStorage(config);
  const deletedObjects: string[][] = [];
  vi.spyOn(storage, 'deleteOwnedObjects').mockImplementation(async (keys) => {
    deletedObjects.push([...keys]);
  });
  const service = new AccountDeletionService(repository, firebase, storage);
  return { repository, firebase, storage, deletedObjects, service };
}

describe('AccountDeletionService', () => {
  it('derives the account from the verified identity and completes the workflow', async () => {
    const value = fixture();

    await expect(value.service.delete(identity)).resolves.toEqual({
      deleted: true,
    });

    expect(value.repository.preparedWith).toBe(identity.uid);
    expect(value.deletedObjects).toEqual([
      [
        ...snapshot.storageKeys,
        'profile-avatars/avatar.png',
      ],
    ]);
    expect(value.repository.removed).toBe(snapshot);
    expect(value.firebase.deleted).toEqual([identity.uid]);
    expect(value.repository.finalized).toEqual({
      userId: snapshot.userId,
      firebaseUid: identity.uid,
    });
  });

  it('requires a verified Firebase identity', async () => {
    const value = fixture();

    await expect(
      value.service.delete({ ...identity, emailVerified: false }),
    ).rejects.toMatchObject({ code: 'EMAIL_NOT_VERIFIED', status: 403 });
    expect(value.repository.preparedWith).toBeUndefined();
    expect(value.firebase.deleted).toEqual([]);
  });

  it('fails safely when the repository identifies an administrator', async () => {
    const value = fixture();
    value.repository.prepareError = new ApiHttpException(
      'ADMIN_ACCOUNT_DELETION_REQUIRES_TRANSFER',
      'Administrator accounts require transfer.',
      409,
    );

    await expect(value.service.delete(identity)).rejects.toMatchObject({
      code: 'ADMIN_ACCOUNT_DELETION_REQUIRES_TRANSFER',
      status: 409,
    });
    expect(value.firebase.deleted).toEqual([]);
  });

  it('does not delete Firebase until owned media cleanup succeeds', async () => {
    const value = fixture();
    vi.mocked(value.storage.deleteOwnedObjects).mockRejectedValueOnce(
      new ApiHttpException('ACCOUNT_MEDIA_CLEANUP_FAILED', 'Retry.', 503),
    );

    await expect(value.service.delete(identity)).rejects.toMatchObject({
      code: 'ACCOUNT_MEDIA_CLEANUP_FAILED',
      status: 503,
    });
    expect(value.repository.removed).toBeUndefined();
    expect(value.firebase.deleted).toEqual([]);
  });

  it('fully tombstones the database before a retryable Firebase failure', async () => {
    const value = fixture();
    value.firebase.failure = new Error('temporary Firebase failure');

    await expect(value.service.delete(identity)).rejects.toMatchObject({
      code: 'ACCOUNT_DELETION_RETRY_REQUIRED',
      status: 503,
    });
    expect(value.repository.removed).toBe(snapshot);
    expect(value.repository.finalized).toEqual({
      userId: snapshot.userId,
      firebaseUid: identity.uid,
    });
  });
});
