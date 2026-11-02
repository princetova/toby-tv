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

export type MuxTextTrackState = 'preparing' | 'ready' | 'errored';

export interface MuxTextTrack {
  readonly id: string;
  readonly state: MuxTextTrackState;
  readonly languageCode: string;
  readonly name: string;
  readonly passthrough: string | null;
}

export interface CreateMuxTextTrackInput {
  readonly sourceUrl: string;
  readonly languageCode: string;
  readonly name: string;
  readonly passthrough: string;
}

export interface UpdateMuxTextTrackInput {
  readonly name: string;
}

export interface MuxIngestionGateway {
  createDirectUpload(
    input: CreateMuxDirectUploadInput,
  ): Promise<MuxDirectUpload>;

  cancelDirectUpload(uploadId: string): Promise<void>;

  getDirectUpload(uploadId: string): Promise<MuxDirectUploadStatus>;

  getAsset(assetId: string): Promise<MuxAssetStatus>;

  createTextTrack(
    assetId: string,
    input: CreateMuxTextTrackInput,
  ): Promise<MuxTextTrack>;

  deleteTextTrack?(assetId: string, trackId: string): Promise<void>;

  updateTextTrack?(
    assetId: string,
    trackId: string,
    input: UpdateMuxTextTrackInput,
  ): Promise<MuxTextTrack>;

  getTextTracks(assetId: string): Promise<readonly MuxTextTrack[]>;

  createStaticRendition(
    assetId: string,
    resolution: MuxStaticRenditionResolution,
  ): Promise<void>;

  getStaticRenditions(assetId: string): Promise<readonly MuxStaticRendition[]>;
}
