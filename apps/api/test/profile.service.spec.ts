import { describe, expect, it } from 'vitest';
import { validate } from 'class-validator';

import type { FirebaseIdentity } from '../src/auth/domain/auth.models.js';
import { AccessTokenGuard } from '../src/auth/presentation/access-token.guard.js';
import { NoStoreInterceptor } from '../src/common/http/no-store.interceptor.js';
import { ProfileService } from '../src/profile/application/profile.service.js';
import type {
  CreateViewingProfileInput,
  PublicViewingProfileRecord,
  UpdateViewingProfileInput,
  ViewingProfile,
} from '../src/profile/domain/profile.models.js';
import type { ViewingProfileRepository } from '../src/profile/domain/profile.ports.js';
import { ProfileController } from '../src/profile/presentation/profile.controller.js';
import {
  PublicProfileParamsDto,
  UpdateViewingProfileDto,
} from '../src/profile/presentation/profile.dto.js';

class MemoryProfileRepository implements ViewingProfileRepository {
  readonly profiles = new Map<string, ViewingProfile>();

  async findByFirebaseUid(firebaseUid: string) {
    return this.profiles.get(firebaseUid) ?? null;
  }

  async findPublicById(
    publicProfileId: string,
  ): Promise<PublicViewingProfileRecord | null> {
    for (const [firebaseUid, profile] of this.profiles) {
      if (profile.publicProfileId === publicProfileId) {
        return {
          publicProfileId,
          displayName: profile.name,
          avatarRef: profile.avatarKey,
          bio: profile.bio,
          ownerFirebaseUid: firebaseUid,
        };
      }
    }
    return null;
  }

  async create(input: CreateViewingProfileInput) {
    if (this.profiles.has(input.firebaseUid)) {
      throw new Error('PROFILE_ALREADY_EXISTS');
    }
    const profile = {
      id: `profile-${input.firebaseUid}`,
      publicProfileId: `00000000-0000-4000-8000-${input.firebaseUid
        .padEnd(12, '0')
        .slice(0, 12)}`,
      name: input.name,
      avatarKey: input.avatarKey,
      bio: null,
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
      ...(input.bio === undefined ? {} : { bio: input.bio }),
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

    await expect(
      service.create(viewer('owner'), { name: ' Toby Viewer ' }),
    ).resolves.toEqual({
      id: 'profile-owner',
      publicProfileId: '00000000-0000-4000-8000-owner0000000',
      name: 'Toby Viewer',
      avatarKey: null,
      bio: null,
    });
    await expect(
      service.create(viewer('owner'), { name: 'Second Profile' }),
    ).rejects.toMatchObject({ status: 409 });
  });

  it('never reads or updates another Firebase user profile', async () => {
    const repository = new MemoryProfileRepository();
    const service = new ProfileService(repository);
    await service.create(viewer('owner'), { name: 'Owner' });

    await expect(service.get(viewer('other'))).rejects.toMatchObject({
      status: 404,
    });
    await expect(
      service.update(viewer('other'), { name: 'Intruder' }),
    ).rejects.toMatchObject({ status: 404 });
    await expect(service.get(viewer('owner'))).resolves.toMatchObject({
      name: 'Owner',
    });
  });

  it('updates the sole profile through its verified Firebase owner', async () => {
    const repository = new MemoryProfileRepository();
    const service = new ProfileService(repository);
    await service.create(viewer('owner'), { name: 'Original' });

    await expect(
      service.update(viewer('owner'), { name: 'Updated' }),
    ).resolves.toMatchObject({ name: 'Updated' });
  });

  it('returns only safe public fields and identifies the viewer', async () => {
    const repository = new MemoryProfileRepository();
    const service = new ProfileService(repository);
    const created = await service.create(viewer('owner'), {
      name: 'Owner',
    });
    // Avatar references can only enter through the verified upload service.
    await repository.update({
      firebaseUid: 'owner',
      avatarKey: 'https://media.example/avatar.webp',
    });
    await service.update(viewer('owner'), { bio: 'Film night regular.' });

    const response = await service.getPublic(
      viewer('owner'),
      created.publicProfileId,
    );

    expect(response).toEqual({
      publicProfileId: created.publicProfileId,
      displayName: 'Owner',
      avatarRef: 'https://media.example/avatar.webp',
      bio: 'Film night regular.',
      isViewer: true,
    });
    expect(response).not.toHaveProperty('ownerFirebaseUid');
    expect(response).not.toHaveProperty('email');
    expect(response).not.toHaveProperty('id');
  });

  it('reflects profile edits and returns a generic unavailable response', async () => {
    const repository = new MemoryProfileRepository();
    const service = new ProfileService(repository);
    const created = await service.create(viewer('owner'), { name: 'Original' });
    await service.update(viewer('owner'), { name: 'Renamed' });

    await expect(
      service.getPublic(viewer('other'), created.publicProfileId),
    ).resolves.toMatchObject({ displayName: 'Renamed', isViewer: false });
    await expect(
      service.getPublic(
        viewer('other'),
        '00000000-0000-4000-8000-000000000099',
      ),
    ).rejects.toMatchObject({
      status: 404,
      code: 'PUBLIC_PROFILE_NOT_AVAILABLE',
    });
  });

  it('keeps opaque public IDs stable and distinct across profile edits', async () => {
    const repository = new MemoryProfileRepository();
    const service = new ProfileService(repository);
    const owner = await service.create(viewer('owner'), { name: 'Owner' });
    const other = await service.create(viewer('other'), { name: 'Other' });

    expect(owner.publicProfileId).not.toBe(other.publicProfileId);
    await service.update(viewer('owner'), { name: 'Renamed' });
    expect((await service.get(viewer('owner'))).publicProfileId).toBe(
      owner.publicProfileId,
    );

    repository.profiles.delete('owner');
    await expect(
      service.getPublic(viewer('other'), owner.publicProfileId),
    ).rejects.toMatchObject({
      status: 404,
      code: 'PUBLIC_PROFILE_NOT_AVAILABLE',
    });
  });

  it('rejects profile access before Firebase email verification', async () => {
    const repository = new MemoryProfileRepository();
    const service = new ProfileService(repository);
    const unverified = { ...viewer('owner'), emailVerified: false };

    await expect(
      service.create(unverified, { name: 'Owner' }),
    ).rejects.toMatchObject({ status: 403 });
    await expect(
      service.getPublic(unverified, '00000000-0000-4000-8000-000000000001'),
    ).rejects.toMatchObject({ status: 403 });
    expect(repository.profiles.size).toBe(0);
  });
});

describe('ProfileController public-profile protections', () => {
  it('requires Firebase authentication and marks responses no-store', () => {
    expect(Reflect.getMetadata('__guards__', ProfileController)).toContain(
      AccessTokenGuard,
    );
    expect(
      Reflect.getMetadata('__interceptors__', ProfileController),
    ).toContain(NoStoreInterceptor);
  });

  it('rejects malformed public profile identifiers before lookup', async () => {
    const params = new PublicProfileParamsDto();
    params.publicProfileId = 'sequential-profile-1';
    expect(await validate(params)).not.toHaveLength(0);

    params.publicProfileId = '00000000-0000-4000-8000-000000000001';
    expect(await validate(params)).toHaveLength(0);
  });

  it('bounds the optional public bio', async () => {
    const input = new UpdateViewingProfileDto();
    input.bio = 'x'.repeat(201);
    expect(await validate(input)).not.toHaveLength(0);
    input.bio = 'A short public bio.';
    expect(await validate(input)).toHaveLength(0);
  });
});
