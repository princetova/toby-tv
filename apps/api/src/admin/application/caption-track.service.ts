import { randomUUID } from 'node:crypto';

import { Inject, Injectable, Logger } from '@nestjs/common';

import { ApiHttpException } from '../../common/http/api-http.exception.js';
import { APP_CONFIG, type AppConfig } from '../../config/app-config.js';
import { Prisma, type CaptionTrackStatus } from '../../generated/prisma/client.js';
import { PrismaService } from '../../prisma/prisma.service.js';
import {
  subtitleLanguages,
  type CaptionUploadSession,
  type SafeCaptionTrack,
  type SubtitleLanguageCode,
} from '../domain/caption-track.models.js';
import {
  CAPTION_STORAGE,
  type CaptionMimeType,
  type CaptionStorage,
} from '../domain/caption-storage.port.js';
import {
  currentReadyEpisodeMediaWhere,
  currentReadyMovieMediaWhere,
} from '../domain/media-ingestion.models.js';
import {
  MUX_INGESTION_GATEWAY,
  type MuxIngestionGateway,
  type MuxTextTrack,
} from '../domain/media-ingestion.ports.js';
import { hasAdminCapability, type AdminIdentity } from '../domain/admin.models.js';

const maxCaptionBytes = 2 * 1024 * 1024;
const muxReadTtl = 15 * 60 * 1000;

const safeSelect = {
  id: true,
  mediaIngestionJobId: true,
  languageCode: true,
  displayLabel: true,
  status: true,
  replacementStatus: true,
  createdAt: true,
  updatedAt: true,
} satisfies Prisma.CaptionTrackSelect;

type SafeRecord = Prisma.CaptionTrackGetPayload<{ select: typeof safeSelect }>;

type CaptionTarget =
  | { readonly kind: 'MOVIE'; readonly titleId: string }
  | {
      readonly kind: 'EPISODE';
      readonly titleId: string;
      readonly seasonId: string;
      readonly episodeId: string;
    };

@Injectable()
export class CaptionTrackService {
  private readonly logger = new Logger(CaptionTrackService.name);

  constructor(
    private readonly prisma: PrismaService,
    @Inject(MUX_INGESTION_GATEWAY) private readonly mux: MuxIngestionGateway,
    @Inject(CAPTION_STORAGE) private readonly storage: CaptionStorage,
    @Inject(APP_CONFIG) private readonly config: AppConfig,
  ) {}

  async createUploadSession(
    actor: AdminIdentity,
    titleId: string,
    input: {
      languageCode: string;
      fileName: string;
      mimeType: CaptionMimeType;
      fileSizeBytes: number;
    },
  ): Promise<CaptionUploadSession> {
    return this.createUploadSessionFor(actor, { kind: 'MOVIE', titleId }, input);
  }

  async createEpisodeUploadSession(
    actor: AdminIdentity,
    titleId: string,
    seasonId: string,
    episodeId: string,
    input: {
      languageCode: string;
      fileName: string;
      mimeType: CaptionMimeType;
      fileSizeBytes: number;
    },
  ): Promise<CaptionUploadSession> {
    return this.createUploadSessionFor(
      actor,
      { kind: 'EPISODE', titleId, seasonId, episodeId },
      input,
    );
  }

