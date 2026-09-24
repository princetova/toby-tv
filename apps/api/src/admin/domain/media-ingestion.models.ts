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
