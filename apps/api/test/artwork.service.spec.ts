import { describe, expect, it, vi } from 'vitest';

import { ArtworkService } from '../src/admin/application/artwork.service.js';
import type {
  ArtworkStorage,
  ArtworkUploadAuthorization,
} from '../src/admin/domain/artwork-storage.port.js';
import type { AdminIdentity } from '../src/admin/domain/admin.models.js';
import type { AppConfig } from '../src/config/app-config.js';
import type { PrismaService } from '../src/prisma/prisma.service.js';

const actor: AdminIdentity = {
  id: '10000000-0000-4000-8000-000000000001',
  userId: '20000000-0000-4000-8000-000000000001',
  role: 'CONTENT_ADMIN',
};
const titleId = '30000000-0000-4000-8000-000000000001';
const config = {
  artworkStorage: {
    uploadTokenTtlSeconds: 300,
    maxFileSizeBytes: 10 * 1024 * 1024,
  },
} as AppConfig;

class FakeStorage implements ArtworkStorage {
  authorization?: ArtworkUploadAuthorization;
  contentType = 'image/png';
  fileSizeBytes = 24;
  bytes = png(1000, 1500);

  async createUploadAuthorization(input: {
    storageKey: string;
    mimeType: 'image/jpeg' | 'image/png' | 'image/webp';
    fileSizeBytes: number;
    expiresAt: Date;
  }): Promise<ArtworkUploadAuthorization> {
    this.authorization = {
      storageKey: input.storageKey,
      uploadUrl: 'https://storage.example.test/temporary-authorisation',
      expiresAt: input.expiresAt,
      requiredHeaders: { 'content-type': input.mimeType },
    };
    return this.authorization;
  }

  async inspect(storageKey: string) {
    return {
      storageKey,
      contentType: this.contentType,
      fileSizeBytes: this.fileSizeBytes,
      bytes: this.bytes,
    };
  }

  publicReference(storageKey: string, version: number): string {
    return `https://cdn.example.test/${storageKey}?v=${version}`;
  }
}

