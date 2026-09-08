import { randomUUID } from 'node:crypto';

import { Inject, Injectable } from '@nestjs/common';

import type { StoredArtworkObject } from '../admin/domain/artwork-storage.port.js';
import { S3ArtworkStorage } from '../admin/infrastructure/s3-artwork.storage.js';
import { inspectImage } from '../admin/domain/image-inspection.js';
import type { FirebaseIdentity } from '../auth/domain/auth.models.js';
import { ApiHttpException } from '../common/http/api-http.exception.js';
import { PrismaService } from '../prisma/prisma.service.js';
import { ProfileBlockService } from '../profile-blocks/profile-block.service.js';
import { MESSAGE_STORE, type MessageStore } from './message.models.js';

export const PRIVATE_MESSAGE_IMAGE_MAX_BYTES = 4 * 1024 * 1024;
export const PRIVATE_MESSAGE_IMAGE_MAX_EDGE = 2048;
const uploadTtlMs = 10 * 60 * 1000;
const uuid =
  /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;

@Injectable()
export class MessageImageService {
  constructor(
    @Inject(MESSAGE_STORE) private readonly messages: MessageStore,
    private readonly profileBlocks: ProfileBlockService,
    private readonly prisma: PrismaService,
    private readonly storage: S3ArtworkStorage,
  ) {}

  async create(
    identity: FirebaseIdentity,
    input: {
      recipientPublicProfileId: string;
      mimeType: string;
      fileSizeBytes: number;
    },
  ) {
    const { viewer, recipient } = await this.pair(
      identity,
      input.recipientPublicProfileId,
    );
    if (input.mimeType !== 'image/png') this.invalidType();
    if (
      !Number.isSafeInteger(input.fileSizeBytes) ||
      input.fileSizeBytes < 1 ||
      input.fileSizeBytes > PRIVATE_MESSAGE_IMAGE_MAX_BYTES
    ) {
      this.invalidSize();
    }
    if (!(await this.profileBlocks.canProfilesMessage(viewer.id, recipient.id))) {
      this.unavailable();
    }
    const uploadId = randomUUID();
    const temporaryStorageKey =
      `social/messages/images/pending/${randomUUID()}.png`;
    const expiresAt = new Date(Date.now() + uploadTtlMs);
    let authorization;
    try {
      authorization = await this.storage.createUploadAuthorization({
        storageKey: temporaryStorageKey,
        mimeType: 'image/png',
        fileSizeBytes: input.fileSizeBytes,
        expiresAt,
        enforceContentLength: true,
      });
    } catch {
      throw new ApiHttpException(
        'MESSAGE_IMAGE_STORAGE_UNAVAILABLE',
        'Photo uploads are temporarily unavailable. Try again.',
        503,
      );
    }
    await this.prisma.privateMessageImageUpload.create({
      data: {
        id: uploadId,
        senderProfileId: viewer.id,
        recipientProfileId: recipient.id,
        temporaryStorageKey,
        mimeType: 'image/png',
        fileSizeBytes: input.fileSizeBytes,
        expiresAt,
      },
    });
    return {
      uploadId,
      uploadUrl: authorization.uploadUrl,
      requiredHeaders: authorization.requiredHeaders,
      expiresAt,
    };
  }

