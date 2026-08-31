import { describe, expect, it, vi } from 'vitest';

import type { MuxIngestionGateway } from '../src/admin/domain/media-ingestion.ports.js';
import type { FirebaseIdentity } from '../src/auth/domain/auth.models.js';
import { AccessTokenGuard } from '../src/auth/presentation/access-token.guard.js';
import { viewerTitleVisibility } from '../src/catalogue/infrastructure/catalogue-visibility.js';
import type { AppConfig } from '../src/config/app-config.js';
import { DownloadService } from '../src/downloads/application/download.service.js';
import type {
  DownloadRepository,
  DownloadableMovie,
} from '../src/downloads/domain/download.models.js';
import { PrismaDownloadRepository } from '../src/downloads/infrastructure/prisma-download.repository.js';
import { DownloadController } from '../src/downloads/presentation/download.controller.js';
import type { MuxPlaybackSigner } from '../src/playback/domain/playback.ports.js';
import type { PrismaService } from '../src/prisma/prisma.service.js';

const titleId = '10000000-0000-4000-8000-000000000001';
const profileId = '20000000-0000-4000-8000-000000000001';
const identity: FirebaseIdentity = {
  uid: 'firebase-viewer-a',
  email: 'viewer-a@example.com',
  emailVerified: true,
};
const movie: DownloadableMovie = {
  profileId,
  titleId,
  protectedPlaybackId: 'current-protected-playback-id',
  muxAssetId: 'current-private-mux-asset-id',
};
const config = {
  mux: {
    playbackTokenTtlSeconds: 300,
    downloadTokenTtlSeconds: 7_200,
  },
} as AppConfig;

