import {
  generateKeyPairSync,
  verify,
} from 'node:crypto';

import { describe, expect, it, vi } from 'vitest';

import type { FirebaseIdentity } from '../src/auth/domain/auth.models.js';
import { AccessTokenGuard } from '../src/auth/presentation/access-token.guard.js';
import type { AppConfig } from '../src/config/app-config.js';
import { PlaybackService } from '../src/playback/application/playback.service.js';
import type {
  FindPlayableContentInput,
  MuxArtworkSession,
  MuxDownloadSession,
  MuxThumbnailSession,
  PlayableContent,
  PlaybackSession,
  SignMuxDownloadInput,
  SignMuxPlaybackInput,
  SignMuxThumbnailInput,
} from '../src/playback/domain/playback.models.js';
import type {
  MuxPlaybackSigner,
  PlaybackRepository,
} from '../src/playback/domain/playback.ports.js';
import { Rs256MuxPlaybackSigner } from '../src/playback/infrastructure/mux-playback.signer.js';
import { PrismaPlaybackRepository } from '../src/playback/infrastructure/prisma-playback.repository.js';
import { PlaybackController } from '../src/playback/presentation/playback.controller.js';

const titleId = '10000000-0000-4000-8000-000000000001';
const profileId = '20000000-0000-4000-8000-000000000001';
const protectedPlaybackId = 'signed-playback-id';
const identity: FirebaseIdentity = {
  uid: 'firebase-viewer-a',
  email: 'viewer-a@example.com',
  emailVerified: true,
};

const baseConfig = {
  mux: {
    signingKeyId: 'test-key-id',
    signingPrivateKeyBase64: 'not-returned-to-viewers',
    playbackTokenTtlSeconds: 300,
    downloadTokenTtlSeconds: 7_200,
    artworkTokenTtlSeconds: 300,
  },
} as AppConfig;

class OwnerBoundRepository implements PlaybackRepository {
  lastInput?: FindPlayableContentInput;
  available = true;
  subtitleTracks: PlayableContent['subtitleTracks'] = [];

  async findPlayableContent(
    input: FindPlayableContentInput,
  ): Promise<PlayableContent | null> {
    this.lastInput = input;
    if (!this.available || input.firebaseUid !== identity.uid) return null;
    return {
      profileId,
      titleId,
      episodeId: input.episodeId,
      provider: 'MUX',
      protectedPlaybackId,
      mediaAssetId: titleId,
      subtitleTracks: this.subtitleTracks,
    };
  }
}

class MemorySigner implements MuxPlaybackSigner {
  lastInput?: SignMuxPlaybackInput;
  fail = false;

  async createSession(input: SignMuxPlaybackInput): Promise<PlaybackSession> {
    this.lastInput = input;
    if (this.fail) throw new Error('private signing failure');
    return {
      playbackUrl: 'https://stream.mux.com/signed.m3u8?token=viewer-token',
      expiresAt: '2026-08-09T12:05:00.000Z',
    };
  }

  async createDownload(
    _: SignMuxDownloadInput,
  ): Promise<MuxDownloadSession> {
    throw new Error('not used');
  }

  createArtwork(): MuxArtworkSession {
    return {
      posterUrl: 'https://image.mux.com/signed/thumbnail.jpg?token=temporary',
      backdropUrl: 'https://image.mux.com/signed/thumbnail.jpg?token=temporary',
      expiresAt: new Date('2026-08-09T12:05:00.000Z'),
    };
  }

  createThumbnail(_: SignMuxThumbnailInput): MuxThumbnailSession {
    return {
      thumbnailUrl: 'https://image.mux.com/signed/thumbnail.jpg?token=temporary',
      expiresAt: new Date('2026-08-09T12:05:00.000Z'),
    };
  }
}

