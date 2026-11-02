import { describe, expect, it, vi } from 'vitest';
import { validate } from 'class-validator';
import type { FirebaseIdentity } from '../src/auth/domain/auth.models.js';
import { AccessTokenGuard } from '../src/auth/presentation/access-token.guard.js';
import { NoStoreInterceptor } from '../src/common/http/no-store.interceptor.js';
import type { PrismaService } from '../src/prisma/prisma.service.js';
import type { S3ArtworkStorage } from '../src/admin/infrastructure/s3-artwork.storage.js';
import { ProfileService } from '../src/profile/application/profile.service.js';
import { ProfileAvatarService } from '../src/profile/application/profile-avatar.service.js';
import {
  AvatarUploadDto,
  ProfileAvatarController,
} from '../src/profile/presentation/profile-avatar.controller.js';
import { UpdateViewingProfileDto } from '../src/profile/presentation/profile.dto.js';

const identity: FirebaseIdentity = {
  uid: 'fixture-owner',
  email: 'viewer@example.test',
  emailVerified: true,
};
const input = { mimeType: 'image/png', fileSizeBytes: 24 };

function fixture() {
  const profile = {
    id: 'profile-a',
    publicProfileId: 'public-a',
    name: 'Viewer',
    avatarKey: null as string | null,
    bio: 'About',
  };
  const uploads = new Map<
    string,
    {
      id: string;
      profileId: string;
      storageKey: string;
      mimeType: string;
      fileSizeBytes: number;
      expiresAt: Date;
      completedAt: Date | null;
    }
  >();
  const png = new Uint8Array(24);
  png.set([137, 80, 78, 71, 13, 10, 26, 10]);
  const view = new DataView(png.buffer);
  view.setUint32(16, 512);
  view.setUint32(20, 512);
  const profiles = {
    get: vi.fn(async (actor: FirebaseIdentity) => {
      if (!actor.emailVerified) throw { status: 403 };
      return actor.uid === identity.uid
        ? { ...profile }
        : { ...profile, id: 'profile-b' };
    }),
  };
  const storage = {
    createUploadAuthorization: vi.fn(async () => ({
      uploadUrl: 'https://storage.example.test/upload',
      requiredHeaders: { 'content-type': 'image/png' },
    })),
    inspect: vi.fn(async () => ({
      bytes: png,
      contentType: 'image/png',
      fileSizeBytes: 24,
      etag: 'fixture-etag',
    })),
    copyVerifiedImage: vi.fn(async () => {}),
    publicReference: (key: string) => `https://cdn.example.test/${key}?v=1`,
  };
  const db = {
    profileAvatarUpload: {
      create: vi.fn(
        async ({
          data,
        }: {
          data: Omit<
            NonNullable<ReturnType<typeof uploads.get>>,
            'completedAt'
          >;
        }) => {
          uploads.set(data.id, { ...data, completedAt: null });
        },
      ),
      findFirst: vi.fn(
        async ({ where }: { where: { id: string; profileId: string } }) => {
          const row = uploads.get(where.id);
          return row?.profileId === where.profileId ? { ...row } : null;
        },
      ),
      updateMany: vi.fn(
        async ({
          where,
          data,
        }: {
          where: { id?: string; profileId: string };
          data: { completedAt: Date };
        }) => {
          let count = 0;
          for (const row of uploads.values()) {
            if (
              (!where.id || row.id === where.id) &&
              row.profileId === where.profileId &&
              !row.completedAt
            ) {
              row.completedAt = data.completedAt;
              count++;
            }
          }
          return { count };
        },
      ),
    },
    viewingProfile: {
      update: vi.fn(
        async ({ data }: { data: { avatarKey: string | null } }) => {
          profile.avatarKey = data.avatarKey;
          return profile;
        },
      ),
    },
  };
  const prisma = {
    ...db,
    $transaction: async (action: (tx: typeof db) => unknown) => action(db),
  };
  const service = new ProfileAvatarService(
    prisma as unknown as PrismaService,
    profiles as unknown as ProfileService,
    storage as unknown as S3ArtworkStorage,
  );
  return { service, storage, profiles, profile, uploads, db, png };
}

