import { randomUUID } from 'node:crypto';
import { Injectable } from '@nestjs/common';
import type { FirebaseIdentity } from '../../auth/domain/auth.models.js';
import { ApiHttpException } from '../../common/http/api-http.exception.js';
import type { ArtworkMimeType } from '../../admin/domain/artwork-storage.port.js';
import { inspectImage } from '../../admin/domain/image-inspection.js';
import { S3ArtworkStorage } from '../../admin/infrastructure/s3-artwork.storage.js';
import { PrismaService } from '../../prisma/prisma.service.js';
import { ProfileService } from './profile.service.js';

const maxBytes = 2 * 1024 * 1024;
const extensions = {
  'image/jpeg': 'jpg',
  'image/png': 'png',
  'image/webp': 'webp',
};

@Injectable()
export class ProfileAvatarService {
  constructor(
    private readonly prisma: PrismaService,
    private readonly profiles: ProfileService,
    private readonly storage: S3ArtworkStorage,
  ) {}

  async create(
    identity: FirebaseIdentity,
    input: { mimeType: string; fileSizeBytes: number },
  ) {
    const profile = await this.profiles.get(identity);
    if (!Object.hasOwn(extensions, input.mimeType)) {
      throw new ApiHttpException(
        'INVALID_AVATAR_TYPE',
        'Choose a JPEG, PNG, or WebP photo.',
        400,
      );
    }
    if (
      !Number.isSafeInteger(input.fileSizeBytes) ||
      input.fileSizeBytes < 1 ||
      input.fileSizeBytes > maxBytes
    ) {
      throw new ApiHttpException(
        'INVALID_AVATAR_SIZE',
        'Use a photo smaller than 2 MB after resizing.',
        400,
      );
    }
    const mimeType = input.mimeType as ArtworkMimeType;
    const id = randomUUID();
    const storageKey = `profile-avatars/pending/${randomUUID()}.${extensions[mimeType]}`;
    const expiresAt = new Date(Date.now() + 3 * 60 * 1000);
    let authorization;
    try {
      authorization = await this.storage.createUploadAuthorization({
        storageKey,
        mimeType,
        fileSizeBytes: input.fileSizeBytes,
        expiresAt,
        enforceContentLength: true,
      });
    } catch {
      throw new ApiHttpException(
        'AVATAR_STORAGE_UNAVAILABLE',
        'Photo uploads are temporarily unavailable. Try again.',
        503,
      );
    }
    await this.prisma.profileAvatarUpload.create({
      data: {
        id,
        profileId: profile.id,
        storageKey,
        mimeType,
        fileSizeBytes: input.fileSizeBytes,
        expiresAt,
      },
    });
    return {
      uploadId: id,
      uploadUrl: authorization.uploadUrl,
      requiredHeaders: authorization.requiredHeaders,
      expiresAt,
    };
  }

  async complete(identity: FirebaseIdentity, uploadId: string) {
    const profile = await this.profiles.get(identity);
    const upload = await this.prisma.profileAvatarUpload.findFirst({
      where: { id: uploadId, profileId: profile.id },
    });
    if (!upload) throw this.invalidUpload();
    // A repeated completion cannot roll a newer avatar back to an old reference.
    if (upload.completedAt) return profile;
    if (upload.expiresAt.getTime() <= Date.now()) throw this.invalidUpload();
    const object = await this.storage.inspect(upload.storageKey);
    const image = inspectImage(object.bytes);
    if (
      !image ||
      !object.etag ||
      image.mimeType !== upload.mimeType ||
      object.contentType !== upload.mimeType ||
      object.fileSizeBytes !== upload.fileSizeBytes ||
      object.fileSizeBytes > maxBytes ||
      image.width > 1024 ||
      image.height > 1024
    ) {
      throw new ApiHttpException(
        'INVALID_AVATAR_IMAGE',
        'Use a valid photo up to 1024 pixels and 2 MB.',
        422,
      );
    }
    const destination = `profile-avatars/${randomUUID()}.${extensions[image.mimeType]}`;
    // Copy only the inspected object version. The PUT authorization never addresses this delivery key.
    await this.storage.copyVerifiedImage(
      upload.storageKey,
      destination,
      object.etag,
    );
    const avatarKey = this.storage.publicReference(destination, 1);
    const url = new URL(avatarKey);
    if (
      url.protocol !== 'https:' ||
      url.username ||
      url.password ||
      url.searchParams.size > 1 ||
      (url.search && !url.searchParams.has('v')) ||
      avatarKey.length > 2048
    ) {
      throw new ApiHttpException(
        'AVATAR_STORAGE_UNAVAILABLE',
        'Photo uploads are temporarily unavailable.',
        503,
      );
    }
    await this.prisma.$transaction(async (tx) => {
      const claimed = await tx.profileAvatarUpload.updateMany({
        where: {
          id: uploadId,
          profileId: profile.id,
          completedAt: null,
          expiresAt: { gt: new Date() },
        },
        data: { completedAt: new Date() },
      });
      if (claimed.count !== 1) throw this.invalidUpload();
      await tx.viewingProfile.update({
        where: {
          id: profile.id,
          user: { firebaseUid: identity.uid, status: 'ACTIVE' },
        },
        data: { avatarKey },
      });
    });
    return this.profiles.get(identity);
  }

  async remove(identity: FirebaseIdentity) {
    const profile = await this.profiles.get(identity);
    await this.prisma.$transaction(async (tx) => {
      await tx.profileAvatarUpload.updateMany({
        where: { profileId: profile.id, completedAt: null },
        data: { completedAt: new Date() },
      });
      await tx.viewingProfile.update({
        where: {
          id: profile.id,
          user: { firebaseUid: identity.uid, status: 'ACTIVE' },
        },
        data: { avatarKey: null },
      });
    });
    return this.profiles.get(identity);
  }

  private invalidUpload() {
    return new ApiHttpException(
      'AVATAR_UPLOAD_UNAVAILABLE',
      'This photo upload is unavailable. Choose the photo again.',
      404,
    );
  }
}
