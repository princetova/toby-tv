import type { AppConfig } from '../../config/app-config.js';
import type { MuxPlaybackSigner } from '../../playback/domain/playback.ports.js';

export const dynamicMuxThumbnailReference = 'mux-thumbnail://protected';

interface ArtworkSource {
  readonly playbackProvider: 'MUX' | null;
  readonly protectedPlaybackRef: string | null;
  readonly posterRef: string | null;
  readonly backdropRef: string | null;
  readonly customArtwork?: readonly {
    readonly type: 'POSTER' | 'BACKDROP';
    readonly publicRef: string;
  }[];
}

interface EpisodeArtworkSource {
  readonly artworkRef: string | null;
  readonly playbackProvider: 'MUX' | null;
  readonly protectedPlaybackRef: string | null;
  readonly hasReadyMedia: boolean;
}

export function resolveEpisodeArtwork(
  source: EpisodeArtworkSource,
  signer: MuxPlaybackSigner,
  config: AppConfig,
  now: Date,
) {
  if (
    !source.hasReadyMedia ||
    source.playbackProvider !== 'MUX' ||
    !source.protectedPlaybackRef
  ) {
    return { artworkRef: source.artworkRef, artworkExpiresAt: null };
  }
  try {
    const thumbnail = signer.createThumbnail({
      playbackId: source.protectedPlaybackRef,
      now,
      ttlSeconds: config.mux.artworkTokenTtlSeconds,
      timeSeconds: 10,
      width: 640,
      height: 360,
      fitMode: 'crop',
    });
    return {
      artworkRef: thumbnail.thumbnailUrl,
      artworkExpiresAt: thumbnail.expiresAt,
    };
  } catch {
    return { artworkRef: source.artworkRef, artworkExpiresAt: null };
  }
}

export function resolveCatalogueArtwork(
  source: ArtworkSource,
  signer: MuxPlaybackSigner,
  config: AppConfig,
  now: Date,
) {
  const customPoster = source.customArtwork?.find(
    (artwork) => artwork.type === 'POSTER',
  )?.publicRef;
  const customBackdrop = source.customArtwork?.find(
    (artwork) => artwork.type === 'BACKDROP',
  )?.publicRef;
  const dynamicPoster =
    !customPoster && source.posterRef === dynamicMuxThumbnailReference;
  const dynamicBackdrop =
    !customBackdrop && source.backdropRef === dynamicMuxThumbnailReference;
  if (!dynamicPoster && !dynamicBackdrop) {
    return {
      posterRef: customPoster ?? source.posterRef,
      backdropRef: customBackdrop ?? source.backdropRef,
      artworkExpiresAt: null,
      posterArtworkExpiresAt: null,
      backdropArtworkExpiresAt: null,
    };
  }
  if (source.playbackProvider !== 'MUX' || !source.protectedPlaybackRef) {
    return {
      posterRef: customPoster ?? (dynamicPoster ? null : source.posterRef),
      backdropRef:
        customBackdrop ?? (dynamicBackdrop ? null : source.backdropRef),
      artworkExpiresAt: null,
      posterArtworkExpiresAt: null,
      backdropArtworkExpiresAt: null,
    };
  }
  try {
    const artwork = signer.createArtwork({
      playbackId: source.protectedPlaybackRef,
      now,
      ttlSeconds: config.mux.artworkTokenTtlSeconds,
    });
    return {
      posterRef:
        customPoster ?? (dynamicPoster ? artwork.posterUrl : source.posterRef),
      backdropRef:
        customBackdrop ??
        (dynamicBackdrop ? artwork.backdropUrl : source.backdropRef),
      artworkExpiresAt: artwork.expiresAt,
      posterArtworkExpiresAt: dynamicPoster ? artwork.expiresAt : null,
      backdropArtworkExpiresAt: dynamicBackdrop ? artwork.expiresAt : null,
    };
  } catch {
    return {
      posterRef: customPoster ?? (dynamicPoster ? null : source.posterRef),
      backdropRef:
        customBackdrop ?? (dynamicBackdrop ? null : source.backdropRef),
      artworkExpiresAt: null,
      posterArtworkExpiresAt: null,
      backdropArtworkExpiresAt: null,
    };
  }
}
