import { Inject, Injectable, Logger } from "@nestjs/common";

import { APP_CONFIG, type AppConfig } from "../../config/app-config.js";
import type {
  CreateMuxDirectUploadInput,
  MuxAssetStatus,
  MuxDirectUpload,
  MuxDirectUploadStatus,
  MuxIngestionGateway,
  MuxStaticRendition,
  MuxStaticRenditionResolution,
  MuxTextTrack,
  CreateMuxTextTrackInput,
  UpdateMuxTextTrackInput,
} from "../domain/media-ingestion.ports.js";

type MuxUploadResponse = {
  data?: {
    id?: unknown;
    url?: unknown;
  };
};

type MuxUploadStatusResponse = {
  data?: {
    status?: unknown;
    asset_id?: unknown;
  };
};

type MuxAssetStatusResponse = {
  data?: {
    id?: unknown;
    status?: unknown;
    playback_ids?: unknown;
    tracks?: unknown;
  };
};

type MuxTextTrackResponse = { data?: unknown };

type MuxStaticRenditionsResponse = {
  data?: {
    static_renditions?: unknown;
  };
};

@Injectable()
export class HttpMuxIngestionGateway implements MuxIngestionGateway {
  private readonly logger = new Logger(HttpMuxIngestionGateway.name);

  private readonly tokenId: string;
  private readonly tokenSecret: string;
  private readonly corsOrigin: string;
  private readonly timeoutSeconds: number;

  constructor(@Inject(APP_CONFIG) config: AppConfig) {
    this.tokenId = config.mux.tokenId;
    this.tokenSecret = config.mux.tokenSecret;
    this.corsOrigin = config.mux.directUploadCorsOrigin;
    this.timeoutSeconds = config.mux.directUploadTimeoutSeconds;
  }

  async createDirectUpload(
    input: CreateMuxDirectUploadInput,
  ): Promise<MuxDirectUpload> {
    const response = await fetch("https://api.mux.com/video/v1/uploads", {
      method: "POST",
      headers: {
        authorization: this.basicAuthorization(),
        "content-type": "application/json",
      },
      body: JSON.stringify({
        cors_origin: this.corsOrigin,
        timeout: this.timeoutSeconds,
        new_asset_settings: {
          passthrough: input.passthrough,
          playback_policies: ["signed"],
          video_quality: "basic",
        },
      }),
      signal: AbortSignal.timeout(15_000),
    });

    if (!response.ok) {
      this.logger.warn(
        `Mux direct-upload creation failed with status ${response.status}.`,
      );

      throw new Error("MUX_DIRECT_UPLOAD_CREATE_FAILED");
    }

    const body = (await response.json()) as MuxUploadResponse;

    const uploadId = body.data?.id;
    const uploadUrl = body.data?.url;

    if (
      typeof uploadId !== "string" ||
      !uploadId ||
      typeof uploadUrl !== "string" ||
      !uploadUrl
    ) {
      this.logger.warn(
        "Mux direct-upload creation returned an invalid response shape.",
      );

      throw new Error("MUX_DIRECT_UPLOAD_INVALID_RESPONSE");
    }

    return {
      uploadId,
      uploadUrl,
      expiresAt: new Date(Date.now() + this.timeoutSeconds * 1000),
    };
  }

  async cancelDirectUpload(uploadId: string): Promise<void> {
    const response = await fetch(
      `https://api.mux.com/video/v1/uploads/${encodeURIComponent(
        uploadId,
      )}/cancel`,
      {
        method: "PUT",
        headers: {
          authorization: this.basicAuthorization(),
          "content-type": "application/json",
        },
        signal: AbortSignal.timeout(15_000),
      },
    );

    if (!response.ok) {
      this.logger.warn(
        `Mux direct-upload cancellation failed with status ${response.status}.`,
      );

      throw new Error("MUX_DIRECT_UPLOAD_CANCEL_FAILED");
    }
  }

