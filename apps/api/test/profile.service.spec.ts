import { describe, expect, it } from 'vitest';

import type { FirebaseIdentity } from '../src/auth/domain/auth.models.js';
import { ProfileService } from '../src/profile/application/profile.service.js';
import type {
  CreateViewingProfileInput,
  UpdateViewingProfileInput,
  ViewingProfile,
} from '../src/profile/domain/profile.models.js';
import type { ViewingProfileRepository } from '../src/profile/domain/profile.ports.js';

class MemoryProfileRepository implements ViewingProfileRepository {
  readonly profiles = new Map<string, ViewingProfile>();

  async findByFirebaseUid(firebaseUid: string) {
    return this.profiles.get(firebaseUid) ?? null;
  }

  async create(input: CreateViewingProfileInput) {
    if (this.profiles.has(input.firebaseUid)) {
      throw new Error('PROFILE_ALREADY_EXISTS');
    }
    const profile = {
      id: `profile-${input.firebaseUid}`,
      name: input.name,
      avatarKey: input.avatarKey,
    };
    this.profiles.set(input.firebaseUid, profile);
    return profile;
  }

  async update(input: UpdateViewingProfileInput) {
    const existing = this.profiles.get(input.firebaseUid);
    if (!existing) return null;
    const profile = {
      ...existing,
      ...(input.name === undefined ? {} : { name: input.name }),
      ...(input.avatarKey === undefined ? {} : { avatarKey: input.avatarKey }),
    };
    this.profiles.set(input.firebaseUid, profile);
    return profile;
  }
}

const viewer = (uid: string): FirebaseIdentity => ({
  uid,
  email: `${uid}@example.com`,
  emailVerified: true,
});

describe('ProfileService single-profile ownership', () => {
  it('creates at most one profile for the verified Firebase uid', async () => {
    const repository = new MemoryProfileRepository();
    const service = new ProfileService(repository);

    await expect(service.create(viewer('owner'), { name: ' Toby Viewer ' })).resolves.toEqual({
      id: 'profile-owner',
      name: 'Toby Viewer',
      avatarKey: null,
    });
    await expect(service.create(viewer('owner'), { name: 'Second Profile' })).rejects.toMatchObject({
      status: 409,
    });
  });

  it('never reads or updates another Firebase user profile', async () => {
    const repository = new MemoryProfileRepository();
    const service = new ProfileService(repository);
    await service.create(viewer('owner'), { name: 'Owner' });

    await expect(service.get(viewer('other'))).rejects.toMatchObject({ status: 404 });
    await expect(service.update(viewer('other'), { name: 'Intruder' })).rejects.toMatchObject({ status: 404 });
    await expect(service.get(viewer('owner'))).resolves.toMatchObject({ name: 'Owner' });
  });

  it('updates the sole profile through its verified Firebase owner', async () => {
    const repository = new MemoryProfileRepository();
    const service = new ProfileService(repository);
    await service.create(viewer('owner'), { name: 'Original' });

    await expect(service.update(viewer('owner'), { name: 'Updated' })).resolves.toMatchObject({
      name: 'Updated',
    });
  });

  it('rejects profile access before Firebase email verification', async () => {
    const repository = new MemoryProfileRepository();
    const service = new ProfileService(repository);
    const unverified = { ...viewer('owner'), emailVerified: false };

    await expect(service.create(unverified, { name: 'Owner' })).rejects.toMatchObject({ status: 403 });
    expect(repository.profiles.size).toBe(0);
  });
});
