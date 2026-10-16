import { createHash } from "node:crypto";

import { Inject, Injectable, Logger } from "@nestjs/common";

import { ApiHttpException } from "../../common/http/api-http.exception.js";
import {
  Prisma,
  type MediaIngestionState,
} from "../../generated/prisma/client.js";
import { PrismaService } from "../../prisma/prisma.service.js";
import {
  activeMediaIngestionStates,
  type MediaUploadSession,
  type MuxWebhookEnvelope,
  type SafeMediaIngestionJob,
} from "../domain/media-ingestion.models.js";
import {
  MUX_INGESTION_GATEWAY,
  type MuxIngestionGateway,
} from "../domain/media-ingestion.ports.js";
import {
  hasAdminCapability,
  type AdminIdentity,
} from "../domain/admin.models.js";
import { MuxWebhookVerifier } from "../infrastructure/mux-webhook.verifier.js";

const safeJobSelect = {
  id: true,
  titleId: true,
  episodeId: true,
  state: true,
  uploadUrlExpiresAt: true,
  lastErrorCode: true,
  lastErrorMessage: true,
  createdAt: true,
  updatedAt: true,
} satisfies Prisma.MediaIngestionJobSelect;

type SafeJobRecord = Prisma.MediaIngestionJobGetPayload<{
  select: typeof safeJobSelect;
}>;

const reconcilableJobSelect = {
  ...safeJobSelect,
  createdById: true,
  muxUploadId: true,
  muxAssetId: true,
} satisfies Prisma.MediaIngestionJobSelect;

type ReconcilableJobRecord = Prisma.MediaIngestionJobGetPayload<{
  select: typeof reconcilableJobSelect;
}>;

type InternalJob = {
  id: string;
  titleId: string;
  episodeId: string | null;
  createdById: string;
  state: MediaIngestionState;
  muxUploadId: string | null;
  muxAssetId: string | null;
};

@Injectable()
export class MediaIngestionService {
  private readonly logger = new Logger(MediaIngestionService.name);

  constructor(
    private readonly prisma: PrismaService,
    @Inject(MUX_INGESTION_GATEWAY)
    private readonly mux: MuxIngestionGateway,
    private readonly webhookVerifier: MuxWebhookVerifier,
  ) {}

  async create(
    actor: AdminIdentity,
    titleId: string,
  ): Promise<MediaUploadSession> {
    this.requireIngestion(actor);
    return this.createUpload(actor, titleId);
  }

  async createEpisode(
    actor: AdminIdentity,
    titleId: string,
    seasonId: string,
    episodeId: string,
  ): Promise<MediaUploadSession> {
    this.requireIngestion(actor);
    return this.createUpload(actor, titleId, { seasonId, episodeId });
  }

  async current(
    actor: AdminIdentity,
    titleId: string,
  ): Promise<SafeMediaIngestionJob | null> {
    this.requireIngestion(actor);
    const title = await this.prisma.catalogueTitle.findUnique({
      where: { id: titleId },
      select: { id: true },
    });
    if (!title) this.notFound();

    const job = await this.prisma.mediaIngestionJob.findFirst({
      where: { titleId, episodeId: null },
      orderBy: [{ createdAt: "desc" }, { id: "desc" }],
      select: reconcilableJobSelect,
    });
    return job ? this.reconcileWithMux(actor, job) : null;
  }

  async currentEpisode(
    actor: AdminIdentity,
    titleId: string,
    seasonId: string,
    episodeId: string,
  ): Promise<SafeMediaIngestionJob | null> {
    this.requireIngestion(actor);
    await this.assertEpisodeTarget(
      this.prisma,
      titleId,
      seasonId,
      episodeId,
      false,
    );
    const job = await this.prisma.mediaIngestionJob.findFirst({
      where: { titleId, episodeId },
      orderBy: [{ createdAt: "desc" }, { id: "desc" }],
      select: reconcilableJobSelect,
    });
    return job ? this.reconcileWithMux(actor, job) : null;
  }

  async detail(
    actor: AdminIdentity,
    ingestionId: string,
  ): Promise<SafeMediaIngestionJob> {
    this.requireIngestion(actor);
    const job = await this.prisma.mediaIngestionJob.findUnique({
      where: { id: ingestionId },
      select: reconcilableJobSelect,
    });
    if (!job) this.notFound();
    return this.reconcileWithMux(actor, job);
  }

  async markUploading(
    actor: AdminIdentity,
    ingestionId: string,
  ): Promise<SafeMediaIngestionJob> {
    this.requireIngestion(actor);
    const now = new Date();
    return this.prisma.$transaction(async (tx) => {
      const job = await this.ownedJob(tx, actor, ingestionId);
      if (job.state !== "CREATED") {
        this.conflict("The upload cannot start from its current state.");
      }
      if (!job.muxUploadId) {
        this.conflict("The secure upload session is not ready yet.");
      }
      const updated = await tx.mediaIngestionJob.update({
        where: { id: job.id },
        data: { state: "UPLOADING", uploadStartedAt: now },
        select: safeJobSelect,
      });
      await this.audit(tx, actor.id, job.titleId, "MEDIA_UPLOAD_STARTED", {
        ingestionJobId: job.id,
      });
      return this.safeJob(updated);
    });
  }