  async complete(identity: FirebaseIdentity, uploadId: string) {
    const viewer = await this.viewer(identity);
    if (!uuid.test(uploadId)) this.invalidUpload();
    const upload = await this.prisma.privateMessageImageUpload.findFirst({
      where: { id: uploadId, senderProfileId: viewer.id },
    });
    if (!upload || upload.cancelledAt || upload.usedAt) this.invalidUpload();
    if (
      upload.approvedAt &&
      upload.width &&
      upload.height &&
      upload.approvedRef &&
      upload.approvedStorageKey
    ) {
      return this.approved(upload.id, upload.width, upload.height);
    }
    if (upload.expiresAt.getTime() <= Date.now()) this.invalidUpload();
    if (
      !(await this.profileBlocks.canProfilesMessage(
        viewer.id,
        upload.recipientProfileId,
      ))
    ) {
      this.unavailable();
    }
    let object: StoredArtworkObject;
    try {
      object = await this.storage.inspect(upload.temporaryStorageKey);
    } catch {
      throw new ApiHttpException(
        'MESSAGE_IMAGE_UPLOAD_NOT_FOUND',
        'The photo upload could not be verified. Upload it again.',
        422,
      );
    }
    const image = inspectImage(object.bytes);
    if (
      !image ||
      !object.etag ||
      image.mimeType !== 'image/png' ||
      upload.mimeType !== 'image/png' ||
      object.contentType !== 'image/png' ||
      object.fileSizeBytes !== upload.fileSizeBytes ||
      object.fileSizeBytes > PRIVATE_MESSAGE_IMAGE_MAX_BYTES ||
      image.width > PRIVATE_MESSAGE_IMAGE_MAX_EDGE ||
      image.height > PRIVATE_MESSAGE_IMAGE_MAX_EDGE
    ) {
      throw new ApiHttpException(
        'INVALID_MESSAGE_IMAGE',
        'Use a valid PNG photo up to 2048 pixels and 4 MB.',
        422,
      );
    }
    const approvedStorageKey =
      `social/messages/images/${randomUUID()}.png`;
    try {
      await this.storage.copyVerifiedImage(
        upload.temporaryStorageKey,
        approvedStorageKey,
        object.etag,
      );
    } catch {
      throw new ApiHttpException(
        'MESSAGE_IMAGE_STORAGE_UNAVAILABLE',
        'The photo could not be prepared. Try again.',
        503,
      );
    }
    const approvedRef = this.storage.publicReference(approvedStorageKey, 1);
    this.validateDeliveryReference(approvedRef);
    const now = new Date();
    const claimed = await this.prisma.privateMessageImageUpload.updateMany({
      where: {
        id: upload.id,
        senderProfileId: viewer.id,
        approvedAt: null,
        cancelledAt: null,
        usedAt: null,
        expiresAt: { gt: now },
      },
      data: {
        approvedStorageKey,
        approvedRef,
        width: image.width,
        height: image.height,
        approvedAt: now,
      },
    });
    if (claimed.count !== 1) {
      const raced = await this.prisma.privateMessageImageUpload.findFirst({
        where: { id: upload.id, senderProfileId: viewer.id },
      });
      if (raced?.approvedAt && raced.width && raced.height) {
        return this.approved(raced.id, raced.width, raced.height);
      }
      this.invalidUpload();
    }
    return this.approved(upload.id, image.width, image.height);
  }

  async cancel(identity: FirebaseIdentity, uploadId: string) {
    const viewer = await this.viewer(identity);
    if (!uuid.test(uploadId)) this.invalidUpload();
    const result = await this.prisma.privateMessageImageUpload.updateMany({
      where: {
        id: uploadId,
        senderProfileId: viewer.id,
        usedAt: null,
        cancelledAt: null,
      },
      data: { cancelledAt: new Date() },
    });
    if (result.count === 0) {
      const existing = await this.prisma.privateMessageImageUpload.findFirst({
        where: { id: uploadId, senderProfileId: viewer.id },
        select: { cancelledAt: true, usedAt: true },
      });
      if (!existing || existing.usedAt) this.invalidUpload();
    }
    return { cancelled: true };
  }

  private async pair(identity: FirebaseIdentity, publicProfileId: string) {
    const viewer = await this.viewer(identity);
    if (!uuid.test(publicProfileId)) this.profileUnavailable();
    const recipient = await this.messages.publicProfile(publicProfileId);
    if (!recipient || recipient.id === viewer.id) this.profileUnavailable();
    return { viewer, recipient };
  }

  private async viewer(identity: FirebaseIdentity) {
    if (!identity.emailVerified) this.forbidden();
    const viewer = await this.messages.viewer(identity.uid);
    if (!viewer) this.forbidden();
    return viewer;
  }

  private approved(uploadId: string, width: number, height: number) {
    return { uploadId, width, height, mimeType: 'image/png' as const };
  }

  private validateDeliveryReference(value: string) {
    const url = URL.canParse(value) ? new URL(value) : null;
    if (
      !url ||
      url.protocol !== 'https:' ||
      url.username ||
      url.password ||
      url.searchParams.size > 1 ||
      (url.search && !url.searchParams.has('v')) ||
      value.length > 2048
    ) {
      throw new ApiHttpException(
        'MESSAGE_IMAGE_STORAGE_UNAVAILABLE',
        'Photo uploads are temporarily unavailable.',
        503,
      );
    }
  }

  private invalidType(): never {
    throw new ApiHttpException(
      'INVALID_MESSAGE_IMAGE_TYPE',
      'Send a processed PNG photo.',
      400,
    );
  }

  private invalidSize(): never {
    throw new ApiHttpException(
      'INVALID_MESSAGE_IMAGE_SIZE',
      'Send a processed photo no larger than 4 MB.',
      400,
    );
  }

  private invalidUpload(): never {
    throw new ApiHttpException(
      'MESSAGE_IMAGE_UPLOAD_UNAVAILABLE',
      'This photo upload is unavailable. Choose the photo again.',
      404,
    );
  }

  private unavailable(): never {
    throw new ApiHttpException(
      'MESSAGING_UNAVAILABLE',
      'Messaging is unavailable for this profile.',
      403,
    );
  }

  private profileUnavailable(): never {
    throw new ApiHttpException(
      'PROFILE_NOT_AVAILABLE',
      'This profile is unavailable.',
      404,
    );
  }

  private forbidden(): never {
    throw new ApiHttpException('FORBIDDEN', 'Access is forbidden.', 403);
  }
}
