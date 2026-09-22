import { Inject, Injectable } from '@nestjs/common';
import {
  CopyObjectCommand,
  DeleteObjectsCommand,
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
import type {
  CaptionMimeType,
  CaptionStorage,
} from '../domain/caption-storage.port.js';

const inspectionBytes = 128 * 1024;

@Injectable()
export class S3ArtworkStorage implements ArtworkStorage, CaptionStorage {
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
    enforceContentLength?: boolean;
    storageKey: string;
    mimeType: ArtworkMimeType | CaptionMimeType;
    fileSizeBytes: number;
    expiresAt: Date;
  }): Promise<ArtworkUploadAuthorization> {
    const client = this.configuredClient();
    const command = new PutObjectCommand({
      Bucket: this.config.artworkStorage.bucket,
      Key: input.storageKey,
      ContentType: input.mimeType,
      ...(input.enforceContentLength
        ? { ContentLength: input.fileSizeBytes }
        : {}),
    });
    const expiresIn = Math.max(
      1,
      Math.floor((input.expiresAt.getTime() - Date.now()) / 1000),
    );
    const uploadUrl = await getSignedUrl(client, command, {
      expiresIn,
      ...(input.enforceContentLength
        ? { signableHeaders: new Set(['content-type', 'content-length']) }
        : {}),
    });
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
          IfMatch: head.ETag,
        }),
      );
      const bytes = object.Body
        ? await object.Body.transformToByteArray()
        : new Uint8Array();
      return {
        etag: head.ETag,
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

  async createReadAuthorization(
    storageKey: string,
    expiresAt: Date,
  ): Promise<string> {
    const expiresIn = Math.max(
      1,
      Math.floor((expiresAt.getTime() - Date.now()) / 1000),
    );
    return getSignedUrl(
      this.configuredClient(),
      new GetObjectCommand({
        Bucket: this.config.artworkStorage.bucket,
        Key: storageKey,
      }),
      { expiresIn },
    );
  }

  publicReference(storageKey: string, version: number): string {
    const base = this.config.artworkStorage.publicBaseUrl.replace(/\/$/, '');
    const encodedPath = storageKey
      .split('/')
      .map((segment) => encodeURIComponent(segment))
      .join('/');
    return `${base}/${encodedPath}?v=${version}`;
  }

  async copyVerifiedImage(
    source: string,
    destination: string,
    etag: string,
  ): Promise<void> {
    try {
      await this.configuredClient().send(
        new CopyObjectCommand({
          Bucket: this.config.artworkStorage.bucket,
          Key: destination,
          CopySource: `${this.config.artworkStorage.bucket}/${source.split('/').map(encodeURIComponent).join('/')}`,
          CopySourceIfMatch: etag,
          MetadataDirective: 'COPY',
        }),
      );
    } catch {
      throw new ApiHttpException(
        'AVATAR_VERIFICATION_FAILED',
        'The photo could not be confirmed. Try uploading it again.',
        422,
      );
    }
  }

  async deleteOwnedObjects(storageKeys: readonly string[]): Promise<void> {
    const keys = [...new Set(storageKeys)].filter(Boolean);
    if (keys.length === 0) return;
    if (
      keys.some(
        (key) =>
          !key.startsWith('profile-avatars/') &&
          !key.startsWith('social/messages/images/'),
      )
    ) {
      throw new ApiHttpException(
        'ACCOUNT_MEDIA_CLEANUP_FAILED',
        'Account media could not be removed safely. Try again.',
        503,
      );
    }
    try {
      const client = this.configuredClient();
      for (let offset = 0; offset < keys.length; offset += 1000) {
        const response = await client.send(
          new DeleteObjectsCommand({
            Bucket: this.config.artworkStorage.bucket,
            Delete: {
              Quiet: true,
              Objects: keys
                .slice(offset, offset + 1000)
                .map((Key) => ({ Key })),
            },
          }),
        );
        if (response.Errors?.length) {
          throw new Error('Object storage rejected one or more deletions');
        }
      }
    } catch (error) {
      if (error instanceof ApiHttpException) throw error;
      throw new ApiHttpException(
        'ACCOUNT_MEDIA_CLEANUP_FAILED',
        'Account media could not be removed. Try again.',
        503,
      );
    }
  }

  storageKeyFromPublicReference(reference: string | null): string | null {
    if (!reference || !this.config.artworkStorage.enabled) return null;
    const base = this.config.artworkStorage.publicBaseUrl.replace(/\/$/, '');
    if (!reference.startsWith(`${base}/`)) return null;
    try {
      const url = new URL(reference);
      const baseUrl = new URL(`${base}/`);
      if (url.origin !== baseUrl.origin || !url.pathname.startsWith(baseUrl.pathname)) {
        return null;
      }
      const key = url.pathname
        .slice(baseUrl.pathname.length)
        .split('/')
        .map(decodeURIComponent)
        .join('/');
      return key.startsWith('profile-avatars/') ? key : null;
    } catch {
      return null;
    }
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
