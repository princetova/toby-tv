import type { Prisma } from '../../generated/prisma/client.js';
import type { MediaIngestionState } from '../../generated/prisma/enums.js';

export interface SafeMediaIngestionJob {
  readonly id: string;
  readonly titleId: string;
  readonly episodeId: string | null;
  readonly state: MediaIngestionState;
  readonly uploadExpiresAt: Date | null;
  readonly lastErrorCode: string | null;
  readonly lastErrorMessage: string | null;
  readonly createdAt: Date;
  readonly updatedAt: Date;
}

export interface MediaUploadSession {
  readonly ingestionId: string;
  readonly state: 'CREATED';
  readonly uploadId: string;
  readonly uploadUrl: string;
  readonly uploadExpiresAt: Date;
}

export interface MuxWebhookEnvelope {
  readonly id: string;
  readonly type: string;
  readonly created_at?: string;
  readonly data?: Record<string, unknown>;
}

export const activeMediaIngestionStates = [
  'CREATED',
  'UPLOADING',
  'PROCESSING',
] as const satisfies readonly MediaIngestionState[];

/**
 * The one READY movie asset that is currently attached to viewer playback.
 *
 * A title-level ingestion job is not sufficient by itself: a newer/retried
 * job can be READY while the title still points at a different protected
 * playback reference. Captions must only ever target the asset viewers play.
 */
export function currentReadyMovieMediaWhere(
  titleId: string,
  protectedPlaybackRef: string | null,
): Prisma.MediaIngestionJobWhereInput | null {
  if (!protectedPlaybackRef) return null;
  return {
    titleId,
    episodeId: null,
    state: 'READY',
    muxAssetId: { not: null },
    protectedPlaybackRef,
  };
}

/**
 * The one READY episode asset currently attached to viewer playback.
 *
 * Episode captions are deliberately scoped to this job rather than to the
 * series or season. That keeps one episode's tracks out of every other
 * episode's playback manifest.
 */
export function currentReadyEpisodeMediaWhere(
  titleId: string,
  episodeId: string,
  protectedPlaybackRef: string | null,
): Prisma.MediaIngestionJobWhereInput | null {
  if (!protectedPlaybackRef) return null;
  return {
    titleId,
    episodeId,
    state: 'READY',
    muxAssetId: { not: null },
    protectedPlaybackRef,
  };
}
