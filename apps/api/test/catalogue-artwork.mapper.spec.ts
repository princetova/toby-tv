import { describe, expect, it, vi } from 'vitest';

import type { AppConfig } from '../src/config/app-config.js';
import {
  dynamicMuxThumbnailReference,
  resolveCatalogueArtwork,
  resolveEpisodeArtwork,
} from '../src/catalogue/infrastructure/catalogue-artwork.mapper.js';
import { PrismaCatalogueRepository } from '../src/catalogue/infrastructure/prisma-catalogue.repository.js';
import type {
  MuxArtworkSession,
  MuxDownloadSession,
  MuxThumbnailSession,
  PlaybackSession,
  SignMuxArtworkInput,
  SignMuxDownloadInput,
  SignMuxPlaybackInput,
  SignMuxThumbnailInput,
} from '../src/playback/domain/playback.models.js';
import type { MuxPlaybackSigner } from '../src/playback/domain/playback.ports.js';

const config = {
  mux: {
    artworkTokenTtlSeconds: 300,
  },
} as AppConfig;

class ArtworkSigner implements MuxPlaybackSigner {
  fail = false;
  lastInput?: SignMuxArtworkInput;
  lastThumbnailInput?: SignMuxThumbnailInput;

  async createSession(_: SignMuxPlaybackInput): Promise<PlaybackSession> {
    throw new Error('not used');
  }

  async createDownload(
    _: SignMuxDownloadInput,
  ): Promise<MuxDownloadSession> {
    throw new Error('not used');
  }

  createArtwork(input: SignMuxArtworkInput): MuxArtworkSession {
    this.lastInput = input;
    if (this.fail) throw new Error('private signing failure');
    return {
      posterUrl: 'https://image.mux.com/signed/thumbnail.jpg?token=poster',
      backdropUrl: 'https://image.mux.com/signed/thumbnail.jpg?token=backdrop',
      expiresAt: new Date('2026-08-09T12:05:00.000Z'),
    };
  }

  createThumbnail(input: SignMuxThumbnailInput): MuxThumbnailSession {
    this.lastThumbnailInput = input;
    if (this.fail) throw new Error('private signing failure');
    return {
      thumbnailUrl: 'https://image.mux.com/signed/thumbnail.jpg?token=episode',
      expiresAt: new Date('2026-08-09T12:05:00.000Z'),
    };
  }
}