describe('PlaybackService authorization', () => {
  it('requires a verified Firebase identity', async () => {
    const service = new PlaybackService(
      new OwnerBoundRepository(),
      new MemorySigner(),
      baseConfig,
    );
    await expect(
      service.createSession({ ...identity, emailVerified: false }, { titleId }),
    ).rejects.toMatchObject({ status: 403, code: 'EMAIL_NOT_VERIFIED' });
  });

  it('uses the verified uid ownership boundary and rejects another account', async () => {
    const repository = new OwnerBoundRepository();
    const service = new PlaybackService(
      repository,
      new MemorySigner(),
      baseConfig,
    );
    await expect(
      service.createSession(
        { ...identity, uid: 'firebase-viewer-b' },
        { titleId },
      ),
    ).rejects.toMatchObject({ status: 404, code: 'PLAYBACK_UNAVAILABLE' });
    expect(repository.lastInput?.firebaseUid).toBe('firebase-viewer-b');
  });

  it('rejects unpublished, unavailable, or unplayable content generically', async () => {
    const repository = new OwnerBoundRepository();
    repository.available = false;
    const service = new PlaybackService(
      repository,
      new MemorySigner(),
      baseConfig,
    );
    await expect(service.createSession(identity, { titleId })).rejects.toMatchObject({
      status: 404,
      code: 'PLAYBACK_UNAVAILABLE',
    });
  });

  it('returns the temporary viewer URL plus only safe ready-track presentation', async () => {
    const signer = new MemorySigner();
    const service = new PlaybackService(
      new OwnerBoundRepository(),
      signer,
      baseConfig,
    );
    const result = await service.createSession(identity, { titleId });
    expect(signer.lastInput).toMatchObject({
      playbackId: protectedPlaybackId,
      ttlSeconds: 300,
    });
    expect(result).toEqual({
      playbackUrl: 'https://stream.mux.com/signed.m3u8?token=viewer-token',
      expiresAt: '2026-08-09T12:05:00.000Z',
      mediaAssetId: titleId,
      subtitleTracks: [],
    });
    expect(JSON.stringify(result)).not.toContain(
      baseConfig.mux.signingPrivateKeyBase64,
    );
  });
});

