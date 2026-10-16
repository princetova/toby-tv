import { describe, expect, it, vi } from 'vitest';

import { CaptionTrackService } from '../src/admin/application/caption-track.service.js';
import type { AdminIdentity } from '../src/admin/domain/admin.models.js';
import type { CaptionStorage } from '../src/admin/domain/caption-storage.port.js';
import type { MuxIngestionGateway } from '../src/admin/domain/media-ingestion.ports.js';
import type { AppConfig } from '../src/config/app-config.js';
import type { PrismaService } from '../src/prisma/prisma.service.js';

const actor: AdminIdentity = {
  id: '10000000-0000-4000-8000-000000000001',
  userId: '20000000-0000-4000-8000-000000000001',
  role: 'CONTENT_ADMIN',
};
const titleId = '30000000-0000-4000-8000-000000000001';
const seasonId = '30000000-0000-4000-8000-000000000002';
const episodeId = '30000000-0000-4000-8000-000000000003';
const assetId = '40000000-0000-4000-8000-000000000001';
const captionId = '50000000-0000-4000-8000-000000000001';
const now = new Date('2026-09-08T12:00:00.000Z');
const srt = Buffer.from('1\n00:00:01,000 --> 00:00:03,000\nHello\n');

function safe(status = 'UPLOADING') {
  return {
    id: captionId,
    mediaIngestionJobId: assetId,
    languageCode: 'en',
    displayLabel: 'English',
    status,
    replacementStatus: null,
    createdAt: now,
    updatedAt: now,
  };
}

function fixture(options: {
  ready?: boolean;
  kind?: 'MOVIE' | 'SERIES';
  episode?: boolean;
} = {}) {
  const ready = options.ready ?? true;
  const kind = options.kind ?? 'MOVIE';
  const captionTrack = {
    findUnique: vi.fn().mockResolvedValue(null),
    findFirst: vi.fn().mockResolvedValue({
      id: captionId,
      status: 'UPLOADING',
      createdById: actor.id,
      muxAssetId: 'mux-asset-safe',
      muxTrackId: null,
      pendingStorageKey: 'subtitles/pending/safe.srt',
      mimeType: 'application/x-subrip',
      fileSizeBytes: srt.length,
      languageCode: 'en',
      displayLabel: 'English',
      mediaIngestionJobId: assetId,
      replacementMuxTrackId: null,
      replacementPassthrough: null,
      replacementStatus: null,
      replacementStorageKey: null,
      replacementMimeType: null,
      replacementFileSizeBytes: null,
    }),
    findUniqueOrThrow: vi.fn().mockResolvedValue(safe('PREPARING')),
    findMany: vi.fn().mockResolvedValue([safe('READY')]),
    create: vi.fn().mockResolvedValue(safe()),
    update: vi.fn().mockResolvedValue(safe('PREPARING')),
    updateMany: vi.fn().mockResolvedValue({ count: 1 }),
    delete: vi.fn().mockResolvedValue(safe('READY')),
  };
  const audit = { create: vi.fn().mockResolvedValue({ id: 'audit' }) };
  const prisma = {
    catalogueTitle: {
      findUnique: vi.fn().mockResolvedValue({
        id: titleId,
        kind,
        protectedPlaybackRef: 'playback-safe',
      }),
    },
    catalogueEpisode: {
      findFirst: vi.fn().mockResolvedValue(
        options.episode
          ? {
              id: episodeId,
              playbackProvider: 'MUX',
              protectedPlaybackRef: 'episode-playback-safe',
            }
          : null,
      ),
    },
    mediaIngestionJob: {
      findFirst: vi.fn().mockResolvedValue(
        ready
          ? {
              id: assetId,
              muxAssetId: 'mux-asset-safe',
            }
          : null,
      ),
    },
    captionTrack,
    $transaction: vi.fn(async (callback: (tx: unknown) => unknown) =>
      callback({ captionTrack, adminAuditEvent: audit }),
    ),
  } as unknown as PrismaService;
  const storage = {
    createUploadAuthorization: vi.fn().mockResolvedValue({
      storageKey: 'subtitles/pending/safe.srt',
      uploadUrl: 'https://storage.example.test/signed-put',
      expiresAt: new Date('2026-09-08T12:05:00.000Z'),
      requiredHeaders: { 'content-type': 'application/x-subrip' },
    }),
    inspect: vi.fn().mockResolvedValue({
      storageKey: 'subtitles/pending/safe.srt',
      contentType: 'application/x-subrip',
      fileSizeBytes: srt.length,
      bytes: srt,
    }),
    createReadAuthorization: vi
      .fn()
      .mockResolvedValue('https://storage.example.test/signed-read'),
  } satisfies CaptionStorage;
  const mux = {
    createDirectUpload: vi.fn(),
    cancelDirectUpload: vi.fn(),
    getDirectUpload: vi.fn(),
    getAsset: vi.fn().mockResolvedValue({
      state: 'ready',
      assetId: 'mux-asset-safe',
      playbackIds: [],
    }),
    createTextTrack: vi.fn().mockResolvedValue({
      id: 'mux-track-safe',
      state: 'preparing',
      languageCode: 'en',
      name: 'English',
      passthrough: captionId,
    }),
    deleteTextTrack: vi.fn().mockResolvedValue(undefined),
    updateTextTrack: vi.fn().mockResolvedValue({
      id: 'mux-track-safe',
      state: 'ready',
      languageCode: 'en',
      name: 'English',
      passthrough: captionId,
    }),
    getTextTracks: vi.fn().mockResolvedValue([]),
    createStaticRendition: vi.fn(),
    getStaticRenditions: vi.fn(),
  } satisfies MuxIngestionGateway;
  const config = {
    artworkStorage: { uploadTokenTtlSeconds: 300 },
  } as AppConfig;
  return {
    service: new CaptionTrackService(prisma, mux, storage, config),
    prisma,
    captionTrack,
    storage,
    mux,
  };
}