  private async createUploadSessionFor(
    actor: AdminIdentity,
    target: CaptionTarget,
    input: {
      languageCode: string;
      fileName: string;
      mimeType: CaptionMimeType;
      fileSizeBytes: number;
    },
  ): Promise<CaptionUploadSession> {
    this.requireIngestion(actor);
    const languageCode = this.language(input.languageCode);
    this.validateFile(input.fileName, input.mimeType, input.fileSizeBytes);
    const asset = await this.readyAsset(target);
    const extension = input.fileName.toLowerCase().endsWith('.vtt') ? 'vtt' : 'srt';
    const storageKey = `subtitles/pending/${randomUUID()}.${extension}`;
    const expiresAt = new Date(
      Date.now() + this.config.artworkStorage.uploadTokenTtlSeconds * 1000,
    );
    const authorization = await this.storage.createUploadAuthorization({
      enforceContentLength: true,
      storageKey,
      mimeType: input.mimeType,
      fileSizeBytes: input.fileSizeBytes,
      expiresAt,
    });

    let record: SafeRecord;
    try {
      record = await this.prisma.$transaction(async (tx) => {
        const existing = await tx.captionTrack.findUnique({
          where: {
            mediaIngestionJobId_languageCode: {
              mediaIngestionJobId: asset.id,
              languageCode,
            },
          },
          select: { id: true, status: true, createdById: true },
        });
        if (existing && existing.status !== 'ERRORED') {
          throw new ApiHttpException(
            'CAPTION_LANGUAGE_EXISTS',
            'This media asset already has that subtitle language.',
            409,
          );
        }
        if (existing && actor.role !== 'SUPER_ADMIN' && existing.createdById !== actor.id) {
          this.forbidden();
        }
        const data = {
          muxAssetId: asset.muxAssetId,
          languageCode,
          displayLabel: subtitleLanguages[languageCode],
          status: 'UPLOADING' as const,
          source: 'UPLOADED' as const,
          pendingStorageKey: storageKey,
          mimeType: input.mimeType,
          fileSizeBytes: input.fileSizeBytes,
          createdById: actor.id,
        };
        const saved = existing
          ? await tx.captionTrack.update({
              where: { id: existing.id },
              data: { ...data, muxTrackId: null },
              select: safeSelect,
            })
          : await tx.captionTrack.create({
              data: { ...data, mediaIngestionJobId: asset.id },
              select: safeSelect,
            });
        await this.audit(tx, actor.id, target.titleId, 'CAPTION_UPLOAD_SESSION_CREATED', {
          captionTrackId: saved.id,
          languageCode,
          mediaIngestionJobId: asset.id,
        });
        return saved;
      });
    } catch (error) {
      if (error instanceof ApiHttpException) throw error;
      if (this.uniqueViolation(error)) {
        throw new ApiHttpException(
          'CAPTION_LANGUAGE_EXISTS',
          'This media asset already has that subtitle language.',
          409,
        );
      }
      throw error;
    }
    return {
      captionTrack: this.safe(record),
      uploadUrl: authorization.uploadUrl,
      expiresAt,
      requiredHeaders: authorization.requiredHeaders,
    };
  }

  async complete(
    actor: AdminIdentity,
    titleId: string,
    captionTrackId: string,
  ): Promise<SafeCaptionTrack> {
    return this.completeFor(actor, { kind: 'MOVIE', titleId }, captionTrackId);
  }

  async completeEpisodeUpload(
    actor: AdminIdentity,
    titleId: string,
    seasonId: string,
    episodeId: string,
    captionTrackId: string,
  ): Promise<SafeCaptionTrack> {
    return this.completeFor(
      actor,
      { kind: 'EPISODE', titleId, seasonId, episodeId },
      captionTrackId,
    );
  }

  private async completeFor(
    actor: AdminIdentity,
    target: CaptionTarget,
    captionTrackId: string,
  ): Promise<SafeCaptionTrack> {
    this.requireIngestion(actor);
    const asset = await this.readyAsset(target);
    const row = await this.prisma.captionTrack.findFirst({
      where: { id: captionTrackId, mediaIngestionJobId: asset.id },
      select: {
        id: true,
        status: true,
        createdById: true,
        muxAssetId: true,
        muxTrackId: true,
        pendingStorageKey: true,
        mimeType: true,
        fileSizeBytes: true,
        languageCode: true,
        displayLabel: true,
        mediaIngestionJobId: true,
      },
    });
    if (!row) this.notFound();
    if (actor.role !== 'SUPER_ADMIN' && row.createdById !== actor.id) this.forbidden();
    if (row.status === 'READY' || row.status === 'PREPARING') {
      const current = await this.prisma.captionTrack.findUniqueOrThrow({
        where: { id: row.id },
        select: safeSelect,
      });
      return this.safe(current);
    }
    if (!row.pendingStorageKey) this.invalidUpload();

    try {
      const object = await this.storage.inspect(row.pendingStorageKey);
      this.validateStoredObject(row, object.contentType, object.fileSizeBytes, object.bytes);
      const asset = await this.mux.getAsset(row.muxAssetId);
      if (asset.state !== 'ready') {
        throw new ApiHttpException(
          'CAPTION_MEDIA_NOT_READY',
          'Subtitles can only be attached after the media asset is ready.',
          409,
        );
      }
      const existing = (await this.mux.getTextTracks(row.muxAssetId)).find(
        (track) => track.passthrough === row.id,
      );
      const muxTrack = existing ?? (await this.mux.createTextTrack(row.muxAssetId, {
        sourceUrl: await this.storage.createReadAuthorization(
          row.pendingStorageKey,
          new Date(Date.now() + muxReadTtl),
        ),
        languageCode: row.languageCode,
        name: row.displayLabel,
        passthrough: row.id,
      }));
      return await this.persistMuxTrack(actor, target.titleId, row.id, muxTrack);
    } catch (error) {
      if (error instanceof ApiHttpException) {
        await this.markErrored(row.id);
        throw error;
      }
      this.logger.warn(`Caption attachment failed for track ${row.id}.`);
      throw new ApiHttpException(
        'CAPTION_ATTACHMENT_FAILED',
        'The subtitle could not be attached. Try again later.',
        503,
      );
    }
  }