describe('RS256 Mux playback signer', () => {
  it('creates the required short-lived claims and a valid RS256 signature', async () => {
    const { privateKey, publicKey } = generateKeyPairSync('rsa', {
      modulusLength: 2048,
    });
    const privatePem = privateKey.export({ type: 'pkcs8', format: 'pem' });
    const config = {
      ...baseConfig,
      mux: {
        ...baseConfig.mux,
        signingPrivateKeyBase64: Buffer.from(privatePem).toString('base64'),
      },
    } as AppConfig;
    const signer = new Rs256MuxPlaybackSigner(config);
    const now = new Date('2026-08-09T12:00:00.000Z');
    const result = await signer.createSession({
      playbackId: protectedPlaybackId,
      now,
      ttlSeconds: 300,
    });
    const token = new URL(result.playbackUrl).searchParams.get('token')!;
    const [encodedHeader, encodedPayload, encodedSignature] = token.split('.');
    const header = JSON.parse(
      Buffer.from(encodedHeader!, 'base64url').toString('utf8'),
    );
    const payload = JSON.parse(
      Buffer.from(encodedPayload!, 'base64url').toString('utf8'),
    );
    expect(header).toMatchObject({
      alg: 'RS256',
      typ: 'JWT',
      kid: 'test-key-id',
    });
    expect(payload).toEqual({
      sub: protectedPlaybackId,
      aud: 'v',
      exp: Math.floor(now.getTime() / 1000) + 300,
      kid: 'test-key-id',
    });
    expect(
      verify(
        'RSA-SHA256',
        Buffer.from(`${encodedHeader}.${encodedPayload}`),
        publicKey,
        Buffer.from(encodedSignature!, 'base64url'),
      ),
    ).toBe(true);
    expect(result.expiresAt).toBe('2026-08-09T12:05:00.000Z');
  });

  it('creates short-lived thumbnail URLs with the Mux thumbnail audience', () => {
    const { privateKey, publicKey } = generateKeyPairSync('rsa', {
      modulusLength: 2048,
    });
    const privatePem = privateKey.export({ type: 'pkcs8', format: 'pem' });
    const signer = new Rs256MuxPlaybackSigner({
      ...baseConfig,
      mux: {
        ...baseConfig.mux,
        signingPrivateKeyBase64: Buffer.from(privatePem).toString('base64'),
      },
    } as AppConfig);
    const now = new Date('2026-08-09T12:00:00.000Z');
    const artwork = signer.createArtwork({
      playbackId: protectedPlaybackId,
      now,
      ttlSeconds: 300,
    });
    const poster = new URL(artwork.posterUrl);
    const backdrop = new URL(artwork.backdropUrl);
    const token = poster.searchParams.get('token')!;
    const backdropToken = backdrop.searchParams.get('token')!;
    const [encodedHeader, encodedPayload, encodedSignature] = token.split('.');
    const payload = JSON.parse(
      Buffer.from(encodedPayload!, 'base64url').toString('utf8'),
    );
    expect(payload).toMatchObject({
      sub: protectedPlaybackId,
      aud: 't',
      exp: Math.floor(now.getTime() / 1000) + 300,
      kid: 'test-key-id',
      time: 10,
      width: 600,
      height: 900,
      fit_mode: 'smartcrop',
    });
    expect(
      verify(
        'RSA-SHA256',
        Buffer.from(`${encodedHeader}.${encodedPayload}`),
        publicKey,
        Buffer.from(encodedSignature!, 'base64url'),
      ),
    ).toBe(true);
    expect(poster.host).toBe('image.mux.com');
    expect([...poster.searchParams.keys()]).toEqual(['token']);
    expect([...backdrop.searchParams.keys()]).toEqual(['token']);
    expect(
      JSON.parse(
        Buffer.from(backdropToken.split('.')[1]!, 'base64url').toString('utf8'),
      ),
    ).toMatchObject({
      aud: 't',
      time: 10,
      width: 1280,
      height: 720,
      fit_mode: 'smartcrop',
    });
    expect(artwork.expiresAt.toISOString()).toBe('2026-08-09T12:05:00.000Z');
    expect(JSON.stringify(artwork)).not.toContain(
      baseConfig.mux.signingPrivateKeyBase64,
    );
  });

  it('authorizes a selected track only when it belongs to the exact media asset', async () => {
    const repository = new OwnerBoundRepository();
    repository.subtitleTracks = [
      {
        id: '50000000-0000-4000-8000-000000000001',
        mediaAssetId: titleId,
        languageCode: 'fr',
        displayLabel: 'French',
      },
    ];
    const signer = new MemorySigner();
    const service = new PlaybackService(repository, signer, baseConfig);

    const result = await service.createSession(identity, {
      titleId,
      subtitleTrackId: '50000000-0000-4000-8000-000000000001',
    });
    expect(signer.lastInput?.defaultSubtitleLanguageCode).toBe('fr');
    expect(result.subtitleTracks).toHaveLength(1);

    await expect(
      service.createSession(identity, {
        titleId,
        subtitleTrackId: '50000000-0000-4000-8000-000000000099',
      }),
    ).rejects.toMatchObject({ code: 'PLAYBACK_UNAVAILABLE', status: 404 });
  });

  it('creates a short-lived static MP4 URL with the video audience', async () => {
    const { privateKey, publicKey } = generateKeyPairSync('rsa', {
      modulusLength: 2048,
    });
    const privatePem = privateKey.export({ type: 'pkcs8', format: 'pem' });
    const signer = new Rs256MuxPlaybackSigner({
      ...baseConfig,
      mux: {
        ...baseConfig.mux,
        signingPrivateKeyBase64: Buffer.from(privatePem).toString('base64'),
      },
    } as AppConfig);
    const now = new Date('2026-08-09T12:00:00.000Z');
    const download = await signer.createDownload({
      playbackId: protectedPlaybackId,
      renditionName: '720p.mp4',
      now,
      ttlSeconds: 300,
    });
    const url = new URL(download.downloadUrl);
    const token = url.searchParams.get('token')!;
    const [encodedHeader, encodedPayload, encodedSignature] = token.split('.');
    const payload = JSON.parse(
      Buffer.from(encodedPayload!, 'base64url').toString('utf8'),
    );
    expect(payload).toMatchObject({
      sub: protectedPlaybackId,
      aud: 'v',
      exp: Math.floor(now.getTime() / 1000) + 300,
      kid: 'test-key-id',
    });
    expect(
      verify(
        'RSA-SHA256',
        Buffer.from(`${encodedHeader}.${encodedPayload}`),
        publicKey,
        Buffer.from(encodedSignature!, 'base64url'),
      ),
    ).toBe(true);
    expect(url.origin).toBe('https://stream.mux.com');
    expect(url.pathname).toBe(`/${protectedPlaybackId}/720p.mp4`);
    expect(download.expiresAt).toBe('2026-08-09T12:05:00.000Z');
  });
});

describe('PlaybackController protections', () => {
  it('returns HTTP 200 so Flutter accepts a successfully created session', () => {
    const status = Reflect.getMetadata(
      '__httpCode__',
      PlaybackController.prototype.createSession,
    );
    expect(status).toBe(200);
  });

  it('requires the Firebase access-token guard and sends no-store', async () => {
    const guards = Reflect.getMetadata('__guards__', PlaybackController);
    expect(guards).toContain(AccessTokenGuard);
    const service = {
      createSession: async () => ({
        playbackUrl: 'https://stream.mux.com/signed.m3u8?token=temporary',
        expiresAt: '2026-08-09T12:05:00.000Z',
      }),
    };
    const controller = new PlaybackController(
      service as unknown as PlaybackService,
    );
    const headers = new Map<string, string>();
    const response = {
      setHeader(name: string, value: string) {
        headers.set(name, value);
      },
    };
    await controller.createSession(
      identity,
      { titleId },
      response as never,
    );
    expect(headers.get('Cache-Control')).toBe('no-store');
  });
});

