import { describe, expect, it } from 'vitest';

import { AuthService } from '../src/auth/application/auth.service.js';
import type { AuthUser, FirebaseIdentity, ProfileSyncInput } from '../src/auth/domain/auth.models.js';
import type { AuthRepository } from '../src/auth/domain/auth.ports.js';
import type { AppConfig } from '../src/config/app-config.js';

class MemoryRepository implements AuthRepository {
  user: AuthUser | null = null;
  synced?: ProfileSyncInput;

  async syncProfile(input: ProfileSyncInput): Promise<AuthUser> {
    this.synced = input;
    this.user = {
      id: 'profile-id',
      firebaseUid: input.firebaseUid,
      displayName: input.displayName,
      email: input.email,
      status: input.emailVerified ? 'ACTIVE' : 'PENDING_VERIFICATION',
    };
    return this.user;
  }

  async findByFirebaseUid(): Promise<AuthUser | null> {
    return this.user;
  }

  async refreshFirebaseIdentity(identity: FirebaseIdentity): Promise<AuthUser | null> {
    if (!this.user) return null;
    this.user = {
      ...this.user,
      email: identity.email,
      status:
        ['DISABLED', 'DELETION_PENDING', 'DELETED'].includes(this.user.status)
          ? this.user.status
          : identity.emailVerified
            ? 'ACTIVE'
            : this.user.status,
    };
    return this.user;
  }
}

const config = {
  auth: { termsVersion: '2026-08-06' },
} as AppConfig;

const identity: FirebaseIdentity = {
  uid: 'firebase-user-id',
  email: 'Viewer@Example.com',
  emailVerified: false,
};

describe('AuthService Firebase profile flow', () => {
  it('synchronizes an unverified Firebase profile without credentials', async () => {
    const repository = new MemoryRepository();
    const service = new AuthService(repository, config);

    await expect(service.syncProfile(identity, {
      displayName: ' Toby Viewer ',
      marketingOptIn: true,
    })).resolves.toEqual({
      id: 'profile-id',
      displayName: 'Toby Viewer',
      email: 'viewer@example.com',
    });
    expect(repository.synced).toMatchObject({
      firebaseUid: identity.uid,
      email: 'viewer@example.com',
      marketingOptIn: true,
      termsVersion: '2026-08-06',
    });
  });

  it('requires verified Firebase email for the protected current user', async () => {
    const repository = new MemoryRepository();
    const service = new AuthService(repository, config);
    await service.syncProfile(identity, { displayName: 'Toby Viewer', marketingOptIn: false });

    await expect(service.getCurrentUser(identity)).rejects.toMatchObject({ status: 403 });
    await expect(service.getCurrentUser({ ...identity, emailVerified: true })).resolves.toMatchObject({
      id: 'profile-id',
    });
  });

  it('does not reactivate a disabled application user', async () => {
    const repository = new MemoryRepository();
    const service = new AuthService(repository, config);
    await service.syncProfile(
      { ...identity, emailVerified: true },
      { displayName: 'Toby Viewer', marketingOptIn: false },
    );
    repository.user = { ...repository.user!, status: 'DISABLED' };

    await expect(
      service.getCurrentUser({ ...identity, emailVerified: true }),
    ).rejects.toMatchObject({ status: 403, code: 'ACCOUNT_DISABLED' });
  });

  it('does not reactivate an account whose deletion is pending', async () => {
    const repository = new MemoryRepository();
    const service = new AuthService(repository, config);
    await service.syncProfile(
      { ...identity, emailVerified: true },
      { displayName: 'Toby Viewer', marketingOptIn: false },
    );
    repository.user = { ...repository.user!, status: 'DELETION_PENDING' };

    await expect(
      service.getCurrentUser({ ...identity, emailVerified: true }),
    ).rejects.toMatchObject({
      status: 403,
      code: 'ACCOUNT_DELETION_IN_PROGRESS',
    });
  });
});
