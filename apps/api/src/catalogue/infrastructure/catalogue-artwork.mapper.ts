import type { AppConfig } from '../../config/app-config.js';
import type { MuxPlaybackSigner } from '../../playback/domain/playback.ports.js';

export const dynamicMuxThumbnailReference = 'mux-thumbnail://protected';

interface ArtworkSource {
  readonly playbackProvider: 'MUX' | null;
  readonly protectedPlaybackRef: string | null;
  readonly posterRef: string | null;
  readonly backdropRef: string | null;
}

export function resolveCatalogueArtwork(
  source: ArtworkSource,
  signer: MuxPlaybackSigner,
  config: AppConfig,
  now: Date,
) {
  const dynamicPoster = source.posterRef === dynamicMuxThumbnailReference;
  const dynamicBackdrop = source.backdropRef === dynamicMuxThumbnailReference;
  if (!dynamicPoster && !dynamicBackdrop) {
    return {
      posterRef: source.posterRef,
      backdropRef: source.backdropRef,
      artworkExpiresAt: null,
    };
  }
  if (source.playbackProvider !== 'MUX' || !source.protectedPlaybackRef) {
    return {
      posterRef: dynamicPoster ? null : source.posterRef,
      backdropRef: dynamicBackdrop ? null : source.backdropRef,
      artworkExpiresAt: null,
    };
  }
  try {
    const artwork = signer.createArtwork({
      playbackId: source.protectedPlaybackRef,
      now,
      ttlSeconds: config.mux.artworkTokenTtlSeconds,
    });
    return {
      posterRef: dynamicPoster ? artwork.posterUrl : source.posterRef,
      backdropRef: dynamicBackdrop ? artwork.backdropUrl : source.backdropRef,
      artworkExpiresAt: artwork.expiresAt,
    };
  } catch {
    return {
      posterRef: dynamicPoster ? null : source.posterRef,
      backdropRef: dynamicBackdrop ? null : source.backdropRef,
      artworkExpiresAt: null,
    };
  }
}