describe('PrismaPlaybackRepository ready-media authorization', () => {
  const now = new Date('2026-10-08T08:00:00.000Z');

  it('finds a published READY movie only when its media matches the protected playback reference', async () => {
    const mediaJob = vi.fn().mockResolvedValue({
      id: 'movie-media-job',
      captionTracks: [],
    });
    const repository = new PrismaPlaybackRepository({
      viewingProfile: { findFirst: vi.fn().mockResolvedValue({ id: profileId }) },
      catalogueTitle: {
        findFirst: vi.fn().mockResolvedValue({
          id: titleId,
          protectedPlaybackRef: protectedPlaybackId,
        }),
      },
      mediaIngestionJob: { findFirst: mediaJob },
    } as never);

    await expect(
      repository.findPlayableContent({
        firebaseUid: identity.uid,
        titleId,
        episodeId: null,
        now,
      }),
    ).resolves.toMatchObject({
      titleId,
      episodeId: null,
      mediaAssetId: 'movie-media-job',
    });
    expect(mediaJob).toHaveBeenCalledWith(expect.objectContaining({
      where: expect.objectContaining({
        state: 'READY',
        protectedPlaybackRef: protectedPlaybackId,
      }),
    }));
  });

  it('finds a published series episode only with matching READY episode media', async () => {
    const episodeQuery = vi.fn().mockResolvedValue({
      id: 'episode-id',
      protectedPlaybackRef: protectedPlaybackId,
      season: { seriesId: titleId },
      mediaIngestionJobs: [
        {
          id: 'episode-media-job',
          protectedPlaybackRef: protectedPlaybackId,
          captionTracks: [],
        },
      ],
    });
    const repository = new PrismaPlaybackRepository({
      viewingProfile: { findFirst: vi.fn().mockResolvedValue({ id: profileId }) },
      catalogueEpisode: { findFirst: episodeQuery },
    } as never);

    await expect(
      repository.findPlayableContent({
        firebaseUid: identity.uid,
        titleId,
        episodeId: 'episode-id',
        now,
      }),
    ).resolves.toMatchObject({
      titleId,
      episodeId: 'episode-id',
      mediaAssetId: 'episode-media-job',
    });
    finalEpisodeQueryChecks(episodeQuery, titleId);
  });

  it('rejects an unpublished episode, a draft season, or an episode without READY media', async () => {
    const episodeQuery = vi
        .fn()
        .mockResolvedValueOnce(null)
        .mockResolvedValueOnce(null)
        .mockResolvedValueOnce({
          id: 'episode-id',
          protectedPlaybackRef: protectedPlaybackId,
          season: { seriesId: titleId },
          mediaIngestionJobs: [],
        });
    const repository = new PrismaPlaybackRepository({
      viewingProfile: { findFirst: vi.fn().mockResolvedValue({ id: profileId }) },
      catalogueEpisode: { findFirst: episodeQuery },
    } as never);

    for (var index = 0; index < 3; index++) {
      await expect(
        repository.findPlayableContent({
          firebaseUid: identity.uid,
          titleId,
          episodeId: 'episode-id',
          now,
        }),
      ).resolves.toBeNull();
    }
    expect(episodeQuery).toHaveBeenCalledTimes(3);
    finalEpisodeQueryChecks(episodeQuery, titleId);
  });
});

function finalEpisodeQueryChecks(
  query: ReturnType<typeof vi.fn>,
  expectedTitleId: string,
) {
  const options = query.mock.calls.at(-1)?.[0];
  expect(options.where).toMatchObject({
    playbackProvider: 'MUX',
    protectedPlaybackRef: { not: null },
    season: { seriesId: expectedTitleId },
  });
  expect(options.where.AND[0]).toMatchObject({
    publicationState: 'PUBLISHED',
  });
  expect(options.where.season.AND[0]).toMatchObject({
    publicationState: 'PUBLISHED',
  });
  expect(options.select.mediaIngestionJobs.where).toEqual({
    state: 'READY',
    muxAssetId: { not: null },
    protectedPlaybackRef: { not: null },
  });
}