  async getDirectUpload(uploadId: string): Promise<MuxDirectUploadStatus> {
    const response = await this.muxGet(
      `https://api.mux.com/video/v1/uploads/${encodeURIComponent(uploadId)}`,
      "direct-upload status",
    );

    const body = (await response.json()) as MuxUploadStatusResponse;

    const state = body.data?.status;

    if (
      state !== "waiting" &&
      state !== "asset_created" &&
      state !== "errored" &&
      state !== "cancelled" &&
      state !== "timed_out"
    ) {
      this.logger.warn(
        "Mux direct-upload status returned an invalid response shape.",
      );

      throw new Error("MUX_DIRECT_UPLOAD_INVALID_RESPONSE");
    }

    const assetId = body.data?.asset_id;

    return {
      state,
      assetId: typeof assetId === "string" && assetId ? assetId : null,
    };
  }

  async getAsset(assetId: string): Promise<MuxAssetStatus> {
    const response = await this.muxGet(
      `https://api.mux.com/video/v1/assets/${encodeURIComponent(assetId)}`,
      "asset status",
    );

    const body = (await response.json()) as MuxAssetStatusResponse;

    const id = body.data?.id;
    const state = body.data?.status;

    if (
      typeof id !== "string" ||
      !id ||
      (state !== "preparing" && state !== "ready" && state !== "errored")
    ) {
      this.logger.warn("Mux asset status returned an invalid response shape.");

      throw new Error("MUX_ASSET_INVALID_RESPONSE");
    }

    const playbackIds: Array<{
      id: string;
      policy: "public" | "signed" | "drm";
    }> = [];

    if (Array.isArray(body.data?.playback_ids)) {
      for (const value of body.data.playback_ids) {
        if (!value || typeof value !== "object") {
          continue;
        }

        const record = value as Record<string, unknown>;

        const playbackId = record.id;
        const policy = record.policy;

        if (
          typeof playbackId !== "string" ||
          !playbackId ||
          (policy !== "public" && policy !== "signed" && policy !== "drm")
        ) {
          continue;
        }

        playbackIds.push({
          id: playbackId,
          policy,
        });
      }
    }

    return {
      state,
      assetId: id,
      playbackIds,
    };
  }

  async createTextTrack(
    assetId: string,
    input: CreateMuxTextTrackInput,
  ): Promise<MuxTextTrack> {
    const response = await fetch(
      `https://api.mux.com/video/v1/assets/${encodeURIComponent(assetId)}/tracks`,
      {
        method: 'POST',
        headers: {
          authorization: this.basicAuthorization(),
          'content-type': 'application/json',
        },
        body: JSON.stringify({
          url: input.sourceUrl,
          type: 'text',
          text_type: 'subtitles',
          language_code: input.languageCode,
          name: input.name,
          passthrough: input.passthrough,
        }),
        signal: AbortSignal.timeout(15_000),
      },
    );
    if (!response.ok) {
      await this.logTextTrackCreationFailure(response);
      throw new Error('MUX_TEXT_TRACK_CREATE_FAILED');
    }
    const body = (await response.json()) as MuxTextTrackResponse;
    const track = this.parseTextTrack(body.data);
    if (!track) {
      this.logger.warn('Mux text-track creation returned an invalid response.');
      throw new Error('MUX_TEXT_TRACK_INVALID_RESPONSE');
    }
    return track;
  }

  async updateTextTrack(
    assetId: string,
    trackId: string,
    input: UpdateMuxTextTrackInput,
  ): Promise<MuxTextTrack> {
    const response = await fetch(
      `https://api.mux.com/video/v1/assets/${encodeURIComponent(assetId)}/tracks/${encodeURIComponent(trackId)}`,
      {
        method: 'PATCH',
        headers: {
          authorization: this.basicAuthorization(),
          'content-type': 'application/json',
        },
        body: JSON.stringify({ name: input.name }),
        signal: AbortSignal.timeout(15_000),
      },
    );
    if (!response.ok) {
      this.logger.warn(
        `Mux text-track update failed with status ${response.status}.`,
      );
      throw new Error('MUX_TEXT_TRACK_UPDATE_FAILED');
    }
    const body = (await response.json()) as MuxTextTrackResponse;
    const track = this.parseTextTrack(body.data);
    if (!track) {
      this.logger.warn('Mux text-track update returned an invalid response.');
      throw new Error('MUX_TEXT_TRACK_INVALID_RESPONSE');
    }
    return track;
  }