  async reportUploadFailed(
    actor: AdminIdentity,
    ingestionId: string,
  ): Promise<SafeMediaIngestionJob> {
    this.requireIngestion(actor);
    return this.prisma.$transaction(async (tx) => {
      const job = await this.ownedJob(tx, actor, ingestionId);
      if (!["CREATED", "UPLOADING"].includes(job.state)) {
        this.conflict("The upload cannot be failed from its current state.");
      }
      const updated = await tx.mediaIngestionJob.update({
        where: { id: job.id },
        data: {
          state: "FAILED",
          failedAt: new Date(),
          lastErrorCode: "CLIENT_UPLOAD_FAILED",
          lastErrorMessage: "The video upload did not complete.",
        },
        select: safeJobSelect,
      });
      await this.audit(tx, actor.id, job.titleId, "MEDIA_INGESTION_FAILED", {
        ingestionJobId: job.id,
        stage: "CLIENT_UPLOAD",
      });
      return this.safeJob(updated);
    });
  }

  async cancel(
    actor: AdminIdentity,
    ingestionId: string,
  ): Promise<SafeMediaIngestionJob> {
    this.requireIngestion(actor);
    const job = await this.prisma.mediaIngestionJob.findUnique({
      where: { id: ingestionId },
      select: {
        id: true,
        titleId: true,
        createdById: true,
        state: true,
        muxUploadId: true,
      },
    });
    if (!job) this.notFound();
    this.requireOwner(actor, job.createdById);
    if (!["CREATED", "UPLOADING"].includes(job.state)) {
      this.conflict("Only a waiting or active upload can be cancelled.");
    }
    if (!job.muxUploadId) {
      this.conflict("The secure upload session is not ready yet.");
    }

    let remoteCancellationConfirmed = true;

    try {
      await this.mux.cancelDirectUpload(job.muxUploadId);
    } catch {
      // The browser upload has already been stopped locally.
      // Mux only allows remote cancellation while a Direct Upload
      // is still waiting, so an active/expired upload may reject this.
      // We still terminate the TOBY TV ingestion job locally so that
      // the administrator can safely retry with a fresh upload session.
      remoteCancellationConfirmed = false;
    }

    return this.prisma.$transaction(async (tx) => {
      const fresh = await tx.mediaIngestionJob.findUnique({
        where: { id: job.id },
        select: { state: true },
      });
      if (!fresh) this.notFound();
      if (!["CREATED", "UPLOADING"].includes(fresh.state)) {
        this.conflict(
          "The upload changed state while cancellation was in progress.",
        );
      }
      const updated = await tx.mediaIngestionJob.update({
        where: { id: job.id },
        data: {
          state: "CANCELLED",
          cancelledAt: new Date(),
          ...(remoteCancellationConfirmed
            ? { lastErrorCode: null, lastErrorMessage: null }
            : {
                lastErrorCode: "REMOTE_CANCEL_UNCONFIRMED",
                lastErrorMessage:
                  "The local ingestion was cancelled, but Mux cancellation could not be confirmed.",
              }),
        },
        select: safeJobSelect,
      });
      await this.audit(tx, actor.id, job.titleId, "MEDIA_INGESTION_CANCELLED", {
        ingestionJobId: job.id,
        remoteCancellationConfirmed,
      });
      return this.safeJob(updated);
    });
  }

  async retry(
    actor: AdminIdentity,
    ingestionId: string,
  ): Promise<MediaUploadSession> {
    this.requireIngestion(actor);
    const job = await this.prisma.mediaIngestionJob.findUnique({
      where: { id: ingestionId },
      select: {
        id: true,
        titleId: true,
        episodeId: true,
        createdById: true,
        state: true,
      },
    });
    if (!job) this.notFound();
    this.requireOwner(actor, job.createdById);
    if (!["FAILED", "CANCELLED"].includes(job.state)) {
      this.conflict("Only a failed or cancelled ingestion can be retried.");
    }

    await this.prisma.adminAuditEvent.create({
      data: {
        actorAdminId: actor.id,
        action: "MEDIA_INGESTION_RETRY_REQUESTED",
        entityType: "CATALOGUE_TITLE",
        entityId: job.titleId,
        details: { ingestionJobId: job.id },
      },
    });
    return this.createUpload(
      actor,
      job.titleId,
      job.episodeId ? { episodeId: job.episodeId } : undefined,
    );
  }