describe('DownloadService', () => {
  it('requires a verified Firebase identity before repository access', async () => {
    const { service, repository } = setup();

    await expect(
      service.createSession(
        { ...identity, emailVerified: false },
        { titleId, quality: '720P' },
      ),
    ).rejects.toMatchObject({ status: 403, code: 'EMAIL_NOT_VERIFIED' });
    expect(repository.findDownloadableMovie).not.toHaveBeenCalled();
  });

  it('returns a generic 404 when no authorized movie is available', async () => {
    const { service, repository } = setup();
    repository.findDownloadableMovie.mockResolvedValueOnce(null);

    await expect(
      service.createSession(identity, { titleId, quality: '720P' }),
    ).rejects.toMatchObject({
      status: 404,
      code: 'DOWNLOAD_UNAVAILABLE',
      message: 'This download is not available.',
    });
  });

  it.each([
    ['DATA_SAVER', '360p'],
    ['480P', '480p'],
    ['720P', '720p'],
  ] as const)(
    'creates one missing %s rendition as %s and returns PREPARING',
    async (quality, resolution) => {
      const { service, gateway } = setup();
      gateway.getStaticRenditions.mockResolvedValueOnce([]);

      const result = await service.createSession(identity, {
        titleId,
        quality,
      });

      expect(gateway.createStaticRendition).toHaveBeenCalledOnce();
      expect(gateway.createStaticRendition).toHaveBeenCalledWith(
        movie.muxAssetId,
        resolution,
      );
      expect(result).toEqual({
        status: 'PREPARING',
        quality,
        message: 'Your offline copy is being prepared.',
        retryAfterSeconds: 5,
      });
    },
  );

  it('returns PREPARING without creating an existing rendition', async () => {
    const { service, gateway } = setup();
    gateway.getStaticRenditions.mockResolvedValueOnce([
      rendition('720p', 'preparing'),
    ]);

    const result = await service.createSession(identity, {
      titleId,
      quality: '720P',
    });

    expect(result.status).toBe('PREPARING');
    expect(result.retryAfterSeconds).toBe(5);
    expect(gateway.createStaticRendition).not.toHaveBeenCalled();
  });

  it.each([
    ['480P', '480p'],
    ['720P', '720p'],
  ] as const)(
    'creates missing %s once and a subsequent lookup reaches READY',
    async (quality, resolution) => {
      const { service, gateway, signer } = setup();
      gateway.getStaticRenditions
        .mockResolvedValueOnce([])
        .mockResolvedValueOnce([
          rendition(resolution, 'ready', `${resolution}.mp4`),
        ]);
      signer.createDownload.mockResolvedValueOnce({
        downloadUrl:
          'https://stream.mux.com/protected/rendition.mp4?token=temporary-video-token',
        expiresAt: '2026-08-25T12:05:00.000Z',
      });

      const first = await service.createSession(identity, { titleId, quality });
      const second = await service.createSession(identity, {
        titleId,
        quality,
      });

      expect(first.status).toBe('PREPARING');
      expect(second.status).toBe('READY');
      expect(gateway.createStaticRendition).toHaveBeenCalledTimes(1);
      expect(gateway.createStaticRendition).toHaveBeenCalledWith(
        movie.muxAssetId,
        resolution,
      );
      expect(signer.createDownload).toHaveBeenCalledWith(
        expect.objectContaining({ renditionName: `${resolution}.mp4` }),
      );
    },
  );

  it('maps a skipped rendition to UNAVAILABLE', async () => {
    const { service, gateway } = setup();
    gateway.getStaticRenditions.mockResolvedValueOnce([
      rendition('480p', 'skipped'),
    ]);

    const result = await service.createSession(identity, {
      titleId,
      quality: '480P',
    });

    expect(result).toMatchObject({ status: 'UNAVAILABLE', quality: '480P' });
  });

  it('maps an errored rendition to FAILED', async () => {
    const { service, gateway } = setup();
    gateway.getStaticRenditions.mockResolvedValueOnce([
      rendition('360p', 'errored'),
    ]);

    const result = await service.createSession(identity, {
      titleId,
      quality: 'DATA_SAVER',
    });

    expect(result).toMatchObject({ status: 'FAILED', quality: 'DATA_SAVER' });
  });

  it('signs a short-lived READY rendition without exposing its asset id', async () => {
    const { service, gateway, signer } = setup();
    gateway.getStaticRenditions.mockResolvedValueOnce([
      rendition('720p', 'ready', '720p.mp4'),
    ]);
    signer.createDownload.mockResolvedValueOnce({
      downloadUrl:
        'https://stream.mux.com/protected/720p.mp4?token=temporary-video-token',
      expiresAt: '2026-08-25T12:05:00.000Z',
    });

    const result = await service.createSession(identity, {
      titleId,
      quality: '720P',
    });

    expect(signer.createDownload).toHaveBeenCalledOnce();
    expect(signer.createDownload).toHaveBeenCalledWith(
      expect.objectContaining({
        playbackId: movie.protectedPlaybackId,
        renditionName: '720p.mp4',
        ttlSeconds: 7_200,
      }),
    );
    expect(result).toEqual({
      status: 'READY',
      quality: '720P',
      message: 'Your offline copy is ready.',
      downloadUrl:
        'https://stream.mux.com/protected/720p.mp4?token=temporary-video-token',
      expiresAt: '2026-08-25T12:05:00.000Z',
    });
    expect(JSON.stringify(result)).not.toContain(movie.muxAssetId);
  });

  it('sanitizes a Mux rendition lookup failure', async () => {
    const { service, gateway } = setup();
    gateway.getStaticRenditions.mockRejectedValueOnce(
      new Error('private provider response'),
    );

    const failure = service.createSession(identity, {
      titleId,
      quality: '720P',
    });
    await expect(failure).rejects.toMatchObject({
      status: 503,
      code: 'DOWNLOAD_UNAVAILABLE',
      message: 'This download is not available.',
    });
    await expect(failure).rejects.not.toThrow('private provider response');
  });

  it('re-fetches once after a duplicate creation race', async () => {
    const { service, gateway } = setup();
    gateway.getStaticRenditions
      .mockResolvedValueOnce([])
      .mockResolvedValueOnce([rendition('720p', 'preparing')]);
    gateway.createStaticRendition.mockRejectedValueOnce(
      new Error('already exists'),
    );

    const result = await service.createSession(identity, {
      titleId,
      quality: '720P',
    });

    expect(gateway.createStaticRendition).toHaveBeenCalledOnce();
    expect(gateway.getStaticRenditions).toHaveBeenCalledTimes(2);
    expect(result.status).toBe('PREPARING');
  });
});

