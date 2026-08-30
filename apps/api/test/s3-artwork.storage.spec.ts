import { describe, expect, it } from 'vitest';

import { S3ArtworkStorage } from '../src/admin/infrastructure/s3-artwork.storage.js';
import type { AppConfig } from '../src/config/app-config.js';

describe('S3 artwork upload authorization', () => {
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