  async acceptWebhook(
    rawBody: Buffer,
    signatureHeader: string | undefined,
  ): Promise<{ received: true; duplicate: boolean }> {
    this.webhookVerifier.verify(rawBody, signatureHeader);

    let event: MuxWebhookEnvelope;
    try {
      event = JSON.parse(rawBody.toString("utf8")) as MuxWebhookEnvelope;
    } catch {
      throw new ApiHttpException(
        "INVALID_WEBHOOK",
        "The webhook payload is invalid.",
        400,
      );
    }
    if (!this.validEventEnvelope(event)) {
      throw new ApiHttpException(
        "INVALID_WEBHOOK",
        "The webhook payload is invalid.",
        400,
      );
    }

    const payloadSha256 = createHash("sha256").update(rawBody).digest("hex");
    try {
      await this.prisma.$transaction(async (tx) => {
        const record = await tx.muxWebhookEvent.create({
          data: {
            muxEventId: event.id,
            eventType: event.type,
            payloadSha256,
            muxCreatedAt: this.eventCreatedAt(event),
          },
          select: { id: true },
        });

        const job = await this.resolveWebhookJob(tx, event);
        if (job) {
          await tx.muxWebhookEvent.update({
            where: { id: record.id },
            data: { ingestionJobId: job.id },
          });
          await this.applyWebhookEvent(tx, job, event);
        }

        await tx.muxWebhookEvent.update({
          where: { id: record.id },
          data: { processedAt: new Date() },
        });
      });
      return { received: true, duplicate: false };
    } catch (error) {
      if (this.isWebhookReplay(error)) {
        return { received: true, duplicate: true };
      }
      throw error;
    }
  }

  private async reconcileWithMux(
    actor: AdminIdentity,
    job: ReconcilableJobRecord,
  ): Promise<SafeMediaIngestionJob> {
    if (this.isTerminal(job.state) || !job.muxUploadId) {
      return this.safeJob(job);
    }

    let upload;
    try {
      upload = await this.mux.getDirectUpload(job.muxUploadId);
    } catch {
      this.logger.warn(
        "Mux ingestion reconciliation could not retrieve upload status.",
      );
      if (this.isExpiredBrowserUpload(job)) {
        return this.transitionToFailure(
          actor,
          job,
          "STALE_UPLOAD_STATUS_UNAVAILABLE",
          "The interrupted upload could not be recovered. Select the file and retry.",
          "STATUS_RECONCILIATION",
        );
      }
      throw new ApiHttpException(
        "MEDIA_STATUS_UNAVAILABLE",
        "Media status is temporarily unavailable. Try again.",
        503,
      );
    }

    if (upload.state === "waiting") {
      this.logReconciliation(job, null, "upload:waiting", job.state);
      return this.safeJob(job);
    }
    if (upload.state === "timed_out") {
      this.logReconciliation(job, null, "upload:timed_out", "FAILED");
      return this.transitionToFailure(
        actor,
        job,
        "MUX_UPLOAD_TIMED_OUT",
        "The secure upload session expired before the video completed. Select the file and retry.",
        "UPLOAD",
      );
    }
    if (upload.state === "errored") {
      this.logReconciliation(job, null, "upload:errored", "FAILED");
      return this.transitionToFailure(
        actor,
        job,
        "MUX_UPLOAD_ERRORED",
        "Mux could not accept the uploaded media. Select the file and retry.",
        "UPLOAD",
      );
    }
    if (upload.state === "cancelled") {
      this.logReconciliation(job, null, "upload:cancelled", "CANCELLED");
      return this.transitionToCancelled(actor, job, true);
    }

    if (!upload.assetId) {
      this.logReconciliation(job, null, "upload:asset_created", "FAILED");
      return this.transitionToFailure(
        actor,
        job,
        "MUX_ASSET_REFERENCE_MISSING",
        "Mux accepted the upload but did not provide a media asset. Retry safely.",
        "PROCESSING",
      );
    }

    let asset;
    try {
      asset = await this.mux.getAsset(upload.assetId);
    } catch {
      this.logger.warn(
        "Mux ingestion reconciliation could not retrieve asset status.",
      );
      throw new ApiHttpException(
        "MEDIA_STATUS_UNAVAILABLE",
        "Media processing status is temporarily unavailable. Try again.",
        503,
      );
    }

    if (asset.state === "preparing") {
      this.logReconciliation(job, asset.assetId, "preparing", "PROCESSING");
      return this.transitionToProcessing(actor, job, asset.assetId);
    }
    if (asset.state === "errored") {
      this.logReconciliation(job, asset.assetId, "errored", "FAILED");
      return this.transitionToFailure(
        actor,
        job,
        "MUX_ASSET_ERRORED",
        "Mux could not process the uploaded media. Select the file and retry.",
        "PROCESSING",
      );
    }

    const protectedPlaybackRef = this.signedPlaybackId(asset.playbackIds);
    if (!protectedPlaybackRef) {
      this.logReconciliation(job, asset.assetId, "ready", "FAILED");
      return this.transitionToFailure(
        actor,
        job,
        "SIGNED_PLAYBACK_MISSING",
        "Secure playback was not provisioned for this asset.",
        "ASSET_READY",
      );
    }
    this.logReconciliation(job, asset.assetId, "ready", "READY");
    return this.transitionToReady(
      actor,
      job,
      asset.assetId,
      protectedPlaybackRef,
    );
  }

