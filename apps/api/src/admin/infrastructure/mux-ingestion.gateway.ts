import { Inject, Injectable, Logger } from '@nestjs/common';

import { APP_CONFIG, type AppConfig } from '../../config/app-config.js';
import type {
  CreateMuxDirectUploadInput,
  MuxDirectUpload,
  MuxIngestionGateway,
} from '../domain/media-ingestion.ports.js';

type MuxUploadResponse = {
  data?: {
    id?: unknown;
    url?: unknown;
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
    const response = await fetch('https://api.mux.com/video/v1/uploads', {
      method: 'POST',
      headers: {
        authorization: this.basicAuthorization(),
        'content-type': 'application/json',
      },
      body: JSON.stringify({
        cors_origin: this.corsOrigin,
        timeout: this.timeoutSeconds,
        new_asset_settings: {
          passthrough: input.passthrough,
          playback_policies: ['signed'],
          video_quality: 'basic',
        },
      }),
      signal: AbortSignal.timeout(15_000),
    });

    if (!response.ok) {
      this.logger.warn(`Mux direct-upload creation failed with status ${response.status}.`);
      throw new Error('MUX_DIRECT_UPLOAD_CREATE_FAILED');
    }

    const body = (await response.json()) as MuxUploadResponse;
    const uploadId = body.data?.id;
    const uploadUrl = body.data?.url;
    if (typeof uploadId !== 'string' || typeof uploadUrl !== 'string') {
      this.logger.warn('Mux direct-upload creation returned an invalid response shape.');
      throw new Error('MUX_DIRECT_UPLOAD_INVALID_RESPONSE');
    }

    return {
      uploadId,
      uploadUrl,
      expiresAt: new Date(Date.now() + this.timeoutSeconds * 1000),
    };
  }

  async cancelDirectUpload(uploadId: string): Promise<void> {
    const response = await fetch(
      `https://api.mux.com/video/v1/uploads/${encodeURIComponent(uploadId)}/cancel`,
      {
        method: 'PUT',
        headers: {
          authorization: this.basicAuthorization(),
          'content-type': 'application/json',
        },
        signal: AbortSignal.timeout(15_000),
      },
    );

    if (!response.ok) {
      this.logger.warn(`Mux direct-upload cancellation failed with status ${response.status}.`);
      throw new Error('MUX_DIRECT_UPLOAD_CANCEL_FAILED');
    }
  }

  private basicAuthorization(): string {
    return `Basic ${Buffer.from(`${this.tokenId}:${this.tokenSecret}`).toString('base64')}`;
  }
}
