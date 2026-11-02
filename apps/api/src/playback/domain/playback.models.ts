export interface PlayableContent {
  readonly profileId: string;
  readonly titleId: string;
  readonly episodeId: string | null;
  readonly provider: "MUX";
  readonly protectedPlaybackId: string;
  readonly mediaAssetId: string;
  readonly subtitleTracks: readonly PlaybackSubtitleTrack[];
}

export interface PlaybackSubtitleTrack {
  readonly id: string;
  readonly mediaAssetId: string;
  readonly languageCode: string;
  readonly displayLabel: string;
}

export interface PlaybackSession {
  readonly playbackUrl: string;
  readonly expiresAt: string;
  readonly mediaAssetId?: string;
  readonly subtitleTracks?: readonly PlaybackSubtitleTrack[];
}

export interface MuxDownloadSession {
  readonly downloadUrl: string;
  readonly expiresAt: string;
}

export interface MuxArtworkSession {
  readonly posterUrl: string;
  readonly backdropUrl: string;
  readonly expiresAt: Date;
}

export interface MuxThumbnailSession {
  readonly thumbnailUrl: string;
  readonly expiresAt: Date;
}

export interface FindPlayableContentInput {
  readonly firebaseUid: string;
  readonly titleId: string;
  readonly episodeId: string | null;
  readonly now: Date;
}

export type PlaybackQuality = "AUTO" | "DATA_SAVER" | "480P" | "720P" | "1080P";

export type MuxMaxResolution = "360p" | "480p" | "720p" | "1080p";

export interface SignMuxPlaybackInput {
  readonly playbackId: string;
  readonly now: Date;
  readonly ttlSeconds: number;
  readonly maxResolution?: MuxMaxResolution;
  readonly defaultSubtitleLanguageCode?: string;
}

export type SignMuxArtworkInput = SignMuxPlaybackInput;

export interface SignMuxThumbnailInput extends SignMuxPlaybackInput {
  readonly timeSeconds: number;
  readonly width: number;
  readonly height: number;
  readonly fitMode: 'crop' | 'smartcrop';
}

export interface SignMuxDownloadInput extends SignMuxPlaybackInput {
  readonly renditionName: string;
}