describe('CaptionTrackService', () => {
  it('requires media-ingestion admin authorization', async () => {
    const f = fixture();
    await expect(
      f.service.createUploadSession(
        { ...actor, role: 'RIGHTS_REVIEWER' },
        titleId,
        {
          languageCode: 'en',
          fileName: 'captions.srt',
          mimeType: 'application/x-subrip',
          fileSizeBytes: srt.length,
        },
      ),
    ).rejects.toMatchObject({ code: 'FORBIDDEN', status: 403 });
  });

  it.each([
    ['xx', 'captions.srt', 'application/x-subrip'],
    ['en', 'captions.exe', 'application/x-subrip'],
    ['en', 'captions.srt', 'text/vtt'],
  ])('rejects unsupported language or file metadata', async (languageCode, fileName, mimeType) => {
    const f = fixture();
    await expect(
      f.service.createUploadSession(actor, titleId, {
        languageCode,
        fileName,
        mimeType: mimeType as 'text/vtt',
        fileSizeBytes: srt.length,
      }),
    ).rejects.toMatchObject({ status: 422 });
  });

  it('rejects a title whose exact Mux media asset is not ready', async () => {
    const f = fixture({ ready: false });
    await expect(
      f.service.createUploadSession(actor, titleId, {
        languageCode: 'en',
        fileName: 'captions.srt',
        mimeType: 'application/x-subrip',
        fileSizeBytes: srt.length,
      }),
    ).rejects.toMatchObject({ code: 'CAPTION_MEDIA_NOT_READY', status: 409 });
  });

  it('keeps parent series unsupported for title-level subtitles', async () => {
    const f = fixture({ kind: 'SERIES' });
    await expect(f.service.list(actor, titleId)).rejects.toMatchObject({
      code: 'CAPTION_MEDIA_UNSUPPORTED',
      status: 409,
    });
  });

  it('binds episode captions to that episode’s exact ready protected media job', async () => {
    const f = fixture({ kind: 'SERIES', episode: true });

    await f.service.createEpisodeUploadSession(
      actor,
      titleId,
      seasonId,
      episodeId,
      {
        languageCode: 'en',
        fileName: 'episode-one.srt',
        mimeType: 'application/x-subrip',
        fileSizeBytes: srt.length,
      },
    );

    expect(f.prisma.catalogueEpisode.findFirst).toHaveBeenCalledWith(
      expect.objectContaining({
        where: expect.objectContaining({
          id: episodeId,
          seasonId,
          season: expect.objectContaining({ seriesId: titleId }),
        }),
      }),
    );
    expect(f.prisma.mediaIngestionJob.findFirst).toHaveBeenCalledWith(
      expect.objectContaining({
        where: expect.objectContaining({
          titleId,
          episodeId,
          state: 'READY',
          protectedPlaybackRef: 'episode-playback-safe',
        }),
      }),
    );
    expect(f.captionTrack.create).toHaveBeenCalledWith(
      expect.objectContaining({
        data: expect.objectContaining({ mediaIngestionJobId: assetId }),
      }),
    );
  });

  it('rejects episode captions when that episode has no exact ready media job', async () => {
    const f = fixture({ kind: 'SERIES', episode: true, ready: false });
    await expect(
      f.service.createEpisodeUploadSession(actor, titleId, seasonId, episodeId, {
        languageCode: 'en',
        fileName: 'episode-one.srt',
        mimeType: 'application/x-subrip',
        fileSizeBytes: srt.length,
      }),
    ).rejects.toMatchObject({ code: 'CAPTION_MEDIA_NOT_READY', status: 409 });
  });

  it('does not complete an episode caption from a different episode media job', async () => {
    const f = fixture({ kind: 'SERIES', episode: true });
    await f.service.completeEpisodeUpload(actor, titleId, seasonId, episodeId, captionId);
    expect(f.captionTrack.findFirst).toHaveBeenCalledWith(
      expect.objectContaining({
        where: { id: captionId, mediaIngestionJobId: assetId },
      }),
    );
  });

  it('creates an opaque direct-upload session bound to the exact ready asset', async () => {
    const f = fixture();
    const result = await f.service.createUploadSession(actor, titleId, {
      languageCode: 'en',
      fileName: 'captions.srt',
      mimeType: 'application/x-subrip',
      fileSizeBytes: srt.length,
    });
    expect(f.storage.createUploadAuthorization).toHaveBeenCalledWith(
      expect.objectContaining({
        enforceContentLength: true,
        mimeType: 'application/x-subrip',
        fileSizeBytes: srt.length,
        storageKey: expect.stringMatching(/^subtitles\/pending\/[0-9a-f-]+\.srt$/),
      }),
    );
    expect(f.captionTrack.create).toHaveBeenCalledWith(
      expect.objectContaining({
        data: expect.objectContaining({
          mediaIngestionJobId: assetId,
          muxAssetId: 'mux-asset-safe',
          languageCode: 'en',
          displayLabel: 'English',
        }),
      }),
    );
    expect(JSON.stringify(result)).not.toContain('mux-asset-safe');
  });

  it('verifies stored SRT content and maps it to one canonical Mux text track', async () => {
    const f = fixture();
    const result = await f.service.complete(actor, titleId, captionId);
    expect(f.storage.inspect).toHaveBeenCalledWith('subtitles/pending/safe.srt');
    expect(f.mux.createTextTrack).toHaveBeenCalledWith('mux-asset-safe', {
      sourceUrl: 'https://storage.example.test/signed-read',
      languageCode: 'en',
      name: 'English',
      passthrough: captionId,
    });
    expect(result.status).toBe('PREPARING');
  });

  it('reuses a Mux track with matching passthrough on completion retry', async () => {
    const f = fixture();
    f.mux.getTextTracks.mockResolvedValue([
      {
        id: 'mux-existing',
        state: 'ready',
        languageCode: 'en',
        name: 'English',
        passthrough: captionId,
      },
    ]);
    await f.service.complete(actor, titleId, captionId);
    expect(f.mux.createTextTrack).not.toHaveBeenCalled();
  });

  it('returns only safe caption presentation and reconciles status in one asset query', async () => {
    const f = fixture();
    f.mux.getTextTracks.mockResolvedValue([
      {
        id: 'mux-track-safe',
        state: 'ready',
        languageCode: 'en',
        name: 'English',
        passthrough: captionId,
      },
    ]);
    const result = await f.service.list(actor, titleId);
    expect(result).toEqual([
      expect.objectContaining({
        id: captionId,
        mediaAssetId: assetId,
        languageCode: 'en',
        displayLabel: 'English',
        status: 'READY',
      }),
    ]);
    expect(JSON.stringify(result)).not.toContain('mux-track-safe');
    expect(JSON.stringify(result)).not.toContain('signed-read');
    expect(f.prisma.mediaIngestionJob.findFirst).toHaveBeenCalledWith(
      expect.objectContaining({
        where: expect.objectContaining({
          titleId,
          episodeId: null,
          state: 'READY',
          protectedPlaybackRef: 'playback-safe',
        }),
      }),
    );
  });

  it('keeps the ready English track active while a replacement is uploaded', async () => {
    const f = fixture();
    f.captionTrack.findFirst.mockResolvedValue({
      id: captionId,
      languageCode: 'en',
      createdById: actor.id,
      replacementStatus: null,
    });
    f.captionTrack.update.mockResolvedValue({
      ...safe('READY'),
      replacementStatus: 'UPLOADING',
    });

    const result = await f.service.createReplacementUploadSession(actor, titleId, captionId, {
      languageCode: 'en',
      fileName: 'correct-english.srt',
      mimeType: 'application/x-subrip',
      fileSizeBytes: srt.length,
    });

    expect(result.captionTrack.status).toBe('READY');
    expect(result.captionTrack.replacementStatus).toBe('UPLOADING');
    expect(f.captionTrack.update).toHaveBeenCalledWith(
      expect.objectContaining({
        data: expect.objectContaining({
          replacementStatus: 'UPLOADING',
          replacementPassthrough: expect.any(String),
        }),
      }),
    );
  });

  it('creates a replacement through the same signed read source as attachment, with a temporary unique Mux name', async () => {
    const f = fixture();
    f.captionTrack.findFirst.mockResolvedValue({
      id: captionId,
      createdById: actor.id,
      muxAssetId: 'mux-asset-safe',
      languageCode: 'en',
      displayLabel: 'English',
      replacementMuxTrackId: null,
      replacementPassthrough: 'replacement-safe',
      replacementStatus: 'UPLOADING',
      replacementStorageKey: 'subtitles/pending/replacement.srt',
      replacementMimeType: 'application/x-subrip',
      replacementFileSizeBytes: srt.length,
    });
    f.captionTrack.findUniqueOrThrow.mockResolvedValue({
      ...safe('READY'),
      replacementStatus: 'PREPARING',
    });
    f.captionTrack.findMany.mockResolvedValue([]);

    const result = await f.service.completeReplacement(actor, titleId, captionId);

    expect(result.status).toBe('READY');
    expect(result.replacementStatus).toBe('PREPARING');
    expect(f.mux.createTextTrack).toHaveBeenCalledWith(
      'mux-asset-safe',
      expect.objectContaining({
        sourceUrl: 'https://storage.example.test/signed-read',
        languageCode: 'en',
        name: expect.stringMatching(/^English \(updating [a-z0-9]{8}\)$/),
      }),
    );
    expect(f.mux.createTextTrack).not.toHaveBeenCalledWith(
      'mux-asset-safe',
      expect.objectContaining({ sourceUrl: 'https://storage.example.test/signed-put' }),
    );
    expect(f.storage.createReadAuthorization).toHaveBeenCalledWith(
      'subtitles/pending/replacement.srt',
      expect.any(Date),
    );
    expect(f.mux.deleteTextTrack).not.toHaveBeenCalled();
  });

  it('switches to exactly one ready replacement only after Mux reports it ready', async () => {
    const f = fixture();
    f.mux.updateTextTrack.mockResolvedValue({
      id: 'mux-track-new',
      state: 'ready',
      languageCode: 'en',
      name: 'English',
      passthrough: 'replacement-safe',
    });
    f.captionTrack.findMany
      .mockResolvedValueOnce([
        {
          id: captionId,
          muxAssetId: 'mux-asset-safe',
          muxTrackId: 'mux-track-old',
          languageCode: 'en',
          displayLabel: 'English',
          pendingStorageKey: 'subtitles/pending/old.srt',
          mimeType: 'application/x-subrip',
          fileSizeBytes: srt.length,
          replacementMuxTrackId: 'mux-track-new',
          replacementStorageKey: 'subtitles/pending/new.srt',
          replacementMimeType: 'application/x-subrip',
          replacementFileSizeBytes: srt.length,
        },
      ])
      .mockResolvedValueOnce([]);
    f.mux.getTextTracks.mockResolvedValue([
      {
        id: 'mux-track-old',
        state: 'ready',
        languageCode: 'en',
        name: 'English',
        passthrough: 'legacy-caption-safe',
      },
      {
        id: 'mux-track-new',
        state: 'ready',
        languageCode: 'en',
        name: 'English (updating safe)',
        passthrough: 'replacement-safe',
      },
    ]);

    await f.service.reconcileAsset('mux-asset-safe');

    expect(f.mux.deleteTextTrack).toHaveBeenCalledWith(
      'mux-asset-safe',
      'mux-track-old',
    );
    expect(f.mux.updateTextTrack).toHaveBeenCalledWith(
      'mux-asset-safe',
      'mux-track-new',
      { name: 'English' },
    );
    expect(f.captionTrack.update).toHaveBeenCalledWith(
      expect.objectContaining({
        data: expect.objectContaining({
          muxTrackId: 'mux-track-new',
          status: 'READY',
          replacementMuxTrackId: null,
        }),
      }),
    );
  });

  it('keeps the active track ready while the staged replacement is still preparing', async () => {
    const f = fixture();
    f.captionTrack.findMany.mockResolvedValueOnce([
      {
        id: captionId,
        muxAssetId: 'mux-asset-safe',
        muxTrackId: 'mux-track-old',
        languageCode: 'en',
        displayLabel: 'English',
        pendingStorageKey: 'subtitles/pending/old.srt',
        mimeType: 'application/x-subrip',
        fileSizeBytes: srt.length,
        replacementMuxTrackId: 'mux-track-new',
        replacementStorageKey: 'subtitles/pending/new.srt',
        replacementMimeType: 'application/x-subrip',
        replacementFileSizeBytes: srt.length,
      },
    ]);
    f.mux.getTextTracks.mockResolvedValue([
      {
        id: 'mux-track-old',
        state: 'ready',
        languageCode: 'en',
        name: 'English',
        passthrough: 'legacy-caption-safe',
      },
      {
        id: 'mux-track-new',
        state: 'preparing',
        languageCode: 'en',
        name: 'English (updating safe)',
        passthrough: 'replacement-safe',
      },
    ]);

    await f.service.reconcileAsset('mux-asset-safe');

    expect(f.captionTrack.update).toHaveBeenCalledWith({
      where: { id: captionId },
      data: { replacementStatus: 'PREPARING' },
    });
    expect(f.captionTrack.update).not.toHaveBeenCalledWith(
      expect.objectContaining({ data: expect.objectContaining({ status: 'PREPARING' }) }),
    );
    expect(f.mux.deleteTextTrack).not.toHaveBeenCalled();
  });

  it('repairs a legacy active-track mapping before finalizing a ready replacement', async () => {
    const f = fixture();
    f.captionTrack.findMany.mockResolvedValueOnce([
      {
        id: captionId,
        muxAssetId: 'mux-asset-safe',
        muxTrackId: null,
        languageCode: 'en',
        displayLabel: 'English',
        pendingStorageKey: 'subtitles/pending/old.srt',
        mimeType: 'application/x-subrip',
        fileSizeBytes: srt.length,
        replacementMuxTrackId: 'mux-track-new',
        replacementStorageKey: 'subtitles/pending/new.srt',
        replacementMimeType: 'application/x-subrip',
        replacementFileSizeBytes: srt.length,
      },
    ]);
    f.mux.getTextTracks.mockResolvedValue([
      {
        id: 'mux-track-old',
        state: 'ready',
        languageCode: 'en',
        name: 'English',
        passthrough: 'legacy-caption-safe',
      },
      {
        id: 'mux-track-new',
        state: 'ready',
        languageCode: 'en',
        name: 'English (updating safe)',
        passthrough: 'replacement-safe',
      },
    ]);
    f.mux.updateTextTrack
      .mockResolvedValueOnce({
        id: 'mux-track-old',
        state: 'ready',
        languageCode: 'en',
        name: 'English (retiring old)',
        passthrough: null,
      })
      .mockResolvedValueOnce({
        id: 'mux-track-new',
        state: 'ready',
        languageCode: 'en',
        name: 'English',
        passthrough: 'replacement-safe',
      });

    await f.service.reconcileAsset('mux-asset-safe');

    expect(f.captionTrack.update).toHaveBeenCalledWith({
      where: { id: captionId },
      data: { muxTrackId: 'mux-track-old', status: 'READY' },
    });
    expect(f.mux.deleteTextTrack).toHaveBeenCalledWith('mux-asset-safe', 'mux-track-old');
  });

  it('preserves the old active subtitle when replacement finalization cannot rename the new track', async () => {
    const f = fixture();
    f.captionTrack.findMany.mockResolvedValueOnce([
      {
        id: captionId,
        muxAssetId: 'mux-asset-safe',
        muxTrackId: 'mux-track-old',
        languageCode: 'en',
        displayLabel: 'English',
        pendingStorageKey: 'subtitles/pending/old.srt',
        mimeType: 'application/x-subrip',
        fileSizeBytes: srt.length,
        replacementMuxTrackId: 'mux-track-new',
        replacementStorageKey: 'subtitles/pending/new.srt',
        replacementMimeType: 'application/x-subrip',
        replacementFileSizeBytes: srt.length,
      },
    ]);
    f.mux.getTextTracks.mockResolvedValue([
      { id: 'mux-track-old', state: 'ready', languageCode: 'en', name: 'English', passthrough: null },
      { id: 'mux-track-new', state: 'ready', languageCode: 'en', name: 'English (updating safe)', passthrough: null },
    ]);
    f.mux.updateTextTrack
      .mockResolvedValueOnce({ id: 'mux-track-old', state: 'ready', languageCode: 'en', name: 'English (retiring old)', passthrough: null })
      .mockRejectedValueOnce(new Error('rename failed'))
      .mockResolvedValueOnce({ id: 'mux-track-old', state: 'ready', languageCode: 'en', name: 'English', passthrough: null });

    await f.service.reconcileAsset('mux-asset-safe');

    expect(f.mux.deleteTextTrack).not.toHaveBeenCalled();
    expect(f.mux.updateTextTrack).toHaveBeenLastCalledWith(
      'mux-asset-safe',
      'mux-track-old',
      { name: 'English' },
    );
  });

  it('marks an errored replacement without demoting the active ready subtitle', async () => {
    const f = fixture();
    f.captionTrack.findMany.mockResolvedValueOnce([
      {
        id: captionId,
        muxAssetId: 'mux-asset-safe',
        muxTrackId: 'mux-track-old',
        languageCode: 'en',
        displayLabel: 'English',
        pendingStorageKey: 'subtitles/pending/old.srt',
        mimeType: 'application/x-subrip',
        fileSizeBytes: srt.length,
        replacementMuxTrackId: 'mux-track-new',
        replacementStorageKey: 'subtitles/pending/new.srt',
        replacementMimeType: 'application/x-subrip',
        replacementFileSizeBytes: srt.length,
      },
    ]);
    f.mux.getTextTracks.mockResolvedValue([
      { id: 'mux-track-old', state: 'ready', languageCode: 'en', name: 'English', passthrough: null },
      { id: 'mux-track-new', state: 'errored', languageCode: 'en', name: 'English (updating safe)', passthrough: null },
    ]);

    await f.service.reconcileAsset('mux-asset-safe');

    expect(f.captionTrack.update).toHaveBeenCalledWith({
      where: { id: captionId },
      data: { replacementStatus: 'ERRORED' },
    });
    expect(f.mux.deleteTextTrack).not.toHaveBeenCalled();
  });

  it('does not finalize the same replacement twice across repeated refreshes', async () => {
    const f = fixture();
    const row = {
      id: captionId,
      muxAssetId: 'mux-asset-safe',
      muxTrackId: 'mux-track-old',
      languageCode: 'en',
      displayLabel: 'English',
      pendingStorageKey: 'subtitles/pending/old.srt',
      mimeType: 'application/x-subrip',
      fileSizeBytes: srt.length,
      replacementMuxTrackId: 'mux-track-new',
      replacementStorageKey: 'subtitles/pending/new.srt',
      replacementMimeType: 'application/x-subrip',
      replacementFileSizeBytes: srt.length,
    };
    f.captionTrack.findMany.mockResolvedValueOnce([row]).mockResolvedValueOnce([]);
    f.mux.getTextTracks.mockResolvedValue([
      { id: 'mux-track-old', state: 'ready', languageCode: 'en', name: 'English', passthrough: null },
      { id: 'mux-track-new', state: 'ready', languageCode: 'en', name: 'English (updating safe)', passthrough: null },
    ]);
    f.mux.updateTextTrack
      .mockResolvedValueOnce({ id: 'mux-track-old', state: 'ready', languageCode: 'en', name: 'English (retiring old)', passthrough: null })
      .mockResolvedValueOnce({ id: 'mux-track-new', state: 'ready', languageCode: 'en', name: 'English', passthrough: null });

    await f.service.reconcileAsset('mux-asset-safe');
    await f.service.reconcileAsset('mux-asset-safe');

    expect(f.mux.deleteTextTrack).toHaveBeenCalledTimes(1);
    expect(f.mux.updateTextTrack).toHaveBeenCalledTimes(2);
  });

  it('marks a failed replacement without changing the ready subtitle track', async () => {
    const f = fixture();
    f.captionTrack.findFirst.mockResolvedValue({
      id: captionId,
      createdById: actor.id,
      muxAssetId: 'mux-asset-safe',
      languageCode: 'en',
      displayLabel: 'English',
      replacementMuxTrackId: null,
      replacementPassthrough: 'replacement-safe',
      replacementStatus: 'UPLOADING',
      replacementStorageKey: 'subtitles/pending/replacement.srt',
      replacementMimeType: 'application/x-subrip',
      replacementFileSizeBytes: srt.length,
    });
    f.storage.inspect.mockRejectedValueOnce(new Error('storage failed'));

    await expect(f.service.completeReplacement(actor, titleId, captionId)).rejects.toMatchObject({
      code: 'CAPTION_REPLACEMENT_FAILED',
      status: 503,
    });
    expect(f.captionTrack.update).toHaveBeenCalledWith({
      where: { id: captionId },
      data: { replacementStatus: 'ERRORED' },
    });
    expect(f.mux.deleteTextTrack).not.toHaveBeenCalled();
  });

  it('keeps the active English Mux track when Mux rejects replacement creation', async () => {
    const f = fixture();
    f.captionTrack.findFirst.mockResolvedValue({
      id: captionId,
      createdById: actor.id,
      muxAssetId: 'mux-asset-safe',
      muxTrackId: 'mux-track-old',
      languageCode: 'en',
      displayLabel: 'English',
      replacementMuxTrackId: null,
      replacementPassthrough: 'replacement-safe',
      replacementStatus: 'UPLOADING',
      replacementStorageKey: 'subtitles/pending/replacement.srt',
      replacementMimeType: 'application/x-subrip',
      replacementFileSizeBytes: srt.length,
    });
    f.mux.createTextTrack.mockRejectedValueOnce(new Error('MUX_TEXT_TRACK_CREATE_FAILED'));

    await expect(f.service.completeReplacement(actor, titleId, captionId)).rejects.toMatchObject({
      code: 'CAPTION_REPLACEMENT_FAILED',
      status: 503,
    });

    expect(f.mux.deleteTextTrack).not.toHaveBeenCalled();
    expect(f.captionTrack.update).toHaveBeenCalledWith({
      where: { id: captionId },
      data: { replacementStatus: 'ERRORED' },
    });
  });

  it('removes only the subtitle tracks and leaves the ready movie media untouched', async () => {
    const f = fixture();
    f.captionTrack.findFirst.mockResolvedValue({
      id: captionId,
      createdById: actor.id,
      muxAssetId: 'mux-asset-safe',
      muxTrackId: 'mux-track-safe',
      replacementMuxTrackId: null,
    });

    await f.service.remove(actor, titleId, captionId);

    expect(f.mux.deleteTextTrack).toHaveBeenCalledWith('mux-asset-safe', 'mux-track-safe');
    expect(f.captionTrack.delete).toHaveBeenCalledWith({ where: { id: captionId } });
    expect(f.prisma.mediaIngestionJob.findFirst).toHaveBeenCalledWith(
      expect.objectContaining({ where: expect.objectContaining({ state: 'READY' }) }),
    );
  });
});
