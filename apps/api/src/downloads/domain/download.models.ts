export const DOWNLOAD_REPOSITORY = Symbol('DOWNLOAD_REPOSITORY');

export type DownloadQuality = 'DATA_SAVER' | '480P' | '720P';

export type DownloadSessionStatus =
  | 'PREPARING'
  | 'READY'
  | 'FAILED'
  | 'UNAVAILABLE';

export interface DownloadableMovie {
  readonly profileId: string;
  readonly titleId: string;
  readonly protectedPlaybackId: string;
  readonly muxAssetId: string;
}

export interface FindDownloadableMovieInput {
  readonly firebaseUid: string;
  readonly titleId: string;
  readonly now: Date;
}

export interface DownloadRepository {
  findDownloadableMovie(
    input: FindDownloadableMovieInput,
  ): Promise<DownloadableMovie | null>;
}

export interface DownloadSession {
  readonly status: DownloadSessionStatus;
  readonly quality: DownloadQuality;
  readonly message: string;
  readonly retryAfterSeconds?: number;
  readonly downloadUrl?: string;
  readonly expiresAt?: string;
}