  async createReplacementUploadSession(
    actor: AdminIdentity,
    titleId: string,
    captionTrackId: string,
    input: {
      languageCode: string;
      fileName: string;
      mimeType: CaptionMimeType;
      fileSizeBytes: number;
    },
  ): Promise<CaptionUploadSession> {
    return this.createReplacementUploadSessionFor(
      actor,
      { kind: 'MOVIE', titleId },
      captionTrackId,
      input,
    );
  }

  async createEpisodeReplacementUploadSession(
    actor: AdminIdentity,
    titleId: string,
    seasonId: string,
    episodeId: string,
    captionTrackId: string,
    input: {
      languageCode: string;
      fileName: string;
      mimeType: CaptionMimeType;
      fileSizeBytes: number;
    },
  ): Promise<CaptionUploadSession> {
    return this.createReplacementUploadSessionFor(
      actor,
      { kind: 'EPISODE', titleId, seasonId, episodeId },
      captionTrackId,
      input,
    );
  }

  private async createReplacementUploadSessionFor(
    actor: AdminIdentity,
    target: CaptionTarget,
    captionTrackId: string,
    input: {
      languageCode: string;
      fileName: string;
      mimeType: CaptionMimeType;
      fileSizeBytes: number;
    },
  ): Promise<CaptionUploadSession> {
    this.requireIngestion(actor);
    const languageCode = this.language(input.languageCode);
    this.validateFile(input.fileName, input.mimeType, input.fileSizeBytes);
    const asset = await this.readyAsset(target);
    const previous = await this.prisma.captionTrack.findFirst({
      where: { id: captionTrackId, mediaIngestionJobId: asset.id },
      select: {
        id: true,
        languageCode: true,
        createdById: true,
        muxAssetId: true,
        replacementStatus: true,
        replacementMuxTrackId: true,
      },
    });
    if (!previous) this.notFound();
    if (actor.role !== 'SUPER_ADMIN' && previous.createdById !== actor.id) this.forbidden();
    if (previous.languageCode !== languageCode) {
      throw new ApiHttpException(
        'CAPTION_LANGUAGE_MISMATCH',
        'A replacement must keep the existing subtitle language.',
        422,
      );
    }
    if (previous.replacementStatus && previous.replacementStatus !== 'ERRORED') {
      throw new ApiHttpException(
        'CAPTION_REPLACEMENT_IN_PROGRESS',
        'A replacement for this subtitle is already in progress.',
        409,
      );
    }
    if (previous.replacementMuxTrackId) {
      try {
        await this.deleteMuxTextTrack(previous.muxAssetId, previous.replacementMuxTrackId);
      } catch {
        throw new ApiHttpException(
          'CAPTION_REPLACEMENT_CLEANUP_FAILED',
          'The earlier replacement could not be cleaned up. Try again later.',
          503,
        );
      }
    }
    const extension = input.fileName.toLowerCase().endsWith('.vtt') ? 'vtt' : 'srt';
    const storageKey = `subtitles/pending/${randomUUID()}.${extension}`;
    const expiresAt = new Date(
      Date.now() + this.config.artworkStorage.uploadTokenTtlSeconds * 1000,
    );
    const authorization = await this.storage.createUploadAuthorization({
      enforceContentLength: true,
      storageKey,
      mimeType: input.mimeType,
      fileSizeBytes: input.fileSizeBytes,
      expiresAt,
    });
    const replacementPassthrough = randomUUID();
    const record = await this.prisma.$transaction(async (tx) => {
      const existing = await tx.captionTrack.findFirst({
        where: { id: captionTrackId, mediaIngestionJobId: asset.id },
        select: {
          id: true,
          languageCode: true,
          createdById: true,
          replacementStatus: true,
        },
      });
      if (!existing) this.notFound();
      if (actor.role !== 'SUPER_ADMIN' && existing.createdById !== actor.id) this.forbidden();
      if (existing.languageCode !== languageCode) {
        throw new ApiHttpException(
          'CAPTION_LANGUAGE_MISMATCH',
          'A replacement must keep the existing subtitle language.',
          422,
        );
      }
      if (existing.replacementStatus && existing.replacementStatus !== 'ERRORED') {
        throw new ApiHttpException(
          'CAPTION_REPLACEMENT_IN_PROGRESS',
          'A replacement for this subtitle is already in progress.',
          409,
        );
      }
      const saved = await tx.captionTrack.update({
        where: { id: existing.id },
        data: {
          replacementMuxTrackId: null,
          replacementPassthrough,
          replacementStatus: 'UPLOADING',
          replacementStorageKey: storageKey,
          replacementMimeType: input.mimeType,
          replacementFileSizeBytes: input.fileSizeBytes,
        },
        select: safeSelect,
      });
      await this.audit(tx, actor.id, target.titleId, 'CAPTION_REPLACEMENT_SESSION_CREATED', {
        captionTrackId: saved.id,
        languageCode,
        mediaIngestionJobId: asset.id,
      });
      return saved;
    });
    return {
      captionTrack: this.safe(record),
      uploadUrl: authorization.uploadUrl,
      expiresAt,
      requiredHeaders: authorization.requiredHeaders,
    };
  }

