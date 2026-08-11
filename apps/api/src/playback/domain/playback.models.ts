export interface PlayableContent {
  readonly profileId: string;
  readonly titleId: string;
  readonly episodeId: string | null;
  readonly provider: 'MUX';
  readonly protectedPlaybackId: string;
}

export interface PlaybackSession {
  readonly playbackUrl: string;
  readonly expiresAt: string;
}

export interface MuxArtworkSession {
  readonly posterUrl: string;
  readonly backdropUrl: string;
  readonly expiresAt: Date;
}

export interface FindPlayableContentInput {
  readonly firebaseUid: string;
  readonly titleId: string;
  readonly episodeId: string | null;
  readonly now: Date;
}

export interface SignMuxPlaybackInput {
  readonly playbackId: string;
  readonly now: Date;
  readonly ttlSeconds: number;
}

export type SignMuxArtworkInput = SignMuxPlaybackInput;
