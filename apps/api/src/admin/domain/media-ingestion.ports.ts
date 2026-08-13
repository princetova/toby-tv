export const MUX_INGESTION_GATEWAY = Symbol('MUX_INGESTION_GATEWAY');

export interface CreateMuxDirectUploadInput {
  readonly passthrough: string;
}

export interface MuxDirectUpload {
  readonly uploadId: string;
  readonly uploadUrl: string;
  readonly expiresAt: Date;
}

export interface MuxIngestionGateway {
  createDirectUpload(input: CreateMuxDirectUploadInput): Promise<MuxDirectUpload>;
  cancelDirectUpload(uploadId: string): Promise<void>;
}