  async completeReplacement(
    actor: AdminIdentity,
    titleId: string,
    captionTrackId: string,
  ): Promise<SafeCaptionTrack> {
    return this.completeReplacementFor(actor, { kind: 'MOVIE', titleId }, captionTrackId);
  }

  async completeEpisodeReplacement(
    actor: AdminIdentity,
    titleId: string,
    seasonId: string,
    episodeId: string,
    captionTrackId: string,
  ): Promise<SafeCaptionTrack> {
    return this.completeReplacementFor(
      actor,
      { kind: 'EPISODE', titleId, seasonId, episodeId },
      captionTrackId,
    );
  }

  private async completeReplacementFor(
    actor: AdminIdentity,
    target: CaptionTarget,
    captionTrackId: string,
  ): Promise<SafeCaptionTrack> {
    this.requireIngestion(actor);
    const asset = await this.readyAsset(target);
    const row = await this.prisma.captionTrack.findFirst({
      where: { id: captionTrackId, mediaIngestionJobId: asset.id },
      select: {
        id: true,
        createdById: true,
        muxAssetId: true,
        languageCode: true,
        displayLabel: true,
        replacementMuxTrackId: true,
        replacementPassthrough: true,
        replacementStatus: true,
        replacementStorageKey: true,
        replacementMimeType: true,
        replacementFileSizeBytes: true,
      },
    });
    if (!row) this.notFound();
    if (actor.role !== 'SUPER_ADMIN' && row.createdById !== actor.id) this.forbidden();
    if (
      !row.replacementStatus ||
      !row.replacementStorageKey ||
      !row.replacementPassthrough ||
      !row.replacementMimeType ||
      !row.replacementFileSizeBytes
    ) {
      this.invalidReplacement();
    }
    if (row.replacementStatus === 'PREPARING' || row.replacementStatus === 'READY') {
      await this.reconcileAsset(row.muxAssetId);
      return this.currentSafe(captionTrackId);
    }
    try {
      const object = await this.storage.inspect(row.replacementStorageKey);
      this.validateStoredObject(
        { mimeType: row.replacementMimeType, fileSizeBytes: row.replacementFileSizeBytes },
        object.contentType,
        object.fileSizeBytes,
        object.bytes,
      );
      const asset = await this.mux.getAsset(row.muxAssetId);
      if (asset.state !== 'ready') {
        throw new ApiHttpException(
          'CAPTION_MEDIA_NOT_READY',
          'Subtitles can only be attached after the media asset is ready.',
          409,
        );
      }
      const existing = (await this.mux.getTextTracks(row.muxAssetId)).find(
        (track) => track.passthrough === row.replacementPassthrough,
      );
      const muxTrack = existing ?? (await this.mux.createTextTrack(row.muxAssetId, {
        sourceUrl: await this.storage.createReadAuthorization(
          row.replacementStorageKey,
          new Date(Date.now() + muxReadTtl),
        ),
        languageCode: row.languageCode,
        name: this.replacementMuxTrackName(row.displayLabel, row.replacementPassthrough),
        passthrough: row.replacementPassthrough,
      }));
      await this.prisma.$transaction(async (tx) => {
        await tx.captionTrack.update({
          where: { id: row.id },
          data: {
            replacementMuxTrackId: muxTrack.id,
            replacementStatus: this.status(muxTrack.state),
          },
        });
        await this.audit(tx, actor.id, target.titleId, 'CAPTION_REPLACEMENT_ATTACHED_TO_MUX', {
          captionTrackId: row.id,
          languageCode: row.languageCode,
          status: this.status(muxTrack.state),
        });
      });
      await this.reconcileAsset(row.muxAssetId);
      return this.currentSafe(captionTrackId);
    } catch (error) {
      if (error instanceof ApiHttpException) {
        await this.markReplacementErrored(row.id);
        throw error;
      }
      this.logger.warn(`Caption replacement failed for track ${row.id}.`);
      await this.markReplacementErrored(row.id);
      throw new ApiHttpException(
        'CAPTION_REPLACEMENT_FAILED',
        'The subtitle could not be replaced. The existing track is unchanged.',
        503,
      );
    }
  }