describe('PrismaDownloadRepository', () => {
  it('uses viewer visibility and the newest matching READY ingestion job', async () => {
    const now = new Date('2026-08-25T12:00:00.000Z');
    const prisma = {
      viewingProfile: {
        findFirst: vi.fn().mockResolvedValue({ id: profileId }),
      },
      catalogueTitle: {
        findFirst: vi.fn().mockResolvedValue({
          id: titleId,
          protectedPlaybackRef: movie.protectedPlaybackId,
        }),
      },
      mediaIngestionJob: {
        findFirst: vi.fn().mockResolvedValue({ muxAssetId: movie.muxAssetId }),
      },
    };
    const repository = new PrismaDownloadRepository(
      prisma as unknown as PrismaService,
    );

    await expect(
      repository.findDownloadableMovie({
        firebaseUid: identity.uid,
        titleId,
        now,
      }),
    ).resolves.toEqual(movie);
    expect(prisma.viewingProfile.findFirst).toHaveBeenCalledWith(
      expect.objectContaining({
        where: { user: { firebaseUid: identity.uid, status: 'ACTIVE' } },
      }),
    );
    expect(prisma.catalogueTitle.findFirst).toHaveBeenCalledWith(
      expect.objectContaining({
        where: expect.objectContaining({
          id: titleId,
          kind: 'MOVIE',
          playbackProvider: 'MUX',
          AND: [viewerTitleVisibility(now)],
        }),
      }),
    );
    expect(prisma.mediaIngestionJob.findFirst).toHaveBeenCalledWith({
      where: {
        titleId,
        state: 'READY',
        muxAssetId: { not: null },
        protectedPlaybackRef: movie.protectedPlaybackId,
      },
      orderBy: [{ updatedAt: 'desc' }, { id: 'desc' }],
      select: { muxAssetId: true },
    });
  });
});

describe('DownloadController protections', () => {
  it('requires Firebase authentication and sends no-store', async () => {
    const guards = Reflect.getMetadata('__guards__', DownloadController);
    expect(guards).toContain(AccessTokenGuard);
    const service = {
      createSession: vi.fn().mockResolvedValue({
        status: 'PREPARING',
        quality: '720P',
        message: 'Your offline copy is being prepared.',
        retryAfterSeconds: 5,
      }),
    };
    const controller = new DownloadController(
      service as unknown as DownloadService,
    );
    const headers = new Map<string, string>();

    await controller.createSession(
      identity,
      { titleId, quality: '720P' },
      {
        setHeader(name: string, value: string) {
          headers.set(name, value);
        },
      } as never,
    );

    expect(headers.get('Cache-Control')).toBe('no-store');
    expect(service.createSession).toHaveBeenCalledWith(identity, {
      titleId,
      quality: '720P',
    });
  });
});

function setup() {
  const repository = {
    findDownloadableMovie: vi.fn().mockResolvedValue(movie),
  };
  const gateway = {
    getStaticRenditions: vi.fn().mockResolvedValue([]),
    createStaticRendition: vi.fn().mockResolvedValue(undefined),
  };
  const signer = {
    createDownload: vi.fn(),
  };
  return {
    service: new DownloadService(
      repository as unknown as DownloadRepository,
      gateway as unknown as MuxIngestionGateway,
      signer as unknown as MuxPlaybackSigner,
      config,
    ),
    repository,
    gateway,
    signer,
  };
}

function rendition(
  resolution: '360p' | '480p' | '720p',
  state: 'preparing' | 'ready' | 'errored' | 'skipped',
  name: string | null = null,
) {
  return {
    id: `${resolution}-rendition`,
    resolution,
    state,
    name,
  };
}