  private transitionToFailure(
    actor: AdminIdentity,
    job: ReconcilableJobRecord,
    code: string,
    message: string,
    stage: string,
  ): Promise<SafeMediaIngestionJob> {
    return this.prisma.$transaction(async (tx) => {
      const fresh = await this.reconcilableJob(tx, job.id);
      if (this.isTerminal(fresh.state)) return this.safeJob(fresh);
      const updated = await tx.mediaIngestionJob.update({
        where: { id: fresh.id },
        data: {
          state: "FAILED",
          failedAt: new Date(),
          lastErrorCode: code,
          lastErrorMessage: message,
        },
        select: safeJobSelect,
      });
      await this.audit(tx, actor.id, fresh.titleId, "MEDIA_INGESTION_FAILED", {
        ingestionJobId: fresh.id,
        stage,
        source: "MUX_RECONCILIATION",
        errorCode: code,
      });
      return this.safeJob(updated);
    });
  }

  private transitionToCancelled(
    actor: AdminIdentity,
    job: ReconcilableJobRecord,
    remoteCancellationConfirmed: boolean,
  ): Promise<SafeMediaIngestionJob> {
    return this.prisma.$transaction(async (tx) => {
      const fresh = await this.reconcilableJob(tx, job.id);
      if (this.isTerminal(fresh.state)) return this.safeJob(fresh);
      const updated = await tx.mediaIngestionJob.update({
        where: { id: fresh.id },
        data: {
          state: "CANCELLED",
          cancelledAt: new Date(),
          lastErrorCode: null,
          lastErrorMessage: null,
        },
        select: safeJobSelect,
      });
      await this.audit(
        tx,
        actor.id,
        fresh.titleId,
        "MEDIA_INGESTION_CANCELLED",
        {
          ingestionJobId: fresh.id,
          source: "MUX_RECONCILIATION",
          remoteCancellationConfirmed,
        },
      );
      return this.safeJob(updated);
    });
  }

  private transitionToProcessing(
    actor: AdminIdentity,
    job: ReconcilableJobRecord,
    assetId: string,
  ): Promise<SafeMediaIngestionJob> {
    return this.prisma.$transaction(async (tx) => {
      const fresh = await this.reconcilableJob(tx, job.id);
      if (this.isTerminal(fresh.state)) return this.safeJob(fresh);
      if (fresh.state === "PROCESSING" && fresh.muxAssetId === assetId) {
        return this.safeJob(fresh);
      }
      const updated = await tx.mediaIngestionJob.update({
        where: { id: fresh.id },
        data: {
          state: "PROCESSING",
          muxAssetId: assetId,
          processingAt: fresh.state === "PROCESSING" ? undefined : new Date(),
          lastErrorCode: null,
          lastErrorMessage: null,
        },
        select: safeJobSelect,
      });
      await this.audit(
        tx,
        actor.id,
        fresh.titleId,
        "MEDIA_PROCESSING_STARTED",
        {
          ingestionJobId: fresh.id,
          source: "MUX_RECONCILIATION",
        },
      );
      return this.safeJob(updated);
    });
  }

  private transitionToReady(
    actor: AdminIdentity,
    job: ReconcilableJobRecord,
    assetId: string,
    protectedPlaybackRef: string,
  ): Promise<SafeMediaIngestionJob> {
    return this.prisma.$transaction(async (tx) => {
      const fresh = await this.reconcilableJob(tx, job.id);
      if (this.isTerminal(fresh.state)) return this.safeJob(fresh);
      const updated = await tx.mediaIngestionJob.update({
        where: { id: fresh.id },
        data: {
          state: "READY",
          muxAssetId: assetId,
          protectedPlaybackRef,
          readyAt: new Date(),
          lastErrorCode: null,
          lastErrorMessage: null,
        },
        select: safeJobSelect,
      });
      await this.attachPlayback(tx, fresh, protectedPlaybackRef);
      await this.audit(tx, actor.id, fresh.titleId, "MEDIA_ATTACHED", {
        ingestionJobId: fresh.id,
        source: "MUX_RECONCILIATION",
      });
      await this.audit(tx, actor.id, fresh.titleId, "MEDIA_INGESTION_READY", {
        ingestionJobId: fresh.id,
        source: "MUX_RECONCILIATION",
      });
      return this.safeJob(updated);
    });
  }

  private async reconcilableJob(
    tx: Prisma.TransactionClient,
    ingestionId: string,
  ): Promise<ReconcilableJobRecord> {
    const job = await tx.mediaIngestionJob.findUnique({
      where: { id: ingestionId },
      select: reconcilableJobSelect,
    });
    if (!job) this.notFound();
    return job;
  }

  private isExpiredBrowserUpload(job: ReconcilableJobRecord): boolean {
    return (
      (job.state === "CREATED" || job.state === "UPLOADING") &&
      job.uploadUrlExpiresAt !== null &&
      job.uploadUrlExpiresAt.getTime() <= Date.now()
    );
  }