  async remove(
    actor: AdminIdentity,
    titleId: string,
    captionTrackId: string,
  ): Promise<void> {
    return this.removeFor(actor, { kind: 'MOVIE', titleId }, captionTrackId);
  }

  async removeEpisodeCaption(
    actor: AdminIdentity,
    titleId: string,
    seasonId: string,
    episodeId: string,
    captionTrackId: string,
  ): Promise<void> {
    return this.removeFor(
      actor,
      { kind: 'EPISODE', titleId, seasonId, episodeId },
      captionTrackId,
    );
  }

  private async removeFor(
    actor: AdminIdentity,
    target: CaptionTarget,
    captionTrackId: string,
  ): Promise<void> {
    this.requireIngestion(actor);
    const asset = await this.readyAsset(target);
    const row = await this.prisma.captionTrack.findFirst({
      where: { id: captionTrackId, mediaIngestionJobId: asset.id },
      select: {
        id: true,
        createdById: true,
        muxAssetId: true,
        muxTrackId: true,
        replacementMuxTrackId: true,
      },
    });
    if (!row) this.notFound();
    if (actor.role !== 'SUPER_ADMIN' && row.createdById !== actor.id) this.forbidden();
    try {
      if (row.replacementMuxTrackId) {
        await this.deleteMuxTextTrack(row.muxAssetId, row.replacementMuxTrackId);
      }
      if (row.muxTrackId) {
        await this.deleteMuxTextTrack(row.muxAssetId, row.muxTrackId);
      }
      await this.prisma.$transaction(async (tx) => {
        await tx.captionTrack.delete({ where: { id: row.id } });
        await this.audit(tx, actor.id, target.titleId, 'CAPTION_REMOVED_FROM_MUX', {
          captionTrackId: row.id,
          mediaIngestionJobId: asset.id,
        });
      });
    } catch {
      this.logger.warn(`Caption removal failed for track ${row.id}.`);
      throw new ApiHttpException(
        'CAPTION_REMOVAL_FAILED',
        'The subtitle could not be removed. The movie media is unchanged.',
        503,
      );
    }
  }

  async list(actor: AdminIdentity, titleId: string): Promise<SafeCaptionTrack[]> {
    return this.listFor(actor, { kind: 'MOVIE', titleId });
  }

  async listEpisodeCaptions(
    actor: AdminIdentity,
    titleId: string,
    seasonId: string,
    episodeId: string,
  ): Promise<SafeCaptionTrack[]> {
    return this.listFor(actor, { kind: 'EPISODE', titleId, seasonId, episodeId });
  }

  private async listFor(
    actor: AdminIdentity,
    target: CaptionTarget,
  ): Promise<SafeCaptionTrack[]> {
    this.requireIngestion(actor);
    const asset = await this.readyAsset(target);
    await this.reconcileAsset(asset.muxAssetId);
    const rows = await this.prisma.captionTrack.findMany({
      where: { mediaIngestionJobId: asset.id },
      orderBy: [{ languageCode: 'asc' }, { id: 'asc' }],
      select: safeSelect,
    });
    return rows.map((row) => this.safe(row));
  }

