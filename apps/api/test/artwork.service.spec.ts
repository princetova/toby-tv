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
  inspectCalls = 0;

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
    this.inspectCalls += 1;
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
      const { service, storage, tx } = setup();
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
      expect(storage.authorization?.storageKey).toContain(
        `/${typeName('POSTER')}/`,
      );
      expect(tx.catalogueArtworkUpload.updateMany).toHaveBeenCalledWith(
        expect.objectContaining({
          where: expect.objectContaining({ titleId, type: 'POSTER' }),
        }),
      );
      expect(tx.catalogueArtworkUpload.create).toHaveBeenCalledWith(
        expect.objectContaining({
          data: expect.objectContaining({
            titleId,
            type: 'POSTER',
            mimeType: 'image/png',
            fileSizeBytes: 24,
          }),
        }),
      );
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

  it('rejects rights reviewers for completion and removal', async () => {
    const { service, tx } = setup();
    const key = keyFor('POSTER');
    await expect(
      service.completeUpload(
        { ...actor, role: 'RIGHTS_REVIEWER' },
        titleId,
        'POSTER',
        key,
      ),
    ).rejects.toMatchObject({ status: 403 });
    await expect(
      service.remove(
        { ...actor, role: 'RIGHTS_REVIEWER' },
        titleId,
        'POSTER',
      ),
    ).rejects.toMatchObject({ status: 403 });
    expect(tx.catalogueArtwork.upsert).not.toHaveBeenCalled();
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
    const key = keyFor('POSTER');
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
    const key = keyFor('BACKDROP');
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
    const key = keyFor('POSTER');
    await expect(
      setupResult.service.completeUpload(actor, titleId, 'POSTER', key),
    ).rejects.toMatchObject({ status: 422 });
    expect(setupResult.tx.catalogueArtwork.upsert).not.toHaveBeenCalled();
  });

  it('rejects a superseded completion before it can overwrite artwork', async () => {
    const result = setup({ invalidatedAt: new Date() });
    await expect(
      result.service.completeUpload(actor, titleId, 'POSTER', keyFor('POSTER')),
    ).rejects.toMatchObject({ code: 'ARTWORK_UPLOAD_SUPERSEDED', status: 409 });
    expect(result.storage.inspectCalls).toBe(0);
    expect(result.tx.catalogueArtwork.upsert).not.toHaveBeenCalled();
  });

  it('rejects an expired completion before storage inspection', async () => {
    const result = setup({ expiresAt: new Date(Date.now() - 1000) });
    await expect(
      result.service.completeUpload(actor, titleId, 'POSTER', keyFor('POSTER')),
    ).rejects.toMatchObject({ code: 'ARTWORK_UPLOAD_EXPIRED', status: 409 });
    expect(result.storage.inspectCalls).toBe(0);
  });

  it('treats repeated completion as idempotent', async () => {
    const key = keyFor('POSTER');
    const result = setup({
      completedAt: new Date(),
      currentVersion: 3,
      currentStorageKey: key,
    });

    const artwork = await result.service.completeUpload(
      actor,
      titleId,
      'POSTER',
      key,
    );

    expect(artwork).toMatchObject({ version: 3, type: 'POSTER' });
    expect(artwork).not.toHaveProperty('storageKey');
    expect(result.tx.catalogueArtwork.upsert).not.toHaveBeenCalled();
    expect(result.tx.adminAuditEvent.create).not.toHaveBeenCalled();
  });

  it('requires the uploaded object to match the authorized size and MIME type', async () => {
    const result = setup();
    result.storage.fileSizeBytes = 25;
    await expect(
      result.service.completeUpload(actor, titleId, 'POSTER', keyFor('POSTER')),
    ).rejects.toMatchObject({ code: 'INVALID_ARTWORK_FILE', status: 422 });
    expect(result.tx.catalogueArtwork.upsert).not.toHaveBeenCalled();
  });

  it('does not allow a poster session to complete the backdrop slot', async () => {
    const result = setup({ sessionType: 'POSTER' });
    await expect(
      result.service.completeUpload(
        actor,
        titleId,
        'BACKDROP',
        keyFor('BACKDROP'),
      ),
    ).rejects.toMatchObject({ code: 'INVALID_ARTWORK_REFERENCE', status: 400 });
    expect(result.storage.inspectCalls).toBe(0);
  });
});