  private isTerminal(state: MediaIngestionState): boolean {
    return state === "READY" || state === "FAILED" || state === "CANCELLED";
  }

  private logReconciliation(
    job: ReconcilableJobRecord,
    muxAssetId: string | null,
    muxState: string,
    resultingState: MediaIngestionState | "FAILED" | "CANCELLED",
  ): void {
    this.logger.log(
      `Media ingestion reconciliation job=${job.id} asset=${this.idSuffix(muxAssetId ?? job.muxAssetId)} previous=${job.state} mux=${muxState} resulting=${resultingState}.`,
    );
  }

  private idSuffix(value: string | null): string {
    if (!value) return "none";
    return value.length <= 8 ? value : value.slice(-8);
  }

  private async createUpload(
    actor: AdminIdentity,
    titleId: string,
    target?: { seasonId?: string; episodeId: string },
  ): Promise<MediaUploadSession> {
    const job = await this.createPendingJob(actor, titleId, target);
    try {
      const upload = await this.mux.createDirectUpload({ passthrough: job.id });
      await this.prisma.$transaction(async (tx) => {
        await tx.mediaIngestionJob.update({
          where: { id: job.id },
          data: {
            muxUploadId: upload.uploadId,
            uploadUrlExpiresAt: upload.expiresAt,
          },
        });
        await this.audit(tx, actor.id, titleId, "MEDIA_UPLOAD_URL_ISSUED", {
          ingestionJobId: job.id,
        });
      });
      return {
        ingestionId: job.id,
        state: "CREATED",
        uploadId: upload.uploadId,
        uploadUrl: upload.uploadUrl,
        uploadExpiresAt: upload.expiresAt,
      };
    } catch (error) {
      if (error instanceof ApiHttpException) throw error;
      await this.markProvisioningFailed(actor, job.id, titleId);
      throw new ApiHttpException(
        "MEDIA_UPLOAD_SESSION_FAILED",
        "A secure upload session could not be created. Try again later.",
        503,
      );
    }
  }

  private async createPendingJob(
    actor: AdminIdentity,
    titleId: string,
    target?: { seasonId?: string; episodeId: string },
  ) {
    try {
      return await this.prisma.$transaction(async (tx) => {
        const title = await tx.catalogueTitle.findUnique({
          where: { id: titleId },
          select: { id: true, kind: true, publicationState: true },
        });
        if (!title) this.notFound();
        if (target) {
          await this.assertEpisodeTarget(
            tx,
            titleId,
            target.seasonId,
            target.episodeId,
          );
        } else if (title.kind !== "MOVIE") {
          this.conflict("Series media must be uploaded to an episode.");
        } else if (!["DRAFT", "APPROVED"].includes(title.publicationState)) {
          this.conflict(
            "Media can only be ingested for a draft or approved catalogue title.",
          );
        }

        const active = await tx.mediaIngestionJob.findFirst({
          where: {
            titleId,
            episodeId: target?.episodeId ?? null,
            state: { in: [...activeMediaIngestionStates] },
          },
          select: { id: true },
        });
        if (active) {
          throw new ApiHttpException(
            "ACTIVE_INGESTION_EXISTS",
            target
              ? "This episode already has an active media ingestion."
              : "This title already has an active media ingestion.",
            409,
          );
        }

        const created = await tx.mediaIngestionJob.create({
          data: {
            titleId,
            episodeId: target?.episodeId,
            createdById: actor.id,
          },
          select: { id: true, titleId: true, episodeId: true },
        });
        await this.audit(tx, actor.id, titleId, "MEDIA_INGESTION_CREATED", {
          ingestionJobId: created.id,
        });
        return created;
      });
    } catch (error) {
      if (this.isUniqueViolation(error)) {
        throw new ApiHttpException(
          "ACTIVE_INGESTION_EXISTS",
          target
            ? "This episode already has an active media ingestion."
            : "This title already has an active media ingestion.",
          409,
        );
      }
      throw error;
    }
  }

  private async markProvisioningFailed(
    actor: AdminIdentity,
    ingestionId: string,
    titleId: string,
  ): Promise<void> {
    try {
      await this.prisma.$transaction(async (tx) => {
        await tx.mediaIngestionJob.update({
          where: { id: ingestionId },
          data: {
            state: "FAILED",
            failedAt: new Date(),
            lastErrorCode: "UPLOAD_SESSION_PROVISIONING_FAILED",
            lastErrorMessage: "A secure upload session could not be created.",
          },
        });
        await this.audit(tx, actor.id, titleId, "MEDIA_INGESTION_FAILED", {
          ingestionJobId: ingestionId,
          stage: "UPLOAD_SESSION_PROVISIONING",
        });
      });
    } catch (error) {
      this.logger.error(
        "Failed to record media-ingestion provisioning failure.",
        error,
      );
    }
  }