  async reconcileAsset(muxAssetId: string): Promise<void> {
    let tracks: readonly MuxTextTrack[];
    try {
      tracks = await this.mux.getTextTracks(muxAssetId);
    } catch {
      this.logger.warn(
        `Caption reconciliation could not fetch Mux tracks for asset ${this.idSuffix(muxAssetId)}.`,
      );
      return;
    }
    for (const track of tracks) {
      const status = this.status(track.state);
      await this.prisma.captionTrack.updateMany({
        where: {
          muxAssetId,
          OR: [
            { muxTrackId: track.id },
            ...(track.passthrough
              ? [{ id: track.passthrough, replacementMuxTrackId: null }]
              : []),
          ],
        },
        data: { muxTrackId: track.id, status },
      });
    }
    const replacements = await this.prisma.captionTrack.findMany({
      where: { muxAssetId, replacementMuxTrackId: { not: null } },
      select: {
        id: true,
        muxAssetId: true,
        muxTrackId: true,
        languageCode: true,
        displayLabel: true,
        pendingStorageKey: true,
        mimeType: true,
        fileSizeBytes: true,
        replacementMuxTrackId: true,
        replacementStorageKey: true,
        replacementMimeType: true,
        replacementFileSizeBytes: true,
      },
    });
    for (const row of replacements) {
      const replacement = tracks.find((track) => track.id === row.replacementMuxTrackId);
      if (!replacement) {
        this.logger.warn(
          `Caption replacement track ${row.id} is absent from the Mux asset response.`,
        );
        continue;
      }
      const replacementStatus = this.status(replacement.state);
      this.logger.log(
        `Caption replacement reconcile track=${row.id} staged=${this.idSuffix(replacement.id)} muxState=${replacementStatus}.`,
      );
      if (replacementStatus !== 'READY') {
        await this.prisma.captionTrack.update({
          where: { id: row.id },
          data: { replacementStatus },
        });
        if (replacementStatus === 'ERRORED') {
          this.logger.warn(`Caption replacement failed in Mux for track ${row.id}.`);
        }
        continue;
      }

      const activeTrack = await this.resolveActiveTrackForReplacement(row, replacement, tracks);
      if (!activeTrack) continue;
      try {
        if (!this.mux.updateTextTrack) {
          this.logger.warn(`Caption replacement finalization is unavailable for track ${row.id}.`);
          continue;
        }
        const retiringName = this.retiringMuxTrackName(row.displayLabel, activeTrack.id);
        this.logger.log(`Caption replacement finalization started for track ${row.id}.`);
        await this.mux.updateTextTrack(row.muxAssetId, activeTrack.id, {
          name: retiringName,
        });
        let replacementRenamed = false;
        try {
          const canonicalReplacement = await this.mux.updateTextTrack(
            row.muxAssetId,
            replacement.id,
            { name: row.displayLabel },
          );
          replacementRenamed = true;
          await this.deleteMuxTextTrack(row.muxAssetId, activeTrack.id);
          this.logger.log(`Caption replacement removed old Mux track for ${row.id}.`);
          await this.prisma.captionTrack.update({
            where: { id: row.id },
            data: {
              muxTrackId: canonicalReplacement.id,
              status: 'READY',
              pendingStorageKey: row.replacementStorageKey ?? row.pendingStorageKey,
              mimeType: row.replacementMimeType ?? row.mimeType,
              fileSizeBytes: row.replacementFileSizeBytes ?? row.fileSizeBytes,
              replacementMuxTrackId: null,
              replacementPassthrough: null,
              replacementStatus: null,
              replacementStorageKey: null,
              replacementMimeType: null,
              replacementFileSizeBytes: null,
            },
          });
          this.logger.log(`Caption replacement finalization completed for track ${row.id}.`);
        } catch (error) {
          if (replacementRenamed) {
            try {
              await this.mux.updateTextTrack(row.muxAssetId, replacement.id, {
                name: replacement.name,
              });
            } catch {
              this.logger.warn(
                `Caption replacement rollback could not restore staged name for track ${row.id}.`,
              );
            }
          }
          try {
            await this.mux.updateTextTrack(row.muxAssetId, activeTrack.id, {
              name: activeTrack.name,
            });
          } catch {
            this.logger.warn(
              `Caption replacement rollback could not restore active name for track ${row.id}.`,
            );
          }
          throw error;
        }
      } catch {
        this.logger.warn(`Caption replacement finalization failed for track ${row.id}.`);
      }
    }
  }

  private async persistMuxTrack(
    actor: AdminIdentity,
    titleId: string,
    id: string,
    track: MuxTextTrack,
  ): Promise<SafeCaptionTrack> {
    return this.prisma.$transaction(async (tx) => {
      const updated = await tx.captionTrack.update({
        where: { id },
        data: { muxTrackId: track.id, status: this.status(track.state) },
        select: safeSelect,
      });
      await this.audit(tx, actor.id, titleId, 'CAPTION_ATTACHED_TO_MUX', {
        captionTrackId: id,
        languageCode: updated.languageCode,
        status: updated.status,
      });
      return this.safe(updated);
    });
  }