function setup(options: {
  titleExists?: boolean;
  currentVersion?: number;
  currentStorageKey?: string;
  completedAt?: Date;
  invalidatedAt?: Date;
  expiresAt?: Date;
  sessionType?: 'POSTER' | 'BACKDROP';
} = {}) {
  const currentType = options.sessionType ?? 'POSTER';
  const currentStorageKey = options.currentStorageKey ?? keyFor(currentType);
  const current = options.currentVersion
    ? {
        id: 'artwork',
        type: currentType,
        publicRef: 'https://cdn.example.test/artwork?v=3',
        mimeType: 'image/png',
        width: 1000,
        height: 1500,
        fileSizeBytes: 24,
        version: options.currentVersion,
        uploadedAt: new Date(),
        storageKey: currentStorageKey,
      }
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
    $executeRaw: vi.fn().mockResolvedValue(1),
    catalogueArtwork: {
      findUnique: vi.fn().mockResolvedValue(current),
      upsert: vi.fn().mockResolvedValue(result),
      delete: vi.fn().mockResolvedValue({ id: 'artwork' }),
    },
    catalogueArtworkUpload: {
      create: vi.fn().mockResolvedValue({ id: 'upload-id' }),
      findUnique: vi
        .fn()
        .mockImplementation(({ where }: { where: { storageKey: string } }) =>
          Promise.resolve(uploadSession(where.storageKey, options)),
        ),
      update: vi.fn().mockResolvedValue({ id: 'upload-id' }),
      updateMany: vi.fn().mockResolvedValue({ count: 1 }),
    },
    adminAuditEvent: { create: vi.fn().mockResolvedValue({ id: 'audit' }) },
  };
  const prisma = {
    catalogueTitle: {
      findUnique: vi
        .fn()
        .mockResolvedValue(options.titleExists === false ? null : { id: titleId }),
    },
    catalogueArtworkUpload: {
      findUnique: vi
        .fn()
        .mockImplementation(({ where }: { where: { storageKey: string } }) =>
          Promise.resolve(uploadSession(where.storageKey, options)),
        ),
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

function uploadSession(
  storageKey: string,
  options: {
    completedAt?: Date;
    invalidatedAt?: Date;
    expiresAt?: Date;
    sessionType?: 'POSTER' | 'BACKDROP';
  },
) {
  return {
    id: '40000000-0000-4000-8000-000000000001',
    titleId,
    type:
      options.sessionType ??
      (storageKey.includes('/backdrop/') ? 'BACKDROP' : 'POSTER'),
    mimeType: 'image/png',
    fileSizeBytes: 24,
    expiresAt: options.expiresAt ?? new Date(Date.now() + 300000),
    completedAt: options.completedAt ?? null,
    invalidatedAt: options.invalidatedAt ?? null,
  } as const;
}

function keyFor(type: 'POSTER' | 'BACKDROP'): string {
  return `catalogue/${titleId}/${typeName(type)}/40000000-0000-4000-8000-000000000001.png`;
}

function typeName(type: 'POSTER' | 'BACKDROP'): string {
  return type.toLowerCase();
}

function png(width: number, height: number): Uint8Array {
  const bytes = new Uint8Array(24);
  bytes.set([137, 80, 78, 71, 13, 10, 26, 10]);
  const view = new DataView(bytes.buffer);
  view.setUint32(16, width);
  view.setUint32(20, height);
  return bytes;
}