describe('custom catalogue artwork', () => {
  it.each(['CONTENT_ADMIN', 'SUPER_ADMIN'] as const)(
    'allows %s to create short-lived upload authorization',
    async (role) => {
      const { service, storage } = setup();
      const result = await service.createUploadSession(
        { ...actor, role },
        titleId,
        'POSTER',
        { mimeType: 'image/png', fileSizeBytes: 24 },
      );

      expect(result.storageKey).toMatch(
        new RegExp(`^catalogue/${titleId}/poster/.+\\.png$`),
      );
      expect(JSON.stringify(result)).not.toContain('storage-secret');
      expect(storage.authorization).toBeDefined();
    },
  );

  it('rejects rights reviewers before storage is called', async () => {
    const { service, storage } = setup();
    await expect(
      service.createUploadSession(
        { ...actor, role: 'RIGHTS_REVIEWER' },
        titleId,
        'POSTER',
        { mimeType: 'image/png', fileSizeBytes: 24 },
      ),
    ).rejects.toMatchObject({ status: 403 });
    expect(storage.authorization).toBeUndefined();
  });

  it('rejects missing titles, unsupported MIME types, and excessive files', async () => {
    const missing = setup({ titleExists: false }).service;
    await expect(
      missing.createUploadSession(actor, titleId, 'POSTER', {
        mimeType: 'image/png',
        fileSizeBytes: 24,
      }),
    ).rejects.toMatchObject({ status: 404 });

    const { service } = setup();
    await expect(
      service.createUploadSession(actor, titleId, 'POSTER', {
        mimeType: 'image/svg+xml',
        fileSizeBytes: 24,
      }),
    ).rejects.toMatchObject({ status: 400 });
    await expect(
      service.createUploadSession(actor, titleId, 'POSTER', {
        mimeType: 'image/png',
        fileSizeBytes: 11 * 1024 * 1024,
      }),
    ).rejects.toMatchObject({ status: 413 });
  });

  it('verifies real image bytes, persists metadata only, and audits upload', async () => {
    const { service, tx } = setup();
    const key = `catalogue/${titleId}/poster/40000000-0000-4000-8000-000000000001.png`;
    const result = await service.completeUpload(actor, titleId, 'POSTER', key);

    expect(result).toMatchObject({ type: 'POSTER', width: 1000, height: 1500 });
    expect(tx.catalogueArtwork.upsert).toHaveBeenCalledWith(
      expect.objectContaining({
        create: expect.objectContaining({
          storageKey: key,
          mimeType: 'image/png',
          width: 1000,
          height: 1500,
        }),
      }),
    );
    expect(JSON.stringify(tx.catalogueArtwork.upsert.mock.calls)).not.toContain(
      '137,80,78,71',
    );
    expect(tx.adminAuditEvent.create).toHaveBeenCalledWith(
      expect.objectContaining({
        data: expect.objectContaining({ action: 'CATALOGUE_POSTER_UPLOADED' }),
      }),
    );
  });

  it('records replacement versions and removes only the database reference', async () => {
    const { service, tx } = setup({ currentVersion: 2 });
    const key = `catalogue/${titleId}/backdrop/40000000-0000-4000-8000-000000000001.png`;
    await service.completeUpload(actor, titleId, 'BACKDROP', key);
    expect(tx.catalogueArtwork.upsert).toHaveBeenCalledWith(
      expect.objectContaining({ update: expect.objectContaining({ version: 3 }) }),
    );
    expect(tx.adminAuditEvent.create).toHaveBeenCalledWith(
      expect.objectContaining({
        data: expect.objectContaining({ action: 'CATALOGUE_BACKDROP_REPLACED' }),
      }),
    );

    const removed = await service.remove(actor, titleId, 'BACKDROP');
    expect(removed).toEqual({ removed: true });
    expect(tx.catalogueArtwork.delete).toHaveBeenCalled();
    expect(tx.adminAuditEvent.create).toHaveBeenLastCalledWith(
      expect.objectContaining({
        data: expect.objectContaining({
          action: 'CATALOGUE_BACKDROP_REMOVED',
          details: expect.objectContaining({ remoteObjectRetained: true }),
        }),
      }),
    );
  });

  it('rejects malformed uploads even when metadata claims an image', async () => {
    const setupResult = setup();
    setupResult.storage.bytes = new Uint8Array([77, 90, 0, 0]);
    const key = `catalogue/${titleId}/poster/40000000-0000-4000-8000-000000000001.png`;
    await expect(
      setupResult.service.completeUpload(actor, titleId, 'POSTER', key),
    ).rejects.toMatchObject({ status: 422 });
    expect(setupResult.tx.catalogueArtwork.upsert).not.toHaveBeenCalled();
  });
});

function setup(options: { titleExists?: boolean; currentVersion?: number } = {}) {
  const current = options.currentVersion
    ? { id: 'artwork', version: options.currentVersion }
    : null;
  const result = {
    id: 'artwork',
    type: 'POSTER',
    publicRef: 'https://cdn.example.test/artwork?v=1',
    mimeType: 'image/png',
    width: 1000,
    height: 1500,
    fileSizeBytes: 24,
    version: (options.currentVersion ?? 0) + 1,
    uploadedAt: new Date(),
  };
  const tx = {
    catalogueArtwork: {
      findUnique: vi.fn().mockResolvedValue(current),
      upsert: vi.fn().mockResolvedValue(result),
      delete: vi.fn().mockResolvedValue({ id: 'artwork' }),
    },
    adminAuditEvent: { create: vi.fn().mockResolvedValue({ id: 'audit' }) },
  };
  const prisma = {
    catalogueTitle: {
      findUnique: vi
        .fn()
        .mockResolvedValue(options.titleExists === false ? null : { id: titleId }),
    },
    $transaction: <T>(callback: (value: typeof tx) => Promise<T>) => callback(tx),
  };
  const storage = new FakeStorage();
  return {
    service: new ArtworkService(
      prisma as unknown as PrismaService,
      storage,
      config,
    ),
    storage,
    tx,
  };
}

function png(width: number, height: number): Uint8Array {
  const bytes = new Uint8Array(24);
  bytes.set([137, 80, 78, 71, 13, 10, 26, 10]);
  const view = new DataView(bytes.buffer);
  view.setUint32(16, width);
  view.setUint32(20, height);
  return bytes;
}
