import { describe, expect, it, vi } from "vitest";

import { MediaIngestionService } from "../src/admin/application/media-ingestion.service.js";
import type { AdminIdentity } from "../src/admin/domain/admin.models.js";
import type { MuxIngestionGateway } from "../src/admin/domain/media-ingestion.ports.js";
import type { MuxWebhookVerifier } from "../src/admin/infrastructure/mux-webhook.verifier.js";
import { ApiHttpException } from "../src/common/http/api-http.exception.js";
import type { PrismaService } from "../src/prisma/prisma.service.js";

const contentAdmin: AdminIdentity = {
  id: "10000000-0000-4000-8000-000000000001",
  userId: "20000000-0000-4000-8000-000000000001",
  role: "CONTENT_ADMIN",
};
const otherContentAdmin: AdminIdentity = {
  id: "10000000-0000-4000-8000-000000000002",
  userId: "20000000-0000-4000-8000-000000000002",
  role: "CONTENT_ADMIN",
};
const rightsReviewer: AdminIdentity = {
  id: "10000000-0000-4000-8000-000000000003",
  userId: "20000000-0000-4000-8000-000000000003",
  role: "RIGHTS_REVIEWER",
};
const titleId = "30000000-0000-4000-8000-000000000001";
const ingestionId = "40000000-0000-4000-8000-000000000001";
const seasonId = "50000000-0000-4000-8000-000000000001";
const episodeId = "60000000-0000-4000-8000-000000000001";

function safeJob(state = "CREATED") {
  const now = new Date("2026-08-12T00:00:00.000Z");
  return {
    id: ingestionId,
    titleId,
    episodeId: null,
    state,
    uploadUrlExpiresAt: new Date("2026-08-12T00:15:00.000Z"),
    lastErrorCode: null,
    lastErrorMessage: null,
    createdAt: now,
    updatedAt: now,
  };
}

function reconcilableJob(
  state = "UPLOADING",
  overrides: Record<string, unknown> = {},
) {
  return {
    ...safeJob(state),
    createdById: contentAdmin.id,
    muxUploadId: "mux-upload-safe-id",
    muxAssetId: null,
    ...overrides,
  };
}

function gateway() {
  return {
    createDirectUpload: vi.fn().mockResolvedValue({
      uploadId: "mux-upload-safe-id",
      uploadUrl: "https://upload.example.test/temporary",
      expiresAt: new Date("2026-08-12T00:15:00.000Z"),
    }),
    cancelDirectUpload: vi.fn().mockResolvedValue(undefined),
    getDirectUpload: vi.fn().mockResolvedValue({
      state: "waiting",
      assetId: null,
    }),
    getAsset: vi.fn().mockResolvedValue({
      state: "preparing",
      assetId: "asset-safe-id",
      playbackIds: [],
    }),
    createTextTrack: vi.fn().mockResolvedValue({
      id: "text-track-safe-id",
      state: "preparing",
      languageCode: "en",
      name: "English",
      passthrough: null,
    }),
    getTextTracks: vi.fn().mockResolvedValue([]),
    createStaticRendition: vi.fn().mockResolvedValue(undefined),
    getStaticRenditions: vi.fn().mockResolvedValue([]),
  } satisfies MuxIngestionGateway;
}

const verifier = { verify: vi.fn() } as unknown as MuxWebhookVerifier;