describe('catalogue artwork resolution', () => {
  it('prefers custom poster and backdrop references without invoking Mux', () => {
    const signer = new ArtworkSigner();
    const result = resolveCatalogueArtwork(
      {
        playbackProvider: 'MUX',
        protectedPlaybackRef: 'protected-playback-id',
        posterRef: dynamicMuxThumbnailReference,
        backdropRef: dynamicMuxThumbnailReference,
        customArtwork: [
          { type: 'POSTER', publicRef: 'https://cdn.example.test/poster.jpg?v=2' },
          { type: 'BACKDROP', publicRef: 'https://cdn.example.test/backdrop.jpg?v=3' },
        ],
      },
      signer,
      config,
      new Date(),
    );

    expect(result).toEqual({
      posterRef: 'https://cdn.example.test/poster.jpg?v=2',
      backdropRef: 'https://cdn.example.test/backdrop.jpg?v=3',
      artworkExpiresAt: null,
      posterArtworkExpiresAt: null,
      backdropArtworkExpiresAt: null,
    });
    expect(signer.lastInput).toBeUndefined();
  });

  it('uses custom poster while retaining signed Mux backdrop fallback', () => {
    const signer = new ArtworkSigner();
    const result = resolveCatalogueArtwork(
      {
        playbackProvider: 'MUX',
        protectedPlaybackRef: 'protected-playback-id',
        posterRef: dynamicMuxThumbnailReference,
        backdropRef: dynamicMuxThumbnailReference,
        customArtwork: [
          { type: 'POSTER', publicRef: 'https://cdn.example.test/poster.jpg?v=1' },
        ],
      },
      signer,
      config,
      new Date('2026-08-09T12:00:00.000Z'),
    );

    expect(result.posterRef).toBe('https://cdn.example.test/poster.jpg?v=1');
    expect(result.backdropRef).toContain('image.mux.com');
    expect(result.artworkExpiresAt).toEqual(
      new Date('2026-08-09T12:05:00.000Z'),
    );
    expect(result.posterArtworkExpiresAt).toBeNull();
    expect(result.backdropArtworkExpiresAt).toEqual(
      new Date('2026-08-09T12:05:00.000Z'),
    );
  });

  it('uses the protected ID only to mint temporary artwork references', () => {
    const signer = new ArtworkSigner();
    const now = new Date('2026-08-09T12:00:00.000Z');
    const result = resolveCatalogueArtwork(
      {
        playbackProvider: 'MUX',
        protectedPlaybackRef: 'protected-playback-id',
        posterRef: dynamicMuxThumbnailReference,
        backdropRef: dynamicMuxThumbnailReference,
      },
      signer,
      config,
      now,
    );
    expect(signer.lastInput).toEqual({
      playbackId: 'protected-playback-id',
      now,
      ttlSeconds: 300,
    });
    expect(result).toEqual({
      posterRef: 'https://image.mux.com/signed/thumbnail.jpg?token=poster',
      backdropRef: 'https://image.mux.com/signed/thumbnail.jpg?token=backdrop',
      artworkExpiresAt: new Date('2026-08-09T12:05:00.000Z'),
      posterArtworkExpiresAt: new Date('2026-08-09T12:05:00.000Z'),
      backdropArtworkExpiresAt: new Date('2026-08-09T12:05:00.000Z'),
    });
    expect(JSON.stringify(result)).not.toContain('protected-playback-id');
  });

  it('returns neutral fallback references when signed artwork is unavailable', () => {
    const signer = new ArtworkSigner();
    signer.fail = true;
    expect(
      resolveCatalogueArtwork(
        {
          playbackProvider: 'MUX',
          protectedPlaybackRef: 'protected-playback-id',
          posterRef: dynamicMuxThumbnailReference,
          backdropRef: dynamicMuxThumbnailReference,
        },
        signer,
        config,
        new Date(),
      ),
    ).toEqual({
      posterRef: null,
      backdropRef: null,
      artworkExpiresAt: null,
      posterArtworkExpiresAt: null,
      backdropArtworkExpiresAt: null,
    });
  });

  it('uses a READY episode\'s own protected playback reference for a signed frame', () => {
    const signer = new ArtworkSigner();
    const now = new Date('2026-08-09T12:00:00.000Z');
    expect(
      resolveEpisodeArtwork(
        {
          artworkRef: null,
          playbackProvider: 'MUX',
          protectedPlaybackRef: 'episode-protected-playback-id',
          hasReadyMedia: true,
        },
        signer,
        config,
        now,
      ),
    ).toEqual({
      artworkRef: 'https://image.mux.com/signed/thumbnail.jpg?token=episode',
      artworkExpiresAt: new Date('2026-08-09T12:05:00.000Z'),
    });
    expect(signer.lastThumbnailInput).toEqual({
      playbackId: 'episode-protected-playback-id',
      now,
      ttlSeconds: 300,
      timeSeconds: 10,
      width: 640,
      height: 360,
      fitMode: 'crop',
    });
  });

  it('keeps the existing episode artwork fallback when no matching READY media exists', () => {
    const signer = new ArtworkSigner();
    expect(
      resolveEpisodeArtwork(
        {
          artworkRef: 'https://cdn.example.test/manual-episode.jpg',
          playbackProvider: 'MUX',
          protectedPlaybackRef: 'episode-protected-playback-id',
          hasReadyMedia: false,
        },
        signer,
        config,
        new Date(),
      ),
    ).toEqual({
      artworkRef: 'https://cdn.example.test/manual-episode.jpg',
      artworkExpiresAt: null,
    });
    expect(signer.lastThumbnailInput).toBeUndefined();
  });

  it('returns a signed thumbnail only for a visible episode with matching READY media', async () => {
    const signer = new ArtworkSigner();
    const seasonQuery = vi.fn().mockResolvedValue({ id: 'season-id' });
    const repository = new PrismaCatalogueRepository(
      {
        catalogueSeason: { findFirst: seasonQuery },
        catalogueEpisode: {
          findMany: vi.fn().mockResolvedValue([
            {
              id: 'episode-id',
              episodeNumber: 1,
              title: 'Dream',
              synopsis: 'The first match begins.',
              runtimeMinutes: 24,
              artworkRef: null,
              availableFrom: null,
              availableUntil: null,
              playbackProvider: 'MUX',
              protectedPlaybackRef: 'episode-protected-playback-id',
              mediaIngestionJobs: [
                { protectedPlaybackRef: 'episode-protected-playback-id' },
              ],
            },
          ]),
        },
      } as never,
      signer,
      config,
    );

    await expect(
      repository.findEpisodes('blue-lock', 1, new Date('2026-08-09T12:00:00.000Z')),
    ).resolves.toEqual([
      expect.objectContaining({
        artworkRef:
          'https://image.mux.com/signed/thumbnail.jpg?token=episode',
        playbackAvailable: true,
      }),
    ]);
    expect(signer.lastThumbnailInput?.playbackId).toBe(
      'episode-protected-playback-id',
    );
    expect(seasonQuery).toHaveBeenCalledOnce();
  });

  it('does not expose a signed thumbnail when the episode season is not viewer-visible', async () => {
    const signer = new ArtworkSigner();
    const seasonQuery = vi.fn().mockResolvedValue(null);
    const repository = new PrismaCatalogueRepository(
      { catalogueSeason: { findFirst: seasonQuery } } as never,
      signer,
      config,
    );

    await expect(
      repository.findEpisodes('unpublished-series', 1, new Date()),
    ).resolves.toBeNull();
    expect(signer.lastThumbnailInput).toBeUndefined();
    expect(seasonQuery).toHaveBeenCalledWith(
      expect.objectContaining({
        where: expect.objectContaining({ seasonNumber: 1 }),
      }),
    );
  });
});
