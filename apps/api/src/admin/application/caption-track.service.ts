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
  createdAt: true,
  updatedAt: true,
} satisfies Prisma.CaptionTrackSelect;

type SafeRecord = Prisma.CaptionTrackGetPayload<{ select: typeof safeSelect }>;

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
    this.requireIngestion(actor);
    const languageCode = this.language(input.languageCode);
    this.validateFile(input.fileName, input.mimeType, input.fileSizeBytes);
    const asset = await this.readyAsset(titleId);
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
        await this.audit(tx, actor.id, titleId, 'CAPTION_UPLOAD_SESSION_CREATED', {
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
    this.requireIngestion(actor);
    const row = await this.prisma.captionTrack.findFirst({
      where: { id: captionTrackId, mediaIngestionJob: { titleId } },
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
      return await this.persistMuxTrack(actor, titleId, row.id, muxTrack);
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

  async list(actor: AdminIdentity, titleId: string): Promise<SafeCaptionTrack[]> {
    this.requireIngestion(actor);
    const asset = await this.readyAsset(titleId);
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
      return;
    }
    for (const track of tracks) {
      const status = this.status(track.state);
      await this.prisma.captionTrack.updateMany({
        where: {
          muxAssetId,
          OR: [
            { muxTrackId: track.id },
            ...(track.passthrough ? [{ id: track.passthrough }] : []),
          ],
        },
        data: { muxTrackId: track.id, status },
      });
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

  private async readyAsset(titleId: string) {
    const title = await this.prisma.catalogueTitle.findUnique({
      where: { id: titleId },
      select: {
        id: true,
        kind: true,
        protectedPlaybackRef: true,
      },
    });
    if (!title) this.notFound();
    if (title.kind !== 'MOVIE') {
      throw new ApiHttpException(
        'CAPTION_MEDIA_UNSUPPORTED',
        'Episode subtitle ingestion is not available until episode media ingestion is enabled.',
        409,
      );
    }
    const job = title.protectedPlaybackRef
      ? await this.prisma.mediaIngestionJob.findFirst({
          where: {
            titleId: title.id,
            state: 'READY',
            muxAssetId: { not: null },
            protectedPlaybackRef: title.protectedPlaybackRef,
          },
          orderBy: [{ readyAt: 'desc' }, { id: 'desc' }],
          select: { id: true, muxAssetId: true },
        })
      : null;
    if (!job?.muxAssetId) {
      throw new ApiHttpException(
        'CAPTION_MEDIA_NOT_READY',
        'Subtitles can only be attached after the media asset is ready.',
        409,
      );
    }
    return { id: job.id, muxAssetId: job.muxAssetId };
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

  private markErrored(id: string) {
    return this.prisma.captionTrack.update({ where: { id }, data: { status: 'ERRORED' } });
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