describe("MediaIngestionService", () => {
  it("allows a draft episode upload under a published series and season without attaching media to the series title", async () => {
    const mux = gateway();
    const audit = vi.fn().mockResolvedValue({});
    const transactions = [
      {
        catalogueTitle: {
          findUnique: vi.fn().mockResolvedValue({
            id: titleId,
            kind: "SERIES",
            publicationState: "PUBLISHED",
          }),
        },
        catalogueEpisode: {
          findFirst: vi.fn().mockResolvedValue({
            id: episodeId,
            publicationState: "DRAFT",
            season: {
              publicationState: "PUBLISHED",
              series: { publicationState: "PUBLISHED" },
            },
          }),
        },
        mediaIngestionJob: {
          findFirst: vi.fn().mockResolvedValue(null),
          create: vi
            .fn()
            .mockResolvedValue({ id: ingestionId, titleId, episodeId }),
        },
        adminAuditEvent: { create: audit },
      },
      {
        mediaIngestionJob: { update: vi.fn().mockResolvedValue(safeJob()) },
        adminAuditEvent: { create: audit },
      },
    ];
    const prisma = {
      $transaction: vi.fn(async (operation: (tx: unknown) => unknown) =>
        operation(transactions.shift()),
      ),
    } as unknown as PrismaService;
    const service = new MediaIngestionService(prisma, mux, verifier);

    await service.createEpisode(contentAdmin, titleId, seasonId, episodeId);

    expect(transactions).toHaveLength(0);
    expect(mux.createDirectUpload).toHaveBeenCalledWith({
      passthrough: ingestionId,
    });
  });

  it("allows a draft episode in a valid draft season while its published series remains online", async () => {
    const mux = gateway();
    const audit = vi.fn().mockResolvedValue({});
    const transactions = [
      {
        catalogueTitle: {
          findUnique: vi.fn().mockResolvedValue({
            id: titleId,
            kind: "SERIES",
            publicationState: "PUBLISHED",
          }),
        },
        catalogueEpisode: {
          findFirst: vi.fn().mockResolvedValue({
            id: episodeId,
            publicationState: "DRAFT",
            season: {
              publicationState: "DRAFT",
              series: { publicationState: "PUBLISHED" },
            },
          }),
        },
        mediaIngestionJob: {
          findFirst: vi.fn().mockResolvedValue(null),
          create: vi
            .fn()
            .mockResolvedValue({ id: ingestionId, titleId, episodeId }),
        },
        adminAuditEvent: { create: audit },
      },
      {
        mediaIngestionJob: { update: vi.fn().mockResolvedValue(safeJob()) },
        adminAuditEvent: { create: audit },
      },
    ];
    const prisma = {
      $transaction: vi.fn(async (operation: (tx: unknown) => unknown) =>
        operation(transactions.shift()),
      ),
    } as unknown as PrismaService;
    const service = new MediaIngestionService(prisma, mux, verifier);

    await expect(
      service.createEpisode(contentAdmin, titleId, seasonId, episodeId),
    ).resolves.toMatchObject({ ingestionId, state: "CREATED" });
  });

  it("rejects an archived episode before creating a secure upload", async () => {
    const mux = gateway();
    const tx = {
      catalogueTitle: {
        findUnique: vi.fn().mockResolvedValue({
          id: titleId,
          kind: "SERIES",
          publicationState: "PUBLISHED",
        }),
      },
      catalogueEpisode: {
        findFirst: vi.fn().mockResolvedValue({
          id: episodeId,
          publicationState: "ARCHIVED",
          season: {
            publicationState: "PUBLISHED",
            series: { publicationState: "PUBLISHED" },
          },
        }),
      },
    };
    const prisma = {
      $transaction: vi.fn(async (operation: (value: unknown) => unknown) =>
        operation(tx),
      ),
    } as unknown as PrismaService;
    const service = new MediaIngestionService(prisma, mux, verifier);

    await expect(
      service.createEpisode(contentAdmin, titleId, seasonId, episodeId),
    ).rejects.toMatchObject({ status: 409 });
    expect(mux.createDirectUpload).not.toHaveBeenCalled();
  });

  it("keeps parent-series and published-movie ingestion blocked", async () => {
    const mux = gateway();
    const transactions = [
      {
        catalogueTitle: {
          findUnique: vi.fn().mockResolvedValue({
            id: titleId,
            kind: "SERIES",
            publicationState: "PUBLISHED",
          }),
        },
      },
      {
        catalogueTitle: {
          findUnique: vi.fn().mockResolvedValue({
            id: titleId,
            kind: "MOVIE",
            publicationState: "PUBLISHED",
          }),
        },
      },
    ];
    const prisma = {
      $transaction: vi.fn(async (operation: (value: unknown) => unknown) =>
        operation(transactions.shift()),
      ),
    } as unknown as PrismaService;
    const service = new MediaIngestionService(prisma, mux, verifier);

    await expect(service.create(contentAdmin, titleId)).rejects.toMatchObject({
      status: 409,
      message: "Series media must be uploaded to an episode.",
    });
    await expect(service.create(contentAdmin, titleId)).rejects.toMatchObject({
      status: 409,
      message:
        "Media can only be ingested for a draft or approved catalogue title.",
    });
    expect(mux.createDirectUpload).not.toHaveBeenCalled();
  });

  it("permits content administrators to create one draft upload session with mocked Mux", async () => {
    const mux = gateway();
    const auditCreate = vi.fn().mockResolvedValue({ id: "audit" });
    const firstTx = {
      catalogueTitle: {
        findUnique: vi.fn().mockResolvedValue({
          id: titleId,
          kind: "MOVIE",
          publicationState: "DRAFT",
        }),
      },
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
      $transaction: vi.fn(async (callback: (tx: unknown) => unknown) =>
        callback(transactions.shift()),
      ),
    } as unknown as PrismaService;
    const service = new MediaIngestionService(prisma, mux, verifier);

    const result = await service.create(contentAdmin, titleId);

    expect(mux.createDirectUpload).toHaveBeenCalledWith({
      passthrough: ingestionId,
    });
    expect(result).toMatchObject({
      ingestionId,
      state: "CREATED",
      uploadId: "mux-upload-safe-id",
      uploadUrl: "https://upload.example.test/temporary",
    });
    expect(result).not.toHaveProperty("protectedPlaybackRef");
    expect(result).not.toHaveProperty("muxAssetId");
    expect(auditCreate).toHaveBeenCalledWith(
      expect.objectContaining({
        data: expect.objectContaining({ action: "MEDIA_INGESTION_CREATED" }),
      }),
    );
  });

  it("denies rights reviewers before creating any upload", async () => {
    const mux = gateway();
    const prisma = { $transaction: vi.fn() } as unknown as PrismaService;
    const service = new MediaIngestionService(prisma, mux, verifier);
    await expect(
      service.create(rightsReviewer, titleId),
    ).rejects.toBeInstanceOf(ApiHttpException);
    expect(mux.createDirectUpload).not.toHaveBeenCalled();
    expect(prisma.$transaction).not.toHaveBeenCalled();
  });

  it("prevents duplicate active ingestion for one title", async () => {
    const mux = gateway();
    const tx = {
      catalogueTitle: {
        findUnique: vi.fn().mockResolvedValue({
          id: titleId,
          kind: "MOVIE",
          publicationState: "DRAFT",
        }),
      },
      mediaIngestionJob: {
        findFirst: vi.fn().mockResolvedValue({ id: "active" }),
      },
    };
    const prisma = {
      $transaction: vi.fn(async (callback: (value: unknown) => unknown) =>
        callback(tx),
      ),
    } as unknown as PrismaService;
    const service = new MediaIngestionService(prisma, mux, verifier);
    await expect(service.create(contentAdmin, titleId)).rejects.toMatchObject({
      status: 409,
    });
    expect(mux.createDirectUpload).not.toHaveBeenCalled();
  });

  it("restarts a failed ingestion through a new idempotent upload job", async () => {
    const mux = gateway();
    const auditCreate = vi.fn().mockResolvedValue({ id: "audit" });
    const createJob = vi.fn().mockResolvedValue({ id: "retry-job", titleId });
    const transactions = [
      {
        catalogueTitle: {
          findUnique: vi.fn().mockResolvedValue({
            id: titleId,
            kind: "MOVIE",
            publicationState: "DRAFT",
          }),
        },
        mediaIngestionJob: {
          findFirst: vi.fn().mockResolvedValue(null),
          create: createJob,
        },
        adminAuditEvent: { create: auditCreate },
      },
      {
        mediaIngestionJob: {
          update: vi.fn().mockResolvedValue(safeJob("CREATED")),
        },
        adminAuditEvent: { create: auditCreate },
      },
    ];
    const prisma = {
      mediaIngestionJob: {
        findUnique: vi.fn().mockResolvedValue({
          id: ingestionId,
          titleId,
          createdById: contentAdmin.id,
          state: "FAILED",
        }),
      },
      adminAuditEvent: { create: auditCreate },
      $transaction: vi.fn(async (callback: (tx: unknown) => unknown) =>
        callback(transactions.shift()),
      ),
    } as unknown as PrismaService;
    const service = new MediaIngestionService(prisma, mux, verifier);

    const result = await service.retry(contentAdmin, ingestionId);

    expect(createJob).toHaveBeenCalledTimes(1);
    expect(mux.createDirectUpload).toHaveBeenCalledWith({
      passthrough: "retry-job",
    });
    expect(result).toMatchObject({
      ingestionId: "retry-job",
      state: "CREATED",
    });
    expect(auditCreate).toHaveBeenCalledWith(
      expect.objectContaining({
        data: expect.objectContaining({
          action: "MEDIA_INGESTION_RETRY_REQUESTED",
        }),
      }),
    );
  });

  it("enforces upload ownership for content-admin cancellation", async () => {
    const mux = gateway();
    const prisma = {
      mediaIngestionJob: {
        findUnique: vi.fn().mockResolvedValue({
          id: ingestionId,
          titleId,
          createdById: contentAdmin.id,
          state: "UPLOADING",
          muxUploadId: "mux-upload-safe-id",
        }),
      },
    } as unknown as PrismaService;
    const service = new MediaIngestionService(prisma, mux, verifier);
    await expect(
      service.cancel(otherContentAdmin, ingestionId),
    ).rejects.toMatchObject({ status: 403 });
    expect(mux.cancelDirectUpload).not.toHaveBeenCalled();
  });

  it("cancels locally and audits when Mux cannot confirm remote cancellation", async () => {
    const mux = gateway();
    mux.cancelDirectUpload.mockRejectedValueOnce(
      new Error("safe test failure"),
    );
    const update = vi.fn().mockResolvedValue({
      ...safeJob("CANCELLED"),
      lastErrorCode: "REMOTE_CANCEL_UNCONFIRMED",
      lastErrorMessage:
        "The local ingestion was cancelled, but Mux cancellation could not be confirmed.",
    });
    const audit = vi.fn().mockResolvedValue({});
    const prisma = {
      mediaIngestionJob: {
        findUnique: vi.fn().mockResolvedValue(reconcilableJob()),
      },
      $transaction: vi.fn(async (callback: (tx: unknown) => unknown) =>
        callback({
          mediaIngestionJob: {
            findUnique: vi.fn().mockResolvedValue({ state: "UPLOADING" }),
            update,
          },
          adminAuditEvent: { create: audit },
        }),
      ),
    } as unknown as PrismaService;
    const service = new MediaIngestionService(prisma, mux, verifier);

    const result = await service.cancel(contentAdmin, ingestionId);

    expect(result).toMatchObject({
      state: "CANCELLED",
      lastErrorCode: "REMOTE_CANCEL_UNCONFIRMED",
    });
    expect(update).toHaveBeenCalledWith(
      expect.objectContaining({
        data: expect.objectContaining({ state: "CANCELLED" }),
      }),
    );
    expect(audit).toHaveBeenCalledWith(
      expect.objectContaining({
        data: expect.objectContaining({
          action: "MEDIA_INGESTION_CANCELLED",
          details: expect.objectContaining({
            remoteCancellationConfirmed: false,
          }),
        }),
      }),
    );
  });

  it("keeps an authoritative waiting upload recoverable", async () => {
    const mux = gateway();
    const job = reconcilableJob();
    const prisma = {
      mediaIngestionJob: { findUnique: vi.fn().mockResolvedValue(job) },
      $transaction: vi.fn(),
    } as unknown as PrismaService;
    const service = new MediaIngestionService(prisma, mux, verifier);

    await expect(
      service.detail(contentAdmin, ingestionId),
    ).resolves.toMatchObject({
      state: "UPLOADING",
    });
    expect(mux.getDirectUpload).toHaveBeenCalledTimes(1);
    expect(prisma.$transaction).not.toHaveBeenCalled();
  });

  it("reconciles a timed-out remote upload to a retryable failure", async () => {
    const mux = gateway();
    mux.getDirectUpload.mockResolvedValueOnce({
      state: "timed_out",
      assetId: null,
    });
    const updated = {
      ...safeJob("FAILED"),
      lastErrorCode: "MUX_UPLOAD_TIMED_OUT",
      lastErrorMessage:
        "The secure upload session expired before the video completed. Select the file and retry.",
    };
    const update = vi.fn().mockResolvedValue(updated);
    const audit = vi.fn().mockResolvedValue({});
    const prisma = {
      mediaIngestionJob: {
        findUnique: vi.fn().mockResolvedValue(reconcilableJob()),
      },
      $transaction: vi.fn(async (callback: (tx: unknown) => unknown) =>
        callback({
          mediaIngestionJob: {
            findUnique: vi.fn().mockResolvedValue(reconcilableJob()),
            update,
          },
          adminAuditEvent: { create: audit },
        }),
      ),
    } as unknown as PrismaService;
    const service = new MediaIngestionService(prisma, mux, verifier);

    await expect(
      service.detail(contentAdmin, ingestionId),
    ).resolves.toMatchObject({
      state: "FAILED",
      lastErrorCode: "MUX_UPLOAD_TIMED_OUT",
    });
    expect(audit).toHaveBeenCalledWith(
      expect.objectContaining({
        data: expect.objectContaining({
          action: "MEDIA_INGESTION_FAILED",
          details: expect.objectContaining({
            source: "MUX_RECONCILIATION",
          }),
        }),
      }),
    );
  });

  it("fails an expired stale upload safely when Mux status is unavailable", async () => {
    const mux = gateway();
    mux.getDirectUpload.mockRejectedValueOnce(new Error("safe test failure"));
    const stale = reconcilableJob("UPLOADING", {
      uploadUrlExpiresAt: new Date("2020-01-01T00:00:00.000Z"),
    });
    const update = vi.fn().mockResolvedValue({
      ...safeJob("FAILED"),
      lastErrorCode: "STALE_UPLOAD_STATUS_UNAVAILABLE",
      lastErrorMessage:
        "The interrupted upload could not be recovered. Select the file and retry.",
    });
    const prisma = {
      mediaIngestionJob: { findUnique: vi.fn().mockResolvedValue(stale) },
      $transaction: vi.fn(async (callback: (tx: unknown) => unknown) =>
        callback({
          mediaIngestionJob: {
            findUnique: vi.fn().mockResolvedValue(stale),
            update,
          },
          adminAuditEvent: { create: vi.fn().mockResolvedValue({}) },
        }),
      ),
    } as unknown as PrismaService;
    const service = new MediaIngestionService(prisma, mux, verifier);

    await expect(
      service.detail(contentAdmin, ingestionId),
    ).resolves.toMatchObject({
      state: "FAILED",
      lastErrorCode: "STALE_UPLOAD_STATUS_UNAVAILABLE",
    });
  });

  it("refuses retry while an ingestion is still active", async () => {
    const mux = gateway();
    const prisma = {
      mediaIngestionJob: {
        findUnique: vi.fn().mockResolvedValue(reconcilableJob("UPLOADING")),
      },
      adminAuditEvent: { create: vi.fn() },
    } as unknown as PrismaService;
    const service = new MediaIngestionService(prisma, mux, verifier);

    await expect(
      service.retry(contentAdmin, ingestionId),
    ).rejects.toMatchObject({
      status: 409,
    });
    expect(mux.createDirectUpload).not.toHaveBeenCalled();
  });

  it("reconciles an accepted upload into processing", async () => {
    const mux = gateway();
    mux.getDirectUpload.mockResolvedValueOnce({
      state: "asset_created",
      assetId: "asset-safe-id",
    });
    mux.getAsset.mockResolvedValueOnce({
      state: "preparing",
      assetId: "asset-safe-id",
      playbackIds: [],
    });
    const update = vi.fn().mockResolvedValue({
      ...safeJob("PROCESSING"),
    });
    const prisma = {
      mediaIngestionJob: {
        findUnique: vi.fn().mockResolvedValue(reconcilableJob()),
      },
      $transaction: vi.fn(async (callback: (tx: unknown) => unknown) =>
        callback({
          mediaIngestionJob: {
            findUnique: vi.fn().mockResolvedValue(reconcilableJob()),
            update,
          },
          adminAuditEvent: { create: vi.fn().mockResolvedValue({}) },
        }),
      ),
    } as unknown as PrismaService;
    const service = new MediaIngestionService(prisma, mux, verifier);

    await expect(
      service.detail(contentAdmin, ingestionId),
    ).resolves.toMatchObject({
      state: "PROCESSING",
    });
    expect(update).toHaveBeenCalledWith(
      expect.objectContaining({
        data: expect.objectContaining({
          state: "PROCESSING",
          muxAssetId: "asset-safe-id",
        }),
      }),
    );
  });

  it("transitions a processing movie ingestion to FAILED when Mux reports an errored asset", async () => {
    const mux = gateway();
    mux.getDirectUpload.mockResolvedValueOnce({
      state: "asset_created",
      assetId: "asset-safe-id",
    });
    mux.getAsset.mockResolvedValueOnce({
      state: "errored",
      assetId: "asset-safe-id",
      playbackIds: [],
    });
    const processing = reconcilableJob("PROCESSING", {
      muxAssetId: "asset-safe-id",
    });
    const update = vi.fn().mockResolvedValue({
      ...safeJob("FAILED"),
      lastErrorCode: "MUX_ASSET_ERRORED",
      lastErrorMessage: "Mux could not process the uploaded media.",
    });
    const prisma = {
      mediaIngestionJob: { findUnique: vi.fn().mockResolvedValue(processing) },
      $transaction: vi.fn(async (callback: (tx: unknown) => unknown) =>
        callback({
          mediaIngestionJob: {
            findUnique: vi.fn().mockResolvedValue(processing),
            update,
          },
          adminAuditEvent: { create: vi.fn().mockResolvedValue({}) },
        }),
      ),
    } as unknown as PrismaService;
    const service = new MediaIngestionService(prisma, mux, verifier);

    await expect(
      service.detail(contentAdmin, ingestionId),
    ).resolves.toMatchObject({
      state: "FAILED",
      lastErrorCode: "MUX_ASSET_ERRORED",
    });
    expect(update).toHaveBeenCalledWith(
      expect.objectContaining({
        data: expect.objectContaining({
          state: "FAILED",
          lastErrorCode: "MUX_ASSET_ERRORED",
        }),
      }),
    );
  });

  it("keeps an already READY movie ingestion idempotent across repeated refreshes", async () => {
    const mux = gateway();
    const ready = {
      ...reconcilableJob("READY", { muxAssetId: "asset-safe-id" }),
      protectedPlaybackRef: "signed-protected-id",
    };
    const prisma = {
      mediaIngestionJob: { findUnique: vi.fn().mockResolvedValue(ready) },
    } as unknown as PrismaService;
    const service = new MediaIngestionService(prisma, mux, verifier);

    await service.detail(contentAdmin, ingestionId);
    await service.detail(contentAdmin, ingestionId);

    expect(mux.getDirectUpload).not.toHaveBeenCalled();
    expect(mux.getAsset).not.toHaveBeenCalled();
  });

  it("reconciles a ready asset using only its signed playback ID", async () => {
    const mux = gateway();
    mux.getDirectUpload.mockResolvedValueOnce({
      state: "asset_created",
      assetId: "asset-safe-id",
    });
    mux.getAsset.mockResolvedValueOnce({
      state: "ready",
      assetId: "asset-safe-id",
      playbackIds: [
        { id: "public-must-not-be-used", policy: "public" },
        { id: "signed-protected-id", policy: "signed" },
      ],
    });
    const update = vi.fn().mockResolvedValue({ ...safeJob("READY") });
    const titleUpdate = vi.fn().mockResolvedValue({});
    const prisma = {
      mediaIngestionJob: {
        findUnique: vi.fn().mockResolvedValue(reconcilableJob()),
      },
      $transaction: vi.fn(async (callback: (tx: unknown) => unknown) =>
        callback({
          mediaIngestionJob: {
            findUnique: vi.fn().mockResolvedValue(reconcilableJob()),
            update,
          },
          catalogueTitle: {
            findFirst: vi.fn().mockResolvedValue({ id: titleId }),
            update: titleUpdate,
          },
          adminAuditEvent: { create: vi.fn().mockResolvedValue({}) },
        }),
      ),
    } as unknown as PrismaService;
    const service = new MediaIngestionService(prisma, mux, verifier);

    await service.detail(contentAdmin, ingestionId);

    expect(titleUpdate).toHaveBeenCalledWith({
      where: { id: titleId },
      data: {
        playbackProvider: "MUX",
        playbackRef: null,
        protectedPlaybackRef: "signed-protected-id",
      },
    });
  });

  it("attaches only the signed playback reference after asset ready", async () => {
    const mux = gateway();
    const titleUpdate = vi.fn().mockResolvedValue({});
    const jobUpdate = vi.fn().mockResolvedValue({});
    const eventUpdate = vi.fn().mockResolvedValue({});
    const auditCreate = vi.fn().mockResolvedValue({});
    const tx = {
      muxWebhookEvent: {
        create: vi.fn().mockResolvedValue({ id: "webhook-row" }),
        update: eventUpdate,
      },
      mediaIngestionJob: {
        findUnique: vi.fn().mockResolvedValue({
          id: ingestionId,
          titleId,
          createdById: contentAdmin.id,
          state: "PROCESSING",
          muxUploadId: "mux-upload-safe-id",
          muxAssetId: "asset-safe-id",
        }),
        update: jobUpdate,
      },
      catalogueTitle: {
        findFirst: vi.fn().mockResolvedValue({ id: titleId }),
        update: titleUpdate,
      },
      adminAuditEvent: { create: auditCreate },
    };
    const prisma = {
      $transaction: vi.fn(async (callback: (value: unknown) => unknown) =>
        callback(tx),
      ),
    } as unknown as PrismaService;
    const service = new MediaIngestionService(prisma, mux, verifier);
    const body = Buffer.from(
      JSON.stringify({
        id: "event-ready",
        type: "video.asset.ready",
        created_at: "2026-08-12T00:00:00.000Z",
        data: {
          id: "asset-safe-id",
          passthrough: ingestionId,
          playback_ids: [
            { id: "public-id-that-must-not-be-used", policy: "public" },
            { id: "signed-protected-id", policy: "signed" },
          ],
        },
      }),
    );

    await service.acceptWebhook(body, "verified-by-test-double");

    expect(titleUpdate).toHaveBeenCalledWith({
      where: { id: titleId },
      data: {
        playbackProvider: "MUX",
        playbackRef: null,
        protectedPlaybackRef: "signed-protected-id",
      },
    });
    expect(jobUpdate).toHaveBeenCalledWith(
      expect.objectContaining({
        data: expect.objectContaining({
          state: "READY",
          protectedPlaybackRef: "signed-protected-id",
        }),
      }),
    );
  });

  it("fails closed when asset ready does not contain a signed playback ID", async () => {
    const mux = gateway();
    const titleUpdate = vi.fn();
    const jobUpdate = vi.fn().mockResolvedValue({});
    const tx = {
      muxWebhookEvent: {
        create: vi.fn().mockResolvedValue({ id: "webhook-row" }),
        update: vi.fn().mockResolvedValue({}),
      },
      mediaIngestionJob: {
        findUnique: vi.fn().mockResolvedValue({
          id: ingestionId,
          titleId,
          createdById: contentAdmin.id,
          state: "PROCESSING",
          muxUploadId: "mux-upload-safe-id",
          muxAssetId: "asset-safe-id",
        }),
        update: jobUpdate,
      },
      catalogueTitle: {
        findFirst: vi.fn().mockResolvedValue({ id: titleId }),
        update: titleUpdate,
      },
      adminAuditEvent: { create: vi.fn().mockResolvedValue({}) },
    };
    const prisma = {
      $transaction: vi.fn(async (callback: (value: unknown) => unknown) =>
        callback(tx),
      ),
    } as unknown as PrismaService;
    const service = new MediaIngestionService(prisma, mux, verifier);
    const body = Buffer.from(
      JSON.stringify({
        id: "event-ready-public-only",
        type: "video.asset.ready",
        data: {
          id: "asset-safe-id",
          passthrough: ingestionId,
          playback_ids: [{ id: "public-only", policy: "public" }],
        },
      }),
    );

    await service.acceptWebhook(body, "verified-by-test-double");

    expect(titleUpdate).not.toHaveBeenCalled();
    expect(jobUpdate).toHaveBeenCalledWith(
      expect.objectContaining({
        data: expect.objectContaining({
          state: "FAILED",
          lastErrorCode: "SIGNED_PLAYBACK_MISSING",
        }),
      }),
    );
  });

  it("does not regress a ready ingestion when an older processing event arrives", async () => {
    const mux = gateway();
    const jobUpdate = vi.fn();
    const tx = {
      muxWebhookEvent: {
        create: vi.fn().mockResolvedValue({ id: "webhook-row" }),
        update: vi.fn().mockResolvedValue({}),
      },
      mediaIngestionJob: {
        findUnique: vi.fn().mockResolvedValue({
          id: ingestionId,
          titleId,
          createdById: contentAdmin.id,
          state: "READY",
          muxUploadId: "mux-upload-safe-id",
          muxAssetId: "asset-safe-id",
        }),
        update: jobUpdate,
      },
      adminAuditEvent: { create: vi.fn().mockResolvedValue({}) },
    };
    const prisma = {
      $transaction: vi.fn(async (callback: (value: unknown) => unknown) =>
        callback(tx),
      ),
    } as unknown as PrismaService;
    const service = new MediaIngestionService(prisma, mux, verifier);
    const body = Buffer.from(
      JSON.stringify({
        id: "event-out-of-order-created",
        type: "video.asset.created",
        data: { id: "asset-safe-id", passthrough: ingestionId },
      }),
    );

    await service.acceptWebhook(body, "verified-by-test-double");

    expect(jobUpdate).not.toHaveBeenCalled();
  });

  it("does not associate a webhook whose asset reference conflicts with the job", async () => {
    const mux = gateway();
    const jobUpdate = vi.fn();
    const titleUpdate = vi.fn();
    const findUnique = vi
      .fn()
      .mockImplementation(({ where }: { where: Record<string, string> }) => {
        if (where.id === ingestionId) {
          return Promise.resolve({
            id: ingestionId,
            titleId,
            createdById: contentAdmin.id,
            state: "PROCESSING",
            muxUploadId: "mux-upload-safe-id",
            muxAssetId: "asset-safe-id",
          });
        }
        return Promise.resolve(null);
      });
    const eventAssociationUpdate = vi.fn().mockResolvedValue({});
    const tx = {
      muxWebhookEvent: {
        create: vi.fn().mockResolvedValue({ id: "webhook-row" }),
        update: eventAssociationUpdate,
      },
      mediaIngestionJob: { findUnique, update: jobUpdate },
      catalogueTitle: {
        findFirst: vi.fn().mockResolvedValue({ id: titleId }),
        update: titleUpdate,
      },
      adminAuditEvent: { create: vi.fn().mockResolvedValue({}) },
    };
    const prisma = {
      $transaction: vi.fn(async (callback: (value: unknown) => unknown) =>
        callback(tx),
      ),
    } as unknown as PrismaService;
    const service = new MediaIngestionService(prisma, mux, verifier);
    const body = Buffer.from(
      JSON.stringify({
        id: "event-mismatched-asset",
        type: "video.asset.ready",
        data: {
          id: "different-asset-id",
          passthrough: ingestionId,
          playback_ids: [{ id: "signed-protected-id", policy: "signed" }],
        },
      }),
    );

    await service.acceptWebhook(body, "verified-by-test-double");

    expect(jobUpdate).not.toHaveBeenCalled();
    expect(titleUpdate).not.toHaveBeenCalled();
    expect(eventAssociationUpdate).toHaveBeenCalledTimes(1);
    expect(eventAssociationUpdate).toHaveBeenCalledWith(
      expect.objectContaining({
        data: expect.objectContaining({ processedAt: expect.any(Date) }),
      }),
    );
  });

  it("attaches a ready episode asset to the episode and not the parent series", async () => {
    const mux = gateway();
    mux.getDirectUpload.mockResolvedValueOnce({
      state: "asset_created",
      assetId: "asset-safe-id",
    });
    mux.getAsset.mockResolvedValueOnce({
      state: "ready",
      assetId: "asset-safe-id",
      playbackIds: [{ id: "signed-episode-id", policy: "signed" }],
    });
    const episodeUpdate = vi.fn().mockResolvedValue({});
    const titleUpdate = vi.fn();
    const episodeJob = reconcilableJob("PROCESSING", { episodeId });
    const prisma = {
      mediaIngestionJob: { findUnique: vi.fn().mockResolvedValue(episodeJob) },
      $transaction: vi.fn(async (operation: (tx: unknown) => unknown) =>
        operation({
          mediaIngestionJob: {
            findUnique: vi.fn().mockResolvedValue(episodeJob),
            update: vi
              .fn()
              .mockResolvedValue({ ...safeJob("READY"), episodeId }),
          },
          catalogueEpisode: {
            findFirst: vi.fn().mockResolvedValue({ id: episodeId }),
            update: episodeUpdate,
          },
          catalogueTitle: { update: titleUpdate },
          adminAuditEvent: { create: vi.fn().mockResolvedValue({}) },
        }),
      ),
    } as unknown as PrismaService;
    const service = new MediaIngestionService(prisma, mux, verifier);

    await service.detail(contentAdmin, ingestionId);

    expect(episodeUpdate).toHaveBeenCalledWith({
      where: { id: episodeId },
      data: {
        playbackProvider: "MUX",
        protectedPlaybackRef: "signed-episode-id",
      },
    });
    expect(titleUpdate).not.toHaveBeenCalled();
  });

  it("reconciles a ready text-track webhook by caption passthrough idempotently", async () => {
    const mux = gateway();
    const updateMany = vi.fn().mockResolvedValue({ count: 1 });
    const eventUpdate = vi.fn().mockResolvedValue({});
    const tx = {
      muxWebhookEvent: {
        create: vi.fn().mockResolvedValue({ id: "webhook-row" }),
        update: eventUpdate,
      },
      captionTrack: {
        findUnique: vi.fn().mockResolvedValue({
          mediaIngestionJob: {
            id: ingestionId,
            titleId,
            createdById: contentAdmin.id,
            state: "READY",
            muxUploadId: "mux-upload-safe-id",
            muxAssetId: "asset-safe-id",
          },
        }),
        updateMany,
      },
    };
    const prisma = {
      $transaction: vi.fn(async (callback: (value: unknown) => unknown) =>
        callback(tx),
      ),
    } as unknown as PrismaService;
    const service = new MediaIngestionService(prisma, mux, verifier);
    const captionId = "50000000-0000-4000-8000-000000000001";
    const body = Buffer.from(
      JSON.stringify({
        id: "event-caption-ready",
        type: "video.asset.track.ready",
        data: {
          id: "mux-caption-track-safe",
          asset_id: "asset-safe-id",
          passthrough: captionId,
        },
      }),
    );

    await service.acceptWebhook(body, "verified-by-test-double");

    expect(updateMany).toHaveBeenCalledWith({
      where: {
        mediaIngestionJobId: ingestionId,
        OR: [{ muxTrackId: "mux-caption-track-safe" }, { id: captionId }],
      },
      data: { muxTrackId: "mux-caption-track-safe", status: "READY" },
    });
    expect(eventUpdate).toHaveBeenCalledWith(
      expect.objectContaining({ data: { ingestionJobId: ingestionId } }),
    );
  });

  it("drops replayed webhook event IDs idempotently", async () => {
    const mux = gateway();
    const prisma = {
      $transaction: vi.fn().mockRejectedValue({
        code: "P2002",
        meta: { target: ["mux_event_id"] },
      }),
    } as unknown as PrismaService;
    const service = new MediaIngestionService(prisma, mux, verifier);
    const body = Buffer.from(
      JSON.stringify({
        id: "event-duplicate",
        type: "video.asset.ready",
        data: {},
      }),
    );

    await expect(
      service.acceptWebhook(body, "verified-by-test-double"),
    ).resolves.toEqual({
      received: true,
      duplicate: true,
    });
  });
});