  async deleteTextTrack(assetId: string, trackId: string): Promise<void> {
    const response = await fetch(
      `https://api.mux.com/video/v1/assets/${encodeURIComponent(assetId)}/tracks/${encodeURIComponent(trackId)}`,
      {
        method: 'DELETE',
        headers: { authorization: this.basicAuthorization() },
        signal: AbortSignal.timeout(15_000),
      },
    );
    if (!response.ok) {
      this.logger.warn(
        `Mux text-track deletion failed with status ${response.status}.`,
      );
      throw new Error('MUX_TEXT_TRACK_DELETE_FAILED');
    }
  }

  async getTextTracks(assetId: string): Promise<readonly MuxTextTrack[]> {
    const response = await this.muxGet(
      `https://api.mux.com/video/v1/assets/${encodeURIComponent(assetId)}`,
      'text-track status',
    );
    const body = (await response.json()) as MuxAssetStatusResponse;
    if (!Array.isArray(body.data?.tracks)) return [];
    return body.data.tracks
      .map((value) => this.parseTextTrack(value))
      .filter((value): value is MuxTextTrack => value != null);
  }

  private parseTextTrack(value: unknown): MuxTextTrack | null {
    if (!value || typeof value !== 'object' || Array.isArray(value)) return null;
    const record = value as Record<string, unknown>;
    if (
      record.type !== 'text' ||
      record.text_type !== 'subtitles' ||
      typeof record.id !== 'string' ||
      !record.id ||
      (record.status !== 'preparing' &&
        record.status !== 'ready' &&
        record.status !== 'errored') ||
      typeof record.language_code !== 'string' ||
      !record.language_code ||
      typeof record.name !== 'string' ||
      !record.name
    ) {
      return null;
    }
    return {
      id: record.id,
      state: record.status,
      languageCode: record.language_code,
      name: record.name,
      passthrough:
        typeof record.passthrough === 'string' && record.passthrough
          ? record.passthrough
          : null,
    };
  }

  async createStaticRendition(
    assetId: string,
    resolution: MuxStaticRenditionResolution,
  ): Promise<void> {
    const response = await fetch(
      `https://api.mux.com/video/v1/assets/${encodeURIComponent(
        assetId,
      )}/static-renditions`,
      {
        method: "POST",
        headers: {
          authorization: this.basicAuthorization(),
          "content-type": "application/json",
        },
        body: JSON.stringify({
          resolution,
        }),
        signal: AbortSignal.timeout(15_000),
      },
    );

    if (!response.ok) {
      this.logger.warn(
        `Mux static-rendition creation failed for ${resolution} with status ${response.status}.`,
      );

      throw new Error("MUX_STATIC_RENDITION_CREATE_FAILED");
    }
  }

