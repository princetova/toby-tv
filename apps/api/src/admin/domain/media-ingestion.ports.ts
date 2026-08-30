export const MUX_INGESTION_GATEWAY = Symbol("MUX_INGESTION_GATEWAY");

export interface CreateMuxDirectUploadInput {
  readonly passthrough: string;
}

export interface MuxDirectUpload {
  readonly uploadId: string;
  readonly uploadUrl: string;
  readonly expiresAt: Date;
}

export type MuxDirectUploadState =
  "waiting" | "asset_created" | "errored" | "cancelled" | "timed_out";

export interface MuxDirectUploadStatus {
  readonly state: MuxDirectUploadState;
  readonly assetId: string | null;
}

export type MuxAssetState = "preparing" | "ready" | "errored";

export type MuxStaticRenditionResolution = "360p" | "480p" | "720p";

export type MuxStaticRenditionState =
  "preparing" | "ready" | "errored" | "skipped";

export interface MuxStaticRendition {
  readonly id: string;
  readonly resolution: MuxStaticRenditionResolution;
  readonly state: MuxStaticRenditionState;
  readonly name: string | null;
}

export interface MuxAssetStatus {
  readonly state: MuxAssetState;
  readonly assetId: string;
  readonly playbackIds: readonly {
    readonly id: string;
    readonly policy: "public" | "signed" | "drm";
  }[];
}

export interface MuxIngestionGateway {
  createDirectUpload(
    input: CreateMuxDirectUploadInput,
  ): Promise<MuxDirectUpload>;

  cancelDirectUpload(uploadId: string): Promise<void>;

  getDirectUpload(uploadId: string): Promise<MuxDirectUploadStatus>;

  getAsset(assetId: string): Promise<MuxAssetStatus>;

  createStaticRendition(
    assetId: string,
    resolution: MuxStaticRenditionResolution,
  ): Promise<void>;

  getStaticRenditions(assetId: string): Promise<readonly MuxStaticRendition[]>;
}