  private async readyAsset(target: CaptionTarget) {
    const title = await this.prisma.catalogueTitle.findUnique({
      where: { id: target.titleId },
      select: {
        id: true,
        kind: true,
        protectedPlaybackRef: true,
      },
    });
    if (!title) this.notFound();
    if (target.kind === 'MOVIE') {
      if (title.kind !== 'MOVIE') {
        throw new ApiHttpException(
          'CAPTION_MEDIA_UNSUPPORTED',
          'Series subtitles must be attached to an episode with ready media.',
          409,
        );
      }
      const where = currentReadyMovieMediaWhere(
        title.id,
        title.protectedPlaybackRef,
      );
      const job = where
        ? await this.prisma.mediaIngestionJob.findFirst({
            where,
            orderBy: [{ readyAt: 'desc' }, { id: 'desc' }],
            select: { id: true, muxAssetId: true },
          })
        : null;
      if (!job?.muxAssetId) this.mediaNotReady();
      return { id: job.id, muxAssetId: job.muxAssetId };
    }

    if (title.kind !== 'SERIES') {
      throw new ApiHttpException(
        'CAPTION_MEDIA_UNSUPPORTED',
        'Episode subtitles are only available for episodes in a series.',
        409,
      );
    }
    const episode = await this.prisma.catalogueEpisode.findFirst({
      where: {
        id: target.episodeId,
        seasonId: target.seasonId,
        publicationState: { not: 'ARCHIVED' },
        season: {
          id: target.seasonId,
          seriesId: title.id,
          publicationState: { not: 'ARCHIVED' },
          series: { kind: 'SERIES' },
        },
      },
      select: {
        id: true,
        playbackProvider: true,
        protectedPlaybackRef: true,
      },
    });
    if (!episode) this.notFound();
    const where =
      episode.playbackProvider === 'MUX'
        ? currentReadyEpisodeMediaWhere(
            title.id,
            episode.id,
            episode.protectedPlaybackRef,
          )
        : null;
    const job = where
      ? await this.prisma.mediaIngestionJob.findFirst({
          where,
          orderBy: [{ readyAt: 'desc' }, { id: 'desc' }],
          select: { id: true, muxAssetId: true },
        })
      : null;
    if (!job?.muxAssetId) this.mediaNotReady();
    return { id: job.id, muxAssetId: job.muxAssetId };
  }

  private mediaNotReady(): never {
    throw new ApiHttpException(
      'CAPTION_MEDIA_NOT_READY',
      'Subtitles can only be attached after the media asset is ready.',
      409,
    );
  }

  private validateFile(fileName: string, mimeType: CaptionMimeType, size: number) {
    const lower = fileName.trim().toLowerCase();
    const extensionMatches =
      (lower.endsWith('.vtt') && mimeType === 'text/vtt') ||
      (lower.endsWith('.srt') && mimeType === 'application/x-subrip');
    if (!extensionMatches || size < 1 || size > maxCaptionBytes) this.invalidUpload();
  }

  private validateStoredObject(
    expected: { mimeType: string; fileSizeBytes: number },
    actualType: string,
    actualSize: number,
    bytes: Uint8Array,
  ) {
    if (
      actualType.toLowerCase().split(';')[0] !== expected.mimeType ||
      actualSize !== expected.fileSizeBytes ||
      actualSize < 1 ||
      actualSize > maxCaptionBytes ||
      bytes.length < 4
    ) {
      this.invalidUpload();
    }
    const text = Buffer.from(bytes).toString('utf8').replace(/^\uFEFF/, '');
    const validVtt = expected.mimeType === 'text/vtt' && /^WEBVTT(?:\s|$)/.test(text);
    const validSrt =
      expected.mimeType === 'application/x-subrip' &&
      /(?:^|\r?\n)\d+\r?\n\d{2}:\d{2}:\d{2}[,.]\d{3}\s+-->\s+\d{2}:\d{2}:\d{2}[,.]\d{3}/.test(text);
    if (!validVtt && !validSrt) this.invalidUpload();
  }

  private language(value: string): SubtitleLanguageCode {
    const normalized = value.trim().toLowerCase();
    if (!(normalized in subtitleLanguages)) {
      throw new ApiHttpException(
        'CAPTION_LANGUAGE_UNSUPPORTED',
        'Choose a supported subtitle language.',
        422,
      );
    }
    return normalized as SubtitleLanguageCode;
  }