  async getStaticRenditions(
    assetId: string,
  ): Promise<readonly MuxStaticRendition[]> {
    const response = await this.muxGet(
      `https://api.mux.com/video/v1/assets/${encodeURIComponent(assetId)}`,
      "static-rendition status",
    );

    const body = (await response.json()) as MuxStaticRenditionsResponse;

    const rawStaticRenditions = body.data?.static_renditions;

    let values: unknown[] = [];

    /*
     * Current Mux asset response:
     *
     * static_renditions: [
     *   {
     *     id: "...",
     *     status: "ready",
     *     resolution: "720p",
     *     name: "720p.mp4"
     *   }
     * ]
     */
    if (Array.isArray(rawStaticRenditions)) {
      values = rawStaticRenditions;
    } else if (rawStaticRenditions && typeof rawStaticRenditions === "object") {
      /*
       * Defensive compatibility with the
       * older/alternate structure:
       *
       * static_renditions: {
       *   files: [...]
       * }
       */
      const record = rawStaticRenditions as Record<string, unknown>;

      if (Array.isArray(record.files)) {
        values = record.files;
      }
    }

    const supportedResolutions = new Set<MuxStaticRenditionResolution>([
      "360p",
      "480p",
      "720p",
    ]);

    const renditions: MuxStaticRendition[] = [];

    for (const value of values) {
      if (!value || typeof value !== "object") {
        continue;
      }

      const rendition = value as Record<string, unknown>;

      const id = rendition.id;
      const resolution = rendition.resolution;
      const status = rendition.status;
      const name = rendition.name;

      if (
        typeof id !== "string" ||
        !id ||
        typeof resolution !== "string" ||
        !supportedResolutions.has(resolution as MuxStaticRenditionResolution)
      ) {
        continue;
      }

      if (
        status !== "preparing" &&
        status !== "ready" &&
        status !== "errored" &&
        status !== "skipped"
      ) {
        continue;
      }

      renditions.push({
        id,
        resolution: resolution as MuxStaticRenditionResolution,
        state: status,
        name: typeof name === "string" && name ? name : null,
      });
    }

    return renditions;
  }

  private async muxGet(url: string, category: string): Promise<Response> {
    const response = await fetch(url, {
      headers: {
        authorization: this.basicAuthorization(),
      },
      signal: AbortSignal.timeout(15_000),
    });

    if (!response.ok) {
      this.logger.warn(
        `Mux ${category} request failed with status ${response.status}.`,
      );

      throw new Error("MUX_STATUS_REQUEST_FAILED");
    }

    return response;
  }

  private async logTextTrackCreationFailure(response: Response): Promise<void> {
    let body: unknown;
    try {
      body = await response.json();
    } catch {
      body = null;
    }
    const record = this.muxErrorRecord(body);
    const type = this.safeMuxLogValue(record?.type);
    const code = this.safeMuxLogValue(record?.code);
    const message = this.safeMuxLogValue(record?.message);
    const requestId = this.safeMuxLogValue(
      response.headers.get('mux-request-id') ?? response.headers.get('x-request-id'),
    );
    const details = [
      `status=${response.status}`,
      type && `type=${type}`,
      code && `code=${code}`,
      message && `message=${message}`,
      requestId && `requestId=${requestId}`,
    ]
      .filter(Boolean)
      .join(' ');
    this.logger.warn(`Mux text-track creation failed ${details}.`);
  }

  private muxErrorRecord(body: unknown): Record<string, unknown> | null {
    if (!body || typeof body !== 'object' || Array.isArray(body)) return null;
    const root = body as Record<string, unknown>;
    if (root.error && typeof root.error === 'object' && !Array.isArray(root.error)) {
      return root.error as Record<string, unknown>;
    }
    if (Array.isArray(root.errors)) {
      const first = root.errors[0];
      if (first && typeof first === 'object' && !Array.isArray(first)) {
        return first as Record<string, unknown>;
      }
    }
    return root;
  }

  private safeMuxLogValue(value: unknown): string | null {
    if (typeof value !== 'string' || !value) return null;
    return value
      .replace(/https?:\/\/[^\s"'<>]+/gi, (url) => {
        try {
          const parsed = new URL(url);
          return `${parsed.origin}${parsed.pathname}${parsed.search ? '?[redacted]' : ''}`;
        } catch {
          return '[redacted-url]';
        }
      })
      .replace(/[\r\n\t]+/g, ' ')
      .slice(0, 500);
  }

  private basicAuthorization(): string {
    return `Basic ${Buffer.from(`${this.tokenId}:${this.tokenSecret}`).toString(
      "base64",
    )}`;
  }
}
