import { describe, expect, it, vi } from 'vitest';

import { MediaIngestionService } from '../src/admin/application/media-ingestion.service.js';
import type { AdminIdentity } from '../src/admin/domain/admin.models.js';
import type { MuxIngestionGateway } from '../src/admin/domain/media-ingestion.ports.js';
import type { MuxWebhookVerifier } from '../src/admin/infrastructure/mux-webhook.verifier.js';
import { ApiHttpException } from '../src/common/http/api-http.exception.js';
import type { PrismaService } from '../src/prisma/prisma.service.js';

const contentAdmin: AdminIdentity = {
  id: '10000000-0000-4000-8000-000000000001',
  userId: '20000000-0000-4000-8000-000000000001',
  role: 'CONTENT_ADMIN',
};
const otherContentAdmin: AdminIdentity = {
  id: '10000000-0000-4000-8000-000000000002',
  userId: '20000000-0000-4000-8000-000000000002',
  role: 'CONTENT_ADMIN',
};
const rightsReviewer: AdminIdentity = {
  id: '10000000-0000-4000-8000-000000000003',
  userId: '20000000-0000-4000-8000-000000000003',
  role: 'RIGHTS_REVIEWER',
};
const titleId = '30000000-0000-4000-8000-000000000001';
const ingestionId = '40000000-0000-4000-8000-000000000001';

function safeJob(state = 'CREATED') {
  const now = new Date('2026-08-12T00:00:00.000Z');
  return {
    id: ingestionId,
    titleId,
    state,
    uploadUrlExpiresAt: new Date('2026-08-12T00:15:00.000Z'),
    lastErrorCode: null,
    lastErrorMessage: null,
    createdAt: now,
    updatedAt: now,
  };
}

function gateway() {
  return {
    createDirectUpload: vi.fn().mockResolvedValue({
      uploadId: 'mux-upload-safe-id',
      uploadUrl: 'https://upload.example.test/temporary',
      expiresAt: new Date('2026-08-12T00:15:00.000Z'),
    }),
    cancelDirectUpload: vi.fn().mockResolvedValue(undefined),
  } satisfies MuxIngestionGateway;
}

const verifier = { verify: vi.fn() } as unknown as MuxWebhookVerifier;