  private status(value: MuxTextTrack['state']): CaptionTrackStatus {
    return value === 'ready' ? 'READY' : value === 'errored' ? 'ERRORED' : 'PREPARING';
  }

  private safe(row: SafeRecord): SafeCaptionTrack {
    return {
      id: row.id,
      mediaAssetId: row.mediaIngestionJobId,
      languageCode: this.language(row.languageCode),
      displayLabel: row.displayLabel,
      status: row.status,
      replacementStatus: row.replacementStatus,
      createdAt: row.createdAt,
      updatedAt: row.updatedAt,
    };
  }

  private requireIngestion(actor: AdminIdentity) {
    if (!hasAdminCapability(actor.role, 'INGEST_MEDIA')) this.forbidden();
  }

  private forbidden(): never {
    throw new ApiHttpException('FORBIDDEN', 'You do not have permission to perform this action.', 403);
  }

  private notFound(): never {
    throw new ApiHttpException('CAPTION_NOT_FOUND', 'The subtitle track was not found.', 404);
  }

  private invalidUpload(): never {
    throw new ApiHttpException(
      'CAPTION_UPLOAD_INVALID',
      'Choose a valid non-empty SRT or WebVTT subtitle file up to 2 MiB.',
      422,
    );
  }

  private invalidReplacement(): never {
    throw new ApiHttpException(
      'CAPTION_REPLACEMENT_INVALID',
      'Start a new subtitle replacement before completing it.',
      409,
    );
  }

  private markErrored(id: string) {
    return this.prisma.captionTrack.update({ where: { id }, data: { status: 'ERRORED' } });
  }

  private markReplacementErrored(id: string) {
    return this.prisma.captionTrack.update({
      where: { id },
      data: { replacementStatus: 'ERRORED' },
    });
  }

  private async deleteMuxTextTrack(assetId: string, trackId: string): Promise<void> {
    const remove = this.mux.deleteTextTrack;
    if (!remove) throw new Error('MUX_TEXT_TRACK_DELETE_UNAVAILABLE');
    await remove.call(this.mux, assetId, trackId);
  }

  private replacementMuxTrackName(displayLabel: string, passthrough: string): string {
    const suffix = passthrough.replace(/[^a-z0-9]/gi, '').slice(-8);
    return `${displayLabel.slice(0, 220)} (updating ${suffix})`;
  }

  private retiringMuxTrackName(displayLabel: string, muxTrackId: string): string {
    return `${displayLabel.slice(0, 220)} (retiring ${this.idSuffix(muxTrackId)})`;
  }

  private async resolveActiveTrackForReplacement(
    row: {
      id: string;
      muxAssetId: string;
      muxTrackId: string | null;
      languageCode: string;
      displayLabel: string;
    },
    replacement: MuxTextTrack,
    tracks: readonly MuxTextTrack[],
  ): Promise<MuxTextTrack | null> {
    const persisted = row.muxTrackId
      ? tracks.find((track) => track.id === row.muxTrackId)
      : null;
    if (persisted && persisted.id !== replacement.id) return persisted;

    const candidates = tracks.filter(
      (track) =>
        track.id !== replacement.id &&
        track.state === 'ready' &&
        track.languageCode === row.languageCode &&
        track.name === row.displayLabel,
    );
    if (candidates.length !== 1) {
      this.logger.warn(
        `Caption replacement cannot resolve one active Mux track for ${row.id}.`,
      );
      return null;
    }
    const active = candidates[0]!;
    await this.prisma.captionTrack.update({
      where: { id: row.id },
      data: { muxTrackId: active.id, status: 'READY' },
    });
    this.logger.log(`Caption replacement restored active Mux mapping for ${row.id}.`);
    return active;
  }

  private idSuffix(value: string): string {
    return value.slice(-8);
  }

  private async currentSafe(id: string): Promise<SafeCaptionTrack> {
    const current = await this.prisma.captionTrack.findUniqueOrThrow({
      where: { id },
      select: safeSelect,
    });
    return this.safe(current);
  }

  private uniqueViolation(error: unknown) {
    return error instanceof Prisma.PrismaClientKnownRequestError && error.code === 'P2002';
  }

  private audit(
    tx: Prisma.TransactionClient,
    actorAdminId: string,
    titleId: string,
    action: string,
    details: Prisma.InputJsonObject,
  ) {
    return tx.adminAuditEvent.create({
      data: {
        actorAdminId,
        action,
        entityType: 'CATALOGUE_TITLE',
        entityId: titleId,
        details,
      },
    });
  }
}