  private async applyWebhookEvent(
    tx: Prisma.TransactionClient,
    job: InternalJob,
    event: MuxWebhookEnvelope,
  ): Promise<void> {
    if (event.type.startsWith("video.asset.track.")) {
      const data = event.data ?? {};
      const muxTrackId = this.stringValue(data.id);
      const passthrough = this.stringValue(data.passthrough);
      const status =
        event.type === "video.asset.track.ready"
          ? "READY"
          : event.type === "video.asset.track.errored" ||
              event.type === "video.asset.track.deleted"
            ? "ERRORED"
            : "PREPARING";
      if (muxTrackId || passthrough) {
        await tx.captionTrack.updateMany({
          where: {
            mediaIngestionJobId: job.id,
            OR: [
              ...(muxTrackId ? [{ muxTrackId }] : []),
              ...(passthrough ? [{ id: passthrough }] : []),
            ],
          },
          data: {
            ...(muxTrackId ? { muxTrackId } : {}),
            status,
          },
        });
      }
      return;
    }

    // Mux documents that webhook events can arrive out of order. Once an
    // ingestion is terminal, never let an older/different event regress it or
    // attach media after an administrator has cancelled/retried the job.
    if (["READY", "FAILED", "CANCELLED"].includes(job.state)) return;

    const data = event.data ?? {};
    const now = new Date();
    if (event.type === "video.upload.asset_created") {
      const assetId = this.stringValue(data.asset_id);
      await tx.mediaIngestionJob.update({
        where: { id: job.id },
        data: {
          state: "PROCESSING",
          ...(assetId ? { muxAssetId: assetId } : {}),
          processingAt: job.state === "PROCESSING" ? undefined : now,
          lastErrorCode: null,
          lastErrorMessage: null,
        },
      });
      if (job.state !== "PROCESSING") {
        await this.webhookAudit(tx, job, event, "MEDIA_PROCESSING_STARTED");
      }
      return;
    }

    if (event.type === "video.asset.created") {
      const assetId = this.stringValue(data.id);
      await tx.mediaIngestionJob.update({
        where: { id: job.id },
        data: {
          state: "PROCESSING",
          ...(assetId ? { muxAssetId: assetId } : {}),
          processingAt: job.state === "PROCESSING" ? undefined : now,
          lastErrorCode: null,
          lastErrorMessage: null,
        },
      });
      if (job.state !== "PROCESSING") {
        await this.webhookAudit(tx, job, event, "MEDIA_PROCESSING_STARTED");
      }
      return;
    }

    if (event.type === "video.asset.ready") {
      const assetId = this.stringValue(data.id) ?? job.muxAssetId;
      const protectedPlaybackRef = this.signedPlaybackId(data.playback_ids);
      if (!assetId || !protectedPlaybackRef) {
        await tx.mediaIngestionJob.update({
          where: { id: job.id },
          data: {
            state: "FAILED",
            failedAt: now,
            lastErrorCode: "SIGNED_PLAYBACK_MISSING",
            lastErrorMessage:
              "Secure playback was not provisioned for this asset.",
          },
        });
        await this.webhookAudit(tx, job, event, "MEDIA_INGESTION_FAILED", {
          stage: "ASSET_READY",
        });
        return;
      }

      await tx.mediaIngestionJob.update({
        where: { id: job.id },
        data: {
          state: "READY",
          muxAssetId: assetId,
          protectedPlaybackRef,
          readyAt: now,
          lastErrorCode: null,
          lastErrorMessage: null,
        },
      });
      await this.attachPlayback(tx, job, protectedPlaybackRef);
      await this.webhookAudit(tx, job, event, "MEDIA_ATTACHED");
      await this.webhookAudit(tx, job, event, "MEDIA_INGESTION_READY");
      return;
    }

    if (
      event.type === "video.asset.errored" ||
      event.type === "video.upload.errored"
    ) {
      await tx.mediaIngestionJob.update({
        where: { id: job.id },
        data: {
          state: "FAILED",
          failedAt: now,
          lastErrorCode:
            event.type === "video.asset.errored"
              ? "MUX_ASSET_ERRORED"
              : "MUX_UPLOAD_ERRORED",
          lastErrorMessage: "Mux could not process the uploaded media.",
        },
      });
      await this.webhookAudit(tx, job, event, "MEDIA_INGESTION_FAILED", {
        stage: event.type === "video.asset.errored" ? "PROCESSING" : "UPLOAD",
      });
      return;
    }

    if (event.type === "video.upload.cancelled") {
      if (job.state !== "READY") {
        await tx.mediaIngestionJob.update({
          where: { id: job.id },
          data: { state: "CANCELLED", cancelledAt: now },
        });
        await this.webhookAudit(tx, job, event, "MEDIA_INGESTION_CANCELLED");
      }
    }
  }

