import { describe, expect, it } from 'vitest';

import type { AppConfig } from '../src/config/app-config.js';
import {
  dynamicMuxThumbnailReference,
  resolveCatalogueArtwork,
} from '../src/catalogue/infrastructure/catalogue-artwork.mapper.js';
import type {
  MuxArtworkSession,
  PlaybackSession,
  SignMuxArtworkInput,
  SignMuxPlaybackInput,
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

  async createSession(_: SignMuxPlaybackInput): Promise<PlaybackSession> {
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
}

describe('catalogue artwork resolution', () => {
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
    });
  });
});