describe('owner-scoped profile avatars', () => {
  it('resolves the owner server-side and returns only the upload contract', async () => {
    const f = fixture();
    const result = await f.service.create(identity, input);
    expect(Object.keys(result).sort()).toEqual([
      'expiresAt',
      'requiredHeaders',
      'uploadId',
      'uploadUrl',
    ]);
    const row = f.uploads.get(result.uploadId)!;
    expect(row.profileId).toBe('profile-a');
    expect(row.storageKey).toMatch(
      /^profile-avatars\/pending\/[a-f0-9-]{36}\.png$/,
    );
    expect(row.storageKey).not.toContain(identity.uid);
    expect(result.requiredHeaders).toEqual({ 'content-type': 'image/png' });
  });

  it('rejects unverified users before storage authorization', async () => {
    const f = fixture();
    await expect(
      f.service.create({ ...identity, emailVerified: false }, input),
    ).rejects.toMatchObject({ status: 403 });
    expect(f.storage.createUploadAuthorization).not.toHaveBeenCalled();
  });

  it.each(['image/svg+xml', 'image/heic', 'application/octet-stream'])(
    'rejects %s',
    async (mimeType) => {
      const f = fixture();
      await expect(
        f.service.create(identity, { ...input, mimeType }),
      ).rejects.toMatchObject({ status: 400 });
      expect(f.storage.createUploadAuthorization).not.toHaveBeenCalled();
    },
  );

  it.each([0, -1, 2097153, 1.5])(
    'rejects invalid declared size %s',
    async (fileSizeBytes) => {
      await expect(
        fixture().service.create(identity, { ...input, fileSizeBytes }),
      ).rejects.toMatchObject({ status: 400 });
    },
  );

  it('another account cannot inspect, complete or overwrite the upload', async () => {
    const f = fixture();
    const session = await f.service.create(identity, input);
    await expect(
      f.service.complete(
        { ...identity, uid: 'fixture-other' },
        session.uploadId,
      ),
    ).rejects.toMatchObject({ status: 404 });
    expect(f.storage.inspect).not.toHaveBeenCalled();
    expect(f.db.viewingProfile.update).not.toHaveBeenCalled();
  });

  it('finalizes inspected bytes to a different immutable reference and is replay safe', async () => {
    const f = fixture();
    const session = await f.service.create(identity, input);
    const updated = await f.service.complete(identity, session.uploadId);
    expect(updated.avatarKey).toMatch(
      /^https:\/\/cdn.example.test\/profile-avatars\/[a-f0-9-]{36}\.png\?v=1$/,
    );
    expect(f.storage.copyVerifiedImage).toHaveBeenCalledWith(
      f.uploads.get(session.uploadId)!.storageKey,
      expect.not.stringContaining('/pending/'),
      'fixture-etag',
    );
    await f.service.complete(identity, session.uploadId);
    expect(f.db.viewingProfile.update).toHaveBeenCalledTimes(1);
    const second = await f.service.create(identity, input);
    const replaced = await f.service.complete(identity, second.uploadId);
    expect(replaced.avatarKey).not.toBe(updated.avatarKey);
    expect(replaced).toMatchObject({ name: 'Viewer', bio: 'About' });
  });

  it('rejects expiry and unknown uploads', async () => {
    const f = fixture();
    const session = await f.service.create(identity, input);
    f.uploads.get(session.uploadId)!.expiresAt = new Date(0);
    await expect(
      f.service.complete(identity, session.uploadId),
    ).rejects.toMatchObject({ status: 404 });
    await expect(f.service.complete(identity, 'missing')).rejects.toMatchObject(
      { status: 404 },
    );
    expect(f.storage.inspect).not.toHaveBeenCalled();
  });

  it.each(['type', 'size', 'dimensions', 'signature', 'etag'])(
    'rejects mismatched %s without updating the profile',
    async (kind) => {
      const f = fixture();
      const session = await f.service.create(identity, input);
      const object = await f.storage.inspect();
      if (kind === 'type') object.contentType = 'image/jpeg';
      if (kind === 'size') object.fileSizeBytes = 25;
      if (kind === 'dimensions')
        new DataView(object.bytes.buffer).setUint32(16, 2048);
      if (kind === 'signature') object.bytes.fill(0);
      if (kind === 'etag') object.etag = '';
      f.storage.inspect.mockResolvedValue(object);
      await expect(
        f.service.complete(identity, session.uploadId),
      ).rejects.toMatchObject({ status: 422 });
      expect(f.db.viewingProfile.update).not.toHaveBeenCalled();
    },
  );

  it('storage failure preserves the existing avatar and emits only a safe error', async () => {
    const f = fixture();
    f.profile.avatarKey = 'existing';
    f.storage.createUploadAuthorization.mockRejectedValue(
      new Error('private provider failure'),
    );
    await expect(f.service.create(identity, input)).rejects.toMatchObject({
      status: 503,
    });
    expect(f.profile.avatarKey).toBe('existing');
    expect(f.uploads.size).toBe(0);
  });

  it('removal clears only the owner reference and invalidates pending uploads without deleting bytes', async () => {
    const f = fixture();
    f.profile.avatarKey = 'existing';
    const session = await f.service.create(identity, input);
    expect((await f.service.remove(identity)).avatarKey).toBeNull();
    await f.service.complete(identity, session.uploadId);
    expect(f.storage.copyVerifiedImage).not.toHaveBeenCalled();
    expect(f.db.viewingProfile.update).toHaveBeenCalledWith(
      expect.objectContaining({
        where: {
          id: 'profile-a',
          user: { firebaseUid: identity.uid, status: 'ACTIVE' },
        },
      }),
    );
  });

  it('controllers require authentication, no-store and bounded throttles', () => {
    expect(
      Reflect.getMetadata('__guards__', ProfileAvatarController),
    ).toContain(AccessTokenGuard);
    expect(
      Reflect.getMetadata('__interceptors__', ProfileAvatarController),
    ).toContain(NoStoreInterceptor);
    expect(
      Reflect.getMetadata(
        'THROTTLER:LIMITdefault',
        ProfileAvatarController.prototype.create,
      ),
    ).toBe(6);
  });

  it('rejects spoofed profile or storage fields and arbitrary avatar references', async () => {
    const dto = Object.assign(new AvatarUploadDto(), input, {
      profileId: 'other',
      storageKey: 'other',
    });
    expect(
      (await validate(dto, { whitelist: true, forbidNonWhitelisted: true }))
        .length,
    ).toBe(2);
    const patch = Object.assign(new UpdateViewingProfileDto(), {
      avatarKey: 'https://untrusted.example.test/avatar',
    });
    expect(
      (await validate(patch, { whitelist: true, forbidNonWhitelisted: true }))
        .length,
    ).toBe(1);
  });
});
