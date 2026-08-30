import { Inject, Injectable } from '@nestjs/common';
import {
  GetObjectCommand,
  HeadObjectCommand,
  PutObjectCommand,
  S3Client,
} from '@aws-sdk/client-s3';
import { getSignedUrl } from '@aws-sdk/s3-request-presigner';

import { ApiHttpException } from '../../common/http/api-http.exception.js';
import { APP_CONFIG, type AppConfig } from '../../config/app-config.js';
import type {
  ArtworkMimeType,
  ArtworkStorage,
  ArtworkUploadAuthorization,
  StoredArtworkObject,
} from '../domain/artwork-storage.port.js';

const inspectionBytes = 128 * 1024;

@Injectable()
export class S3ArtworkStorage implements ArtworkStorage {
  private readonly client: S3Client | null;

  constructor(@Inject(APP_CONFIG) private readonly config: AppConfig) {
    const storage = config.artworkStorage;
    this.client = storage.enabled
      ? new S3Client({
          endpoint: storage.endpoint,
          region: storage.region,
          forcePathStyle: storage.forcePathStyle,
          // The browser supplies the body after this URL is signed. Avoid the
          // SDK's optional empty-body CRC32 query parameters for that upload.
          requestChecksumCalculation: 'WHEN_REQUIRED',
          credentials: {
            accessKeyId: storage.accessKeyId,
            secretAccessKey: storage.secretAccessKey,
          },
        })
      : null;
  }

  async createUploadAuthorization(input: {
    storageKey: string;
    mimeType: ArtworkMimeType;
    fileSizeBytes: number;
    expiresAt: Date;
  }): Promise<ArtworkUploadAuthorization> {
    const client = this.configuredClient();
    const command = new PutObjectCommand({
      Bucket: this.config.artworkStorage.bucket,
      Key: input.storageKey,
      ContentType: input.mimeType,
    });
    const expiresIn = Math.max(
      1,
      Math.floor((input.expiresAt.getTime() - Date.now()) / 1000),
    );
    const uploadUrl = await getSignedUrl(client, command, { expiresIn });
    return {
      storageKey: input.storageKey,
      uploadUrl,
      expiresAt: input.expiresAt,
      requiredHeaders: {
        'content-type': input.mimeType,
      },
    };
  }

  async inspect(storageKey: string): Promise<StoredArtworkObject> {
    const client = this.configuredClient();
    try {
      const head = await client.send(
        new HeadObjectCommand({
          Bucket: this.config.artworkStorage.bucket,
          Key: storageKey,
        }),
      );
      const contentLength = Number(head.ContentLength ?? -1);
      const contentType = head.ContentType ?? '';
      const object = await client.send(
        new GetObjectCommand({
          Bucket: this.config.artworkStorage.bucket,
          Key: storageKey,
          Range: `bytes=0-${inspectionBytes - 1}`,
        }),
      );
      const bytes = object.Body
        ? await object.Body.transformToByteArray()
        : new Uint8Array();
      return {
        storageKey,
        contentType,
        fileSizeBytes: contentLength,
        bytes,
      };
    } catch {
      throw new ApiHttpException(
        'ARTWORK_UPLOAD_NOT_FOUND',
        'The artwork upload could not be verified. Upload it again and retry.',
        422,
      );
    }
  }

  publicReference(storageKey: string, version: number): string {
    const base = this.config.artworkStorage.publicBaseUrl.replace(/\/$/, '');
    const encodedPath = storageKey
      .split('/')
      .map((segment) => encodeURIComponent(segment))
      .join('/');
    return `${base}/${encodedPath}?v=${version}`;
  }

  private configuredClient(): S3Client {
    if (!this.client) {
      throw new ApiHttpException(
        'ARTWORK_STORAGE_UNAVAILABLE',
        'Custom artwork storage is not configured yet.',
        503,
      );
    }
    return this.client;
  }
}
