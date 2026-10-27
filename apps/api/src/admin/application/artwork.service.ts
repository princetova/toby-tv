import { randomUUID } from 'node:crypto';

import { Inject, Injectable } from '@nestjs/common';

import { ApiHttpException } from '../../common/http/api-http.exception.js';
import { APP_CONFIG, type AppConfig } from '../../config/app-config.js';
import { Prisma, type CatalogueArtworkType } from '../../generated/prisma/client.js';
import { PrismaService } from '../../prisma/prisma.service.js';
import {
  ARTWORK_STORAGE,
  type ArtworkMimeType,
  type ArtworkStorage,
} from '../domain/artwork-storage.port.js';
import { hasAdminCapability, type AdminIdentity } from '../domain/admin.models.js';
import { inspectImage } from '../domain/image-inspection.js';

const supportedMimeTypes = new Set<ArtworkMimeType>([
  'image/jpeg',
  'image/png',
  'image/webp',
]);

@Injectable()
export class ArtworkService {
  constructor(
    private readonly prisma: PrismaService,
    @Inject(ARTWORK_STORAGE) private readonly storage: ArtworkStorage,
    @Inject(APP_CONFIG) private readonly config: AppConfig,
  ) {}

  async createUploadSession(
    actor: AdminIdentity,
    titleId: string,
    type: CatalogueArtworkType,
    input: { mimeType: string; fileSizeBytes: number },
  ) {
    this.require(actor);
    const mimeType = this.mimeType(input.mimeType);
    this.validateSize(input.fileSizeBytes);
    await this.assertTitle(titleId);
    const uploadId = randomUUID();
    const extension = extensionFor(mimeType);
    const storageKey = `catalogue/${titleId}/${type.toLowerCase()}/${uploadId}.${extension}`;
    const expiresAt = new Date(
      Date.now() + this.config.artworkStorage.uploadTokenTtlSeconds * 1000,
    );
    const authorization = await this.storage.createUploadAuthorization({
      storageKey,
      mimeType,
      fileSizeBytes: input.fileSizeBytes,
      expiresAt,
    });
    await this.prisma.$transaction(async (tx) => {
      await this.lock(tx, titleId, type);
      const invalidatedAt = new Date();
      await tx.catalogueArtworkUpload.updateMany({
        where: {
          titleId,
          type,
          completedAt: null,
          invalidatedAt: null,
        },
        data: { invalidatedAt },
      });
      await tx.catalogueArtworkUpload.create({
        data: {
          id: uploadId,
          titleId,
          type,
          storageKey,
          mimeType,
          fileSizeBytes: input.fileSizeBytes,
          expiresAt,
          createdById: actor.id,
        },
      });
    });
    return authorization;
  }

  async completeUpload(
    actor: AdminIdentity,
    titleId: string,
    type: CatalogueArtworkType,
    storageKey: string,
  ) {
    this.require(actor);
    await this.assertTitle(titleId);
    this.validateStorageKey(titleId, type, storageKey);
    const session = await this.prisma.catalogueArtworkUpload.findUnique({
      where: { storageKey },
      select: uploadSelect,
    });
    this.assertUsableSession(session, titleId, type);
    const object = await this.storage.inspect(storageKey);
    this.validateSize(object.fileSizeBytes);
    const inspected = inspectImage(object.bytes);
    if (
      !inspected ||
      inspected.mimeType !== object.contentType ||
      object.contentType !== session.mimeType ||
      object.fileSizeBytes !== session.fileSizeBytes
    ) {
      throw new ApiHttpException(
        'INVALID_ARTWORK_FILE',
        'The uploaded file is not a valid supported image.',
        422,
      );
    }

    return this.prisma.$transaction(async (tx) => {
      await this.lock(tx, titleId, type);
      const claimed = await tx.catalogueArtworkUpload.findUnique({
        where: { storageKey },
        select: uploadSelect,
      });
      this.assertUsableSession(claimed, titleId, type, { allowCompleted: true });
      const current = await tx.catalogueArtwork.findUnique({
        where: { titleId_type: { titleId, type } },
        select: { ...artworkSelect, storageKey: true },
      });
      if (claimed.completedAt) {
        if (current?.storageKey === storageKey) {
          return this.safeArtwork(current);
        }
        throw this.supersededUpload();
      }
      const version = (current?.version ?? 0) + 1;
      const publicRef = this.storage.publicReference(storageKey, version);
      const artwork = await tx.catalogueArtwork.upsert({
        where: { titleId_type: { titleId, type } },
        create: {
          titleId,
          type,
          storageKey,
          publicRef,
          mimeType: inspected.mimeType,
          width: inspected.width,
          height: inspected.height,
          fileSizeBytes: object.fileSizeBytes,
          version,
          uploadedById: actor.id,
        },
        update: {
          storageKey,
          publicRef,
          mimeType: inspected.mimeType,
          width: inspected.width,
          height: inspected.height,
          fileSizeBytes: object.fileSizeBytes,
          version,
          uploadedById: actor.id,
          uploadedAt: new Date(),
        },
        select: artworkSelect,
      });
      await this.audit(
        tx,
        actor,
        titleId,
        `CATALOGUE_${type}_${current ? 'REPLACED' : 'UPLOADED'}`,
        { type, width: inspected.width, height: inspected.height, version },
      );
      await tx.catalogueArtworkUpload.update({
        where: { id: claimed.id },
        data: { completedAt: new Date() },
      });
      await tx.catalogueArtworkUpload.updateMany({
        where: {
          titleId,
          type,
          id: { not: claimed.id },
          completedAt: null,
          invalidatedAt: null,
        },
        data: { invalidatedAt: new Date() },
      });
      return artwork;
    });
  }