describe('MediaIngestionService', () => {
  it('permits content administrators to create one draft upload session with mocked Mux', async () => {
    const mux = gateway();
    const auditCreate = vi.fn().mockResolvedValue({ id: 'audit' });
    const firstTx = {
      catalogueTitle: { findUnique: vi.fn().mockResolvedValue({ id: titleId, publicationState: 'DRAFT' }) },
      mediaIngestionJob: {
        findFirst: vi.fn().mockResolvedValue(null),
        create: vi.fn().mockResolvedValue({ id: ingestionId, titleId }),
      },
      adminAuditEvent: { create: auditCreate },
    };
    const secondTx = {
      mediaIngestionJob: { update: vi.fn().mockResolvedValue(safeJob()) },
      adminAuditEvent: { create: auditCreate },
    };
    const transactions = [firstTx, secondTx];
    const prisma = {
      $transaction: vi.fn(async (callback: (tx: unknown) => unknown) => callback(transactions.shift())),
    } as unknown as PrismaService;
    const service = new MediaIngestionService(prisma, mux, verifier);

    const result = await service.create(contentAdmin, titleId);

    expect(mux.createDirectUpload).toHaveBeenCalledWith({ passthrough: ingestionId });
    expect(result).toMatchObject({
      ingestionId,
      state: 'CREATED',
      uploadId: 'mux-upload-safe-id',
      uploadUrl: 'https://upload.example.test/temporary',
    });
    expect(result).not.toHaveProperty('protectedPlaybackRef');
    expect(result).not.toHaveProperty('muxAssetId');
    expect(auditCreate).toHaveBeenCalledWith(expect.objectContaining({
      data: expect.objectContaining({ action: 'MEDIA_INGESTION_CREATED' }),
    }));
  });

  it('denies rights reviewers before creating any upload', async () => {
    const mux = gateway();
    const prisma = { $transaction: vi.fn() } as unknown as PrismaService;
    const service = new MediaIngestionService(prisma, mux, verifier);
    await expect(service.create(rightsReviewer, titleId)).rejects.toBeInstanceOf(ApiHttpException);
    expect(mux.createDirectUpload).not.toHaveBeenCalled();
    expect(prisma.$transaction).not.toHaveBeenCalled();
  });

  it('prevents duplicate active ingestion for one title', async () => {
    const mux = gateway();
    const tx = {
      catalogueTitle: { findUnique: vi.fn().mockResolvedValue({ id: titleId, publicationState: 'DRAFT' }) },
      mediaIngestionJob: { findFirst: vi.fn().mockResolvedValue({ id: 'active' }) },
    };
    const prisma = {
      $transaction: vi.fn(async (callback: (value: unknown) => unknown) => callback(tx)),
    } as unknown as PrismaService;
    const service = new MediaIngestionService(prisma, mux, verifier);
    await expect(service.create(contentAdmin, titleId)).rejects.toMatchObject({ status: 409 });
    expect(mux.createDirectUpload).not.toHaveBeenCalled();
  });

  it('restarts a failed ingestion through a new idempotent upload job', async () => {
    const mux = gateway();
    const auditCreate = vi.fn().mockResolvedValue({ id: 'audit' });
    const createJob = vi.fn().mockResolvedValue({ id: 'retry-job', titleId });
    const transactions = [
      {
        catalogueTitle: { findUnique: vi.fn().mockResolvedValue({ id: titleId, publicationState: 'DRAFT' }) },
        mediaIngestionJob: {
          findFirst: vi.fn().mockResolvedValue(null),
          create: createJob,
        },
        adminAuditEvent: { create: auditCreate },
      },
      {
        mediaIngestionJob: { update: vi.fn().mockResolvedValue(safeJob('CREATED')) },
        adminAuditEvent: { create: auditCreate },
      },
    ];
    const prisma = {
      mediaIngestionJob: {
        findUnique: vi.fn().mockResolvedValue({
          id: ingestionId,
          titleId,
          createdById: contentAdmin.id,
          state: 'FAILED',
        }),
      },
      adminAuditEvent: { create: auditCreate },
      $transaction: vi.fn(async (callback: (tx: unknown) => unknown) => callback(transactions.shift())),
    } as unknown as PrismaService;
    const service = new MediaIngestionService(prisma, mux, verifier);

    const result = await service.retry(contentAdmin, ingestionId);

    expect(createJob).toHaveBeenCalledTimes(1);
    expect(mux.createDirectUpload).toHaveBeenCalledWith({ passthrough: 'retry-job' });
    expect(result).toMatchObject({ ingestionId: 'retry-job', state: 'CREATED' });
    expect(auditCreate).toHaveBeenCalledWith(expect.objectContaining({
      data: expect.objectContaining({ action: 'MEDIA_INGESTION_RETRY_REQUESTED' }),
    }));
  });

  it('enforces upload ownership for content-admin cancellation', async () => {
    const mux = gateway();
    const prisma = {
      mediaIngestionJob: {
        findUnique: vi.fn().mockResolvedValue({
          id: ingestionId,
          titleId,
          createdById: contentAdmin.id,
          state: 'UPLOADING',
          muxUploadId: 'mux-upload-safe-id',
        }),
      },
    } as unknown as PrismaService;
    const service = new MediaIngestionService(prisma, mux, verifier);
    await expect(service.cancel(otherContentAdmin, ingestionId)).rejects.toMatchObject({ status: 403 });
    expect(mux.cancelDirectUpload).not.toHaveBeenCalled();
  });

  it('attaches only the signed playback reference after asset ready', async () => {
    const mux = gateway();
    const titleUpdate = vi.fn().mockResolvedValue({});
    const jobUpdate = vi.fn().mockResolvedValue({});
    const eventUpdate = vi.fn().mockResolvedValue({});
    const auditCreate = vi.fn().mockResolvedValue({});
    const tx = {
      muxWebhookEvent: {
        create: vi.fn().mockResolvedValue({ id: 'webhook-row' }),
        update: eventUpdate,
      },
      mediaIngestionJob: {
        findUnique: vi.fn().mockResolvedValue({
          id: ingestionId,
          titleId,
          createdById: contentAdmin.id,
          state: 'PROCESSING',
          muxUploadId: 'mux-upload-safe-id',
          muxAssetId: 'asset-safe-id',
        }),
        update: jobUpdate,
      },
      catalogueTitle: { update: titleUpdate },
      adminAuditEvent: { create: auditCreate },
    };
    const prisma = {
      $transaction: vi.fn(async (callback: (value: unknown) => unknown) => callback(tx)),
    } as unknown as PrismaService;
    const service = new MediaIngestionService(prisma, mux, verifier);
    const body = Buffer.from(JSON.stringify({
      id: 'event-ready',
      type: 'video.asset.ready',
      created_at: '2026-08-12T00:00:00.000Z',
      data: {
        id: 'asset-safe-id',
        passthrough: ingestionId,
        playback_ids: [
          { id: 'public-id-that-must-not-be-used', policy: 'public' },
          { id: 'signed-protected-id', policy: 'signed' },
        ],
      },
    }));

    await service.acceptWebhook(body, 'verified-by-test-double');

    expect(titleUpdate).toHaveBeenCalledWith({
      where: { id: titleId },
      data: {
        playbackProvider: 'MUX',
        playbackRef: null,
        protectedPlaybackRef: 'signed-protected-id',
      },
    });
    expect(jobUpdate).toHaveBeenCalledWith(expect.objectContaining({
      data: expect.objectContaining({ state: 'READY', protectedPlaybackRef: 'signed-protected-id' }),
    }));
  });

  it('fails closed when asset ready does not contain a signed playback ID', async () => {
    const mux = gateway();
    const titleUpdate = vi.fn();
    const jobUpdate = vi.fn().mockResolvedValue({});
    const tx = {
      muxWebhookEvent: {
        create: vi.fn().mockResolvedValue({ id: 'webhook-row' }),
        update: vi.fn().mockResolvedValue({}),
      },
      mediaIngestionJob: {
        findUnique: vi.fn().mockResolvedValue({
          id: ingestionId,
          titleId,
          createdById: contentAdmin.id,
          state: 'PROCESSING',
          muxUploadId: 'mux-upload-safe-id',
          muxAssetId: 'asset-safe-id',
        }),
        update: jobUpdate,
      },
      catalogueTitle: { update: titleUpdate },
      adminAuditEvent: { create: vi.fn().mockResolvedValue({}) },
    };
    const prisma = {
      $transaction: vi.fn(async (callback: (value: unknown) => unknown) => callback(tx)),
    } as unknown as PrismaService;
    const service = new MediaIngestionService(prisma, mux, verifier);
    const body = Buffer.from(JSON.stringify({
      id: 'event-ready-public-only',
      type: 'video.asset.ready',
      data: { id: 'asset-safe-id', passthrough: ingestionId, playback_ids: [{ id: 'public-only', policy: 'public' }] },
    }));

    await service.acceptWebhook(body, 'verified-by-test-double');

    expect(titleUpdate).not.toHaveBeenCalled();
    expect(jobUpdate).toHaveBeenCalledWith(expect.objectContaining({
      data: expect.objectContaining({ state: 'FAILED', lastErrorCode: 'SIGNED_PLAYBACK_MISSING' }),
    }));
  });

  it('does not regress a ready ingestion when an older processing event arrives', async () => {
    const mux = gateway();
    const jobUpdate = vi.fn();
    const tx = {
      muxWebhookEvent: {
        create: vi.fn().mockResolvedValue({ id: 'webhook-row' }),
        update: vi.fn().mockResolvedValue({}),
      },
      mediaIngestionJob: {
        findUnique: vi.fn().mockResolvedValue({
          id: ingestionId,
          titleId,
          createdById: contentAdmin.id,
          state: 'READY',
          muxUploadId: 'mux-upload-safe-id',
          muxAssetId: 'asset-safe-id',
        }),
        update: jobUpdate,
      },
      adminAuditEvent: { create: vi.fn().mockResolvedValue({}) },
    };
    const prisma = {
      $transaction: vi.fn(async (callback: (value: unknown) => unknown) => callback(tx)),
    } as unknown as PrismaService;
    const service = new MediaIngestionService(prisma, mux, verifier);
    const body = Buffer.from(JSON.stringify({
      id: 'event-out-of-order-created',
      type: 'video.asset.created',
      data: { id: 'asset-safe-id', passthrough: ingestionId },
    }));

    await service.acceptWebhook(body, 'verified-by-test-double');

    expect(jobUpdate).not.toHaveBeenCalled();
  });

  it('does not associate a webhook whose asset reference conflicts with the job', async () => {
    const mux = gateway();
    const jobUpdate = vi.fn();
    const titleUpdate = vi.fn();
    const findUnique = vi.fn().mockImplementation(({ where }: { where: Record<string, string> }) => {
      if (where.id === ingestionId) {
        return Promise.resolve({
          id: ingestionId,
          titleId,
          createdById: contentAdmin.id,
          state: 'PROCESSING',
          muxUploadId: 'mux-upload-safe-id',
          muxAssetId: 'asset-safe-id',
        });
      }
      return Promise.resolve(null);
    });
    const eventAssociationUpdate = vi.fn().mockResolvedValue({});
    const tx = {
      muxWebhookEvent: {
        create: vi.fn().mockResolvedValue({ id: 'webhook-row' }),
        update: eventAssociationUpdate,
      },
      mediaIngestionJob: { findUnique, update: jobUpdate },
      catalogueTitle: { update: titleUpdate },
      adminAuditEvent: { create: vi.fn().mockResolvedValue({}) },
    };
    const prisma = {
      $transaction: vi.fn(async (callback: (value: unknown) => unknown) => callback(tx)),
    } as unknown as PrismaService;
    const service = new MediaIngestionService(prisma, mux, verifier);
    const body = Buffer.from(JSON.stringify({
      id: 'event-mismatched-asset',
      type: 'video.asset.ready',
      data: {
        id: 'different-asset-id',
        passthrough: ingestionId,
        playback_ids: [{ id: 'signed-protected-id', policy: 'signed' }],
      },
    }));

    await service.acceptWebhook(body, 'verified-by-test-double');

    expect(jobUpdate).not.toHaveBeenCalled();
    expect(titleUpdate).not.toHaveBeenCalled();
    expect(eventAssociationUpdate).toHaveBeenCalledTimes(1);
    expect(eventAssociationUpdate).toHaveBeenCalledWith(expect.objectContaining({
      data: expect.objectContaining({ processedAt: expect.any(Date) }),
    }));
  });

  it('drops replayed webhook event IDs idempotently', async () => {
    const mux = gateway();
    const prisma = {
      $transaction: vi.fn().mockRejectedValue({ code: 'P2002', meta: { target: ['mux_event_id'] } }),
    } as unknown as PrismaService;
    const service = new MediaIngestionService(prisma, mux, verifier);
    const body = Buffer.from(JSON.stringify({ id: 'event-duplicate', type: 'video.asset.ready', data: {} }));

    await expect(service.acceptWebhook(body, 'verified-by-test-double')).resolves.toEqual({
      received: true,
      duplicate: true,
    });
  });
});