  private async resolveWebhookJob(
    tx: Prisma.TransactionClient,
    event: MuxWebhookEnvelope,
  ): Promise<InternalJob | null> {
    const data = event.data ?? {};
    const select = {
      id: true,
      titleId: true,
      episodeId: true,
      createdById: true,
      state: true,
      muxUploadId: true,
      muxAssetId: true,
    } satisfies Prisma.MediaIngestionJobSelect;

    if (event.type.startsWith("video.asset.track.")) {
      const captionPassthrough = this.stringValue(data.passthrough);
      if (captionPassthrough && this.uuid(captionPassthrough)) {
        const caption = await tx.captionTrack.findUnique({
          where: { id: captionPassthrough },
          select: { mediaIngestionJob: { select } },
        });
        if (caption?.mediaIngestionJob) return caption.mediaIngestionJob;
      }
      const muxTrackId = this.stringValue(data.id);
      if (muxTrackId) {
        const caption = await tx.captionTrack.findUnique({
          where: { muxTrackId },
          select: { mediaIngestionJob: { select } },
        });
        if (caption?.mediaIngestionJob) return caption.mediaIngestionJob;
      }
      const muxAssetId = this.stringValue(data.asset_id);
      if (muxAssetId) {
        return tx.mediaIngestionJob.findUnique({
          where: { muxAssetId },
          select,
        });
      }
      return null;
    }

    const passthrough = this.webhookPassthrough(data);
    if (passthrough && this.uuid(passthrough)) {
      const job = await tx.mediaIngestionJob.findUnique({
        where: { id: passthrough },
        select,
      });
      if (job && this.webhookReferencesMatch(job, event)) return job;
    }

    const uploadId = event.type.startsWith("video.upload.")
      ? this.stringValue(data.id)
      : this.stringValue(data.upload_id);
    if (uploadId) {
      const job = await tx.mediaIngestionJob.findUnique({
        where: { muxUploadId: uploadId },
        select,
      });
      if (job && this.webhookReferencesMatch(job, event)) return job;
    }

    if (event.type.startsWith("video.asset.")) {
      const assetId = this.stringValue(data.id);
      if (assetId) {
        const job = await tx.mediaIngestionJob.findUnique({
          where: { muxAssetId: assetId },
          select,
        });
        if (job && this.webhookReferencesMatch(job, event)) return job;
      }
    }
    return null;
  }

  private webhookPassthrough(data: Record<string, unknown>): string | null {
    const direct = this.stringValue(data.passthrough);
    if (direct) return direct;
    const settings = data.new_asset_settings;
    if (!settings || typeof settings !== "object" || Array.isArray(settings)) {
      return null;
    }
    return this.stringValue((settings as Record<string, unknown>).passthrough);
  }

  private webhookReferencesMatch(
    job: InternalJob,
    event: MuxWebhookEnvelope,
  ): boolean {
    const data = event.data ?? {};
    const uploadId = event.type.startsWith("video.upload.")
      ? this.stringValue(data.id)
      : this.stringValue(data.upload_id);
    if (job.muxUploadId && uploadId && job.muxUploadId !== uploadId) {
      return false;
    }

    const assetId = event.type.startsWith("video.asset.track.")
      ? this.stringValue(data.asset_id)
      : event.type.startsWith("video.asset.")
        ? this.stringValue(data.id)
        : this.stringValue(data.asset_id);
    if (job.muxAssetId && assetId && job.muxAssetId !== assetId) {
      return false;
    }
    return true;
  }

  private async ownedJob(
    tx: Prisma.TransactionClient,
    actor: AdminIdentity,
    ingestionId: string,
  ): Promise<InternalJob> {
    const job = await tx.mediaIngestionJob.findUnique({
      where: { id: ingestionId },
      select: {
        id: true,
        titleId: true,
        episodeId: true,
        createdById: true,
        state: true,
        muxUploadId: true,
        muxAssetId: true,
      },
    });
    if (!job) this.notFound();
    this.requireOwner(actor, job.createdById);
    return job;
  }

  private webhookAudit(
    tx: Prisma.TransactionClient,
    job: InternalJob,
    event: MuxWebhookEnvelope,
    action: string,
    details: Prisma.InputJsonObject = {},
  ) {
    return this.audit(tx, job.createdById, job.titleId, action, {
      ...details,
      ingestionJobId: job.id,
      source: "MUX_WEBHOOK",
      eventType: event.type,
    });
  }

  private audit(
    tx: Prisma.TransactionClient,
    actorAdminId: string,
    titleId: string,
    action: string,
    details: Prisma.InputJsonObject = {},
  ) {
    return tx.adminAuditEvent.create({
      data: {
        actorAdminId,
        action,
        entityType: "CATALOGUE_TITLE",
        entityId: titleId,
        details,
      },
    });
  }

  private async assertEpisodeTarget(
    db: PrismaService | Prisma.TransactionClient,
    titleId: string,
    seasonId: string | undefined,
    episodeId: string,
    requireIngestible = true,
  ): Promise<void> {
    const episode = await db.catalogueEpisode.findFirst({
      where: {
        id: episodeId,
        ...(seasonId ? { seasonId } : {}),
        season: {
          ...(seasonId ? { id: seasonId } : {}),
          seriesId: titleId,
          series: { kind: "SERIES" },
        },
      },
      select: {
        id: true,
        publicationState: true,
        season: {
          select: {
            publicationState: true,
            series: { select: { publicationState: true } },
          },
        },
      },
    });
    if (!episode) this.notFound();
    if (
      requireIngestible &&
      !["DRAFT", "APPROVED", "UNPUBLISHED"].includes(episode.publicationState)
    ) {
      this.conflict(
        "Media can only be ingested for a draft, approved, or unpublished episode.",
      );
    }
    if (
      requireIngestible &&
      (episode.season.publicationState === "ARCHIVED" ||
        episode.season.series.publicationState === "ARCHIVED")
    ) {
      this.conflict(
        "Media cannot be ingested for an episode in an archived series or season.",
      );
    }
  }