  async remove(
    actor: AdminIdentity,
    titleId: string,
    type: CatalogueArtworkType,
  ) {
    this.require(actor);
    await this.assertTitle(titleId);
    return this.prisma.$transaction(async (tx) => {
      await this.lock(tx, titleId, type);
      await tx.catalogueArtworkUpload.updateMany({
        where: {
          titleId,
          type,
          completedAt: null,
          invalidatedAt: null,
        },
        data: { invalidatedAt: new Date() },
      });
      const existing = await tx.catalogueArtwork.findUnique({
        where: { titleId_type: { titleId, type } },
        select: { id: true, version: true },
      });
      if (!existing) {
        return { removed: false };
      }
      await tx.catalogueArtwork.delete({ where: { id: existing.id } });
      await this.audit(tx, actor, titleId, `CATALOGUE_${type}_REMOVED`, {
        type,
        previousVersion: existing.version,
        remoteObjectRetained: true,
      });
      return { removed: true };
    });
  }

  private require(actor: AdminIdentity): void {
    if (!hasAdminCapability(actor.role, 'MANAGE_ARTWORK')) {
      throw new ApiHttpException(
        'FORBIDDEN',
        'You do not have permission to perform this action.',
        403,
      );
    }
  }

  private mimeType(value: string): ArtworkMimeType {
    if (!supportedMimeTypes.has(value as ArtworkMimeType)) {
      throw new ApiHttpException(
        'UNSUPPORTED_ARTWORK_TYPE',
        'Use a JPEG, PNG, or WebP image.',
        400,
      );
    }
    return value as ArtworkMimeType;
  }

  private validateSize(value: number): void {
    if (
      !Number.isSafeInteger(value) ||
      value <= 0 ||
      value > this.config.artworkStorage.maxFileSizeBytes
    ) {
      throw new ApiHttpException(
        'ARTWORK_FILE_TOO_LARGE',
        'The image exceeds the supported upload size.',
        413,
      );
    }
  }

  private validateStorageKey(
    titleId: string,
    type: CatalogueArtworkType,
    storageKey: string,
  ): void {
    const prefix = `catalogue/${titleId}/${type.toLowerCase()}/`;
    if (!storageKey.startsWith(prefix) || storageKey.includes('..')) {
      throw new ApiHttpException(
        'INVALID_ARTWORK_REFERENCE',
        'The artwork upload reference is invalid.',
        400,
      );
    }
  }

  private async assertTitle(titleId: string): Promise<void> {
    const title = await this.prisma.catalogueTitle.findUnique({
      where: { id: titleId },
      select: { id: true },
    });
    if (!title) {
      throw new ApiHttpException(
        'NOT_FOUND',
        'The requested resource was not found.',
        404,
      );
    }
  }

  private assertUsableSession(
    session: {
      id: string;
      titleId: string;
      type: CatalogueArtworkType;
      mimeType: string;
      fileSizeBytes: number;
      expiresAt: Date;
      completedAt: Date | null;
      invalidatedAt: Date | null;
    } | null,
    titleId: string,
    type: CatalogueArtworkType,
    options: { allowCompleted?: boolean } = {},
  ): asserts session is NonNullable<typeof session> {
    if (!session || session.titleId !== titleId || session.type !== type) {
      throw new ApiHttpException(
        'INVALID_ARTWORK_REFERENCE',
        'The artwork upload reference is invalid.',
        400,
      );
    }
    if (session.invalidatedAt) throw this.supersededUpload();
    if (session.completedAt && !options.allowCompleted) {
      return;
    }
    if (!session.completedAt && session.expiresAt.getTime() <= Date.now()) {
      throw new ApiHttpException(
        'ARTWORK_UPLOAD_EXPIRED',
        'The artwork upload expired. Choose the image and try again.',
        409,
      );
    }
  }

  private supersededUpload(): ApiHttpException {
    return new ApiHttpException(
      'ARTWORK_UPLOAD_SUPERSEDED',
      'A newer artwork upload has replaced this one.',
      409,
    );
  }

  private lock(
    tx: Prisma.TransactionClient,
    titleId: string,
    type: CatalogueArtworkType,
  ) {
    return tx.$executeRaw(
      Prisma.sql`SELECT pg_advisory_xact_lock(hashtextextended(${`artwork:${titleId}:${type}`}, 0))`,
    );
  }

  private safeArtwork(
    artwork: Prisma.CatalogueArtworkGetPayload<{
      select: typeof artworkSelect;
    }> & { storageKey: string },
  ) {
    const { storageKey: _, ...safe } = artwork;
    return safe;
  }

  private audit(
    tx: Prisma.TransactionClient,
    actor: AdminIdentity,
    titleId: string,
    action: string,
    details: Prisma.InputJsonObject,
  ) {
    return tx.adminAuditEvent.create({
      data: {
        actorAdminId: actor.id,
        action,
        entityType: 'CATALOGUE_TITLE',
        entityId: titleId,
        details,
      },
    });
  }
}

const artworkSelect = {
  id: true,
  type: true,
  publicRef: true,
  mimeType: true,
  width: true,
  height: true,
  fileSizeBytes: true,
  version: true,
  uploadedAt: true,
} satisfies Prisma.CatalogueArtworkSelect;

const uploadSelect = {
  id: true,
  titleId: true,
  type: true,
  mimeType: true,
  fileSizeBytes: true,
  expiresAt: true,
  completedAt: true,
  invalidatedAt: true,
} satisfies Prisma.CatalogueArtworkUploadSelect;

function extensionFor(mimeType: ArtworkMimeType): string {
  if (mimeType === 'image/jpeg') return 'jpg';
  return mimeType === 'image/png' ? 'png' : 'webp';
}
