import { describe, expect, it, vi } from 'vitest';

import { S3ArtworkStorage } from '../src/admin/infrastructure/s3-artwork.storage.js';
import type { AppConfig } from '../src/config/app-config.js';

describe('S3 artwork upload authorization', () => {
  it('avatar signing binds size without requiring a forbidden browser header', async () => {
    const storage = new S3ArtworkStorage(config());
    const authorization = await storage.createUploadAuthorization({
      storageKey: 'profile-avatars/pending/fixture.png',
      mimeType: 'image/png',
      fileSizeBytes: 1000,
      expiresAt: new Date(Date.now() + 180000),
      enforceContentLength: true,
    });
    expect(
      new URL(authorization.uploadUrl).searchParams.get('X-Amz-SignedHeaders'),
    ).toContain('content-length');
    expect(
      new URL(authorization.uploadUrl).searchParams.get('X-Amz-SignedHeaders'),
    ).toContain('content-type');
    expect(authorization.requiredHeaders).toEqual({
      'content-type': 'image/png',
    });
  });

  it('copies the inspected ETag and sanitizes provider errors', async () => {
    const storage = new S3ArtworkStorage(config());
    const send = vi.fn().mockResolvedValue({});
    Object.assign(storage, { client: { send } });
    await storage.copyVerifiedImage(
      'profile-avatars/pending/source.png',
      'profile-avatars/final.png',
      'fixture-etag',
    );
    expect(send.mock.calls[0]![0].input).toMatchObject({
      Key: 'profile-avatars/final.png',
      CopySourceIfMatch: 'fixture-etag',
      MetadataDirective: 'COPY',
    });
    send.mockRejectedValue(new Error('private-provider-detail'));
    await expect(
      storage.copyVerifiedImage('source', 'destination', 'etag'),
    ).rejects.toMatchObject({ status: 422 });
  });
  it('requires only Content-Type as a browser upload header', async () => {
    const storage = new S3ArtworkStorage(config());

    const authorization = await storage.createUploadAuthorization({
      storageKey: 'catalogue/title/poster/artwork.png',
      mimeType: 'image/png',
      fileSizeBytes: 1024,
      expiresAt: new Date(Date.now() + 5 * 60 * 1000),
    });

    expect(authorization.requiredHeaders).toEqual({
      'content-type': 'image/png',
    });

    const signedUrl = new URL(authorization.uploadUrl);
    const queryKeys = [...signedUrl.searchParams.keys()].map((key) =>
      key.toLowerCase(),
    );
    expect(queryKeys).toContain('x-amz-content-sha256');
    expect(queryKeys).not.toContain('x-amz-checksum-crc32');
    expect(queryKeys).not.toContain('x-amz-sdk-checksum-algorithm');
    expect(authorization.requiredHeaders).not.toHaveProperty('cache-control');
    expect(authorization.requiredHeaders).not.toHaveProperty(
      'x-amz-checksum-crc32',
    );
    expect(authorization.requiredHeaders).not.toHaveProperty(
      'x-amz-sdk-checksum-algorithm',
    );
    expect(authorization.requiredHeaders).not.toHaveProperty(
      'x-amz-content-sha256',
    );
  });

  it('fails closed with a safe code when Render lacks artwork storage configuration', async () => {
    const configured = config();
    const storage = new S3ArtworkStorage({
      ...configured,
      artworkStorage: {...configured.artworkStorage, enabled: false},
    });

    await expect(
      storage.createUploadAuthorization({
        storageKey: 'catalogue/title/poster/artwork.png',
        mimeType: 'image/png',
        fileSizeBytes: 1024,
        expiresAt: new Date(Date.now() + 5 * 60 * 1000),
      }),
    ).rejects.toMatchObject({
      code: 'ARTWORK_STORAGE_UNAVAILABLE',
      status: 503,
    });
  });

  it('builds a versioned public URL with exactly one base-path separator', () => {
    const configured = config();
    const storage = new S3ArtworkStorage({
      ...configured,
      artworkStorage: {
        ...configured.artworkStorage,
        publicBaseUrl: 'https://cdn.example.test/artwork/',
      },
    });

    expect(
      storage.publicReference('catalogue/title/poster/cover image.png', 4),
    ).toBe(
      'https://cdn.example.test/artwork/catalogue/title/poster/cover%20image.png?v=4',
    );
  });
});

function config(): AppConfig {
  return {
    artworkStorage: {
      enabled: true,
      endpoint: 'https://storage.example.test',
      region: 'auto',
      bucket: 'test-artwork',
      accessKeyId: 'test-access-key',
      secretAccessKey: 'test-secret-key',
      publicBaseUrl: 'https://cdn.example.test',
      forcePathStyle: true,
      uploadTokenTtlSeconds: 300,
      maxFileSizeBytes: 10 * 1024 * 1024,
    },
  } as AppConfig;
}