  private async attachPlayback(
    tx: Prisma.TransactionClient,
    job: Pick<InternalJob, "titleId" | "episodeId">,
    protectedPlaybackRef: string,
  ): Promise<void> {
    if (!job.episodeId) {
      const movie = await tx.catalogueTitle.findFirst({
        where: { id: job.titleId, kind: "MOVIE" },
        select: { id: true },
      });
      if (!movie)
        this.conflict("The ingestion target no longer matches a movie.");
      await tx.catalogueTitle.update({
        where: { id: job.titleId },
        data: {
          playbackProvider: "MUX",
          playbackRef: null,
          protectedPlaybackRef,
        },
      });
      return;
    }

    const episode = await tx.catalogueEpisode.findFirst({
      where: {
        id: job.episodeId,
        season: { seriesId: job.titleId, series: { kind: "SERIES" } },
      },
      select: { id: true },
    });
    if (!episode) {
      this.conflict(
        "The ingestion target no longer matches this series episode.",
      );
    }
    await tx.catalogueEpisode.update({
      where: { id: job.episodeId },
      data: { playbackProvider: "MUX", protectedPlaybackRef },
    });
  }

  private safeJob(job: SafeJobRecord): SafeMediaIngestionJob {
    return {
      id: job.id,
      titleId: job.titleId,
      episodeId: job.episodeId,
      state: job.state,
      uploadExpiresAt: job.uploadUrlExpiresAt,
      lastErrorCode: job.lastErrorCode,
      lastErrorMessage: job.lastErrorMessage,
      createdAt: job.createdAt,
      updatedAt: job.updatedAt,
    };
  }

  private requireIngestion(actor: AdminIdentity): void {
    if (!hasAdminCapability(actor.role, "INGEST_MEDIA")) {
      throw new ApiHttpException(
        "FORBIDDEN",
        "You do not have permission to perform this action.",
        403,
      );
    }
  }

  private requireOwner(actor: AdminIdentity, createdById: string): void {
    if (actor.role !== "SUPER_ADMIN" && actor.id !== createdById) {
      throw new ApiHttpException(
        "FORBIDDEN",
        "You do not have permission to perform this action.",
        403,
      );
    }
  }

  private validEventEnvelope(event: MuxWebhookEnvelope): boolean {
    return Boolean(
      event &&
      typeof event.id === "string" &&
      event.id.length > 0 &&
      event.id.length <= 255 &&
      typeof event.type === "string" &&
      event.type.length > 0 &&
      event.type.length <= 120 &&
      (!event.data || typeof event.data === "object"),
    );
  }

  private eventCreatedAt(event: MuxWebhookEnvelope): Date | null {
    if (!event.created_at) return null;
    const date = new Date(event.created_at);
    return Number.isNaN(date.getTime()) ? null : date;
  }

  private signedPlaybackId(value: unknown): string | null {
    if (!Array.isArray(value)) return null;
    for (const item of value) {
      if (!item || typeof item !== "object") continue;
      const record = item as Record<string, unknown>;
      if (
        record.policy === "signed" &&
        typeof record.id === "string" &&
        record.id
      ) {
        return record.id;
      }
    }
    return null;
  }

  private stringValue(value: unknown): string | null {
    return typeof value === "string" && value.length > 0 ? value : null;
  }

  private uuid(value: string): boolean {
    return /^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(
      value,
    );
  }

  private isUniqueViolation(error: unknown): boolean {
    if (error instanceof Prisma.PrismaClientKnownRequestError) {
      return error.code === "P2002";
    }
    return Boolean(
      error &&
      typeof error === "object" &&
      "code" in error &&
      (error as { code?: unknown }).code === "P2002",
    );
  }

  private isWebhookReplay(error: unknown): boolean {
    if (!this.isUniqueViolation(error) || !error || typeof error !== "object") {
      return false;
    }
    if (!("meta" in error)) return false;
    const target = (error as { meta?: { target?: unknown } }).meta?.target;
    const values = Array.isArray(target)
      ? target.map(String)
      : [String(target ?? "")];
    return values.some(
      (value) => value.includes("mux_event_id") || value.includes("muxEventId"),
    );
  }

  private notFound(): never {
    throw new ApiHttpException(
      "NOT_FOUND",
      "The requested resource was not found.",
      404,
    );
  }

  private conflict(message: string): never {
    throw new ApiHttpException("INVALID_STATE", message, 409);
  }
}
