export const DOWNLOAD_REPOSITORY = Symbol('DOWNLOAD_REPOSITORY');

export type DownloadQuality = 'DATA_SAVER' | '480P' | '720P';

export type DownloadSessionStatus =
  | 'PREPARING'
  | 'READY'
  | 'FAILED'
  | 'UNAVAILABLE';

export type DownloadTarget =
  | { readonly kind: 'MOVIE'; readonly titleId: string }
  | { readonly kind: 'EPISODE'; readonly episodeId: string };

/**
 * The server-resolved media that a viewer may save for offline playback.
 * `titleId` remains present for episode watch-progress ownership, while an
 * episode target is explicitly identified by `episodeId`.
 */
export interface DownloadableContent {
  readonly profileId: string;
  readonly titleId: string;
  readonly episodeId?: string;
  /** A non-secret ingestion identifier used only to distinguish local copies. */
  readonly mediaVersion: string;
  readonly protectedPlaybackId: string;
  readonly muxAssetId: string;
}

export interface FindDownloadableContentInput {
  readonly firebaseUid: string;
  readonly target: DownloadTarget;
  readonly now: Date;
}

export interface DownloadRepository {
  findDownloadableContent(
    input: FindDownloadableContentInput,
  ): Promise<DownloadableContent | null>;
}

export interface DownloadSession {
  readonly status: DownloadSessionStatus;
  readonly quality: DownloadQuality;
  readonly message: string;
  readonly retryAfterSeconds?: number;
  readonly downloadUrl?: string;
  readonly expiresAt?: string;
  readonly mediaVersion?: string;
}
