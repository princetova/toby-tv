import { Inject, Injectable } from '@nestjs/common';

import {
  MUX_INGESTION_GATEWAY,
  type MuxIngestionGateway,
  type MuxStaticRendition,
  type MuxStaticRenditionResolution,
} from '../../admin/domain/media-ingestion.ports.js';
import type { FirebaseIdentity } from '../../auth/domain/auth.models.js';
import { ApiHttpException } from '../../common/http/api-http.exception.js';
import { APP_CONFIG, type AppConfig } from '../../config/app-config.js';
import {
  MUX_PLAYBACK_SIGNER,
  type MuxPlaybackSigner,
} from '../../playback/domain/playback.ports.js';
import {
  DOWNLOAD_REPOSITORY,
  type DownloadQuality,
  type DownloadRepository,
  type DownloadSession,
  type DownloadableMovie,
} from '../domain/download.models.js';

const retryAfterSeconds = 5;

export interface CreateDownloadSessionRequest {
  readonly titleId: string;
  readonly quality: DownloadQuality;
}

@Injectable()
export class DownloadService {
  constructor(
    @Inject(DOWNLOAD_REPOSITORY)
    private readonly repository: DownloadRepository,
    @Inject(MUX_INGESTION_GATEWAY)
    private readonly muxGateway: MuxIngestionGateway,
    @Inject(MUX_PLAYBACK_SIGNER)
    private readonly muxSigner: MuxPlaybackSigner,
    @Inject(APP_CONFIG)
    private readonly config: AppConfig,
  ) {}

  async createSession(
    identity: FirebaseIdentity,
    input: CreateDownloadSessionRequest,
  ): Promise<DownloadSession> {
    if (!identity.emailVerified) {
      throw new ApiHttpException(
        'EMAIL_NOT_VERIFIED',
        'Verify your email before continuing.',
        403,
      );
    }

    const now = new Date();
    const movie = await this.repository.findDownloadableMovie({
      firebaseUid: identity.uid,
      titleId: input.titleId,
      now,
    });
    if (!movie) throw this.unavailable();

    const resolution = resolutionFor(input.quality);
    let rendition: MuxStaticRendition | undefined;
    try {
      const renditions = await this.muxGateway.getStaticRenditions(
        movie.muxAssetId,
      );
      rendition = renditions.find((value) => value.resolution === resolution);
    } catch {
      throw this.unavailable(503);
    }

    if (!rendition) {
      try {
        await this.muxGateway.createStaticRendition(
          movie.muxAssetId,
          resolution,
        );
        return this.preparing(input.quality);
      } catch {
        rendition = await this.refetchAfterCreationRace(movie, resolution);
      }
    }

    return this.fromRendition(movie, input.quality, rendition, now);
  }

  private async refetchAfterCreationRace(
    movie: DownloadableMovie,
    resolution: MuxStaticRenditionResolution,
  ): Promise<MuxStaticRendition> {
    try {
      const renditions = await this.muxGateway.getStaticRenditions(
        movie.muxAssetId,
      );
      const rendition = renditions.find(
        (value) => value.resolution === resolution,
      );
      if (rendition) return rendition;
    } catch {
      // The viewer receives only the generic availability error below.
    }
    throw this.unavailable(503);
  }

  private async fromRendition(
    movie: DownloadableMovie,
    quality: DownloadQuality,
    rendition: MuxStaticRendition,
    now: Date,
  ): Promise<DownloadSession> {
    switch (rendition.state) {
      case 'preparing':
        return this.preparing(quality);
      case 'skipped':
        return {
          status: 'UNAVAILABLE',
          quality,
          message: 'This quality is not available for offline viewing.',
        };
      case 'errored':
        return {
          status: 'FAILED',
          quality,
          message: 'The offline copy could not be prepared. Try again later.',
        };
      case 'ready':
        if (!rendition.name) throw this.unavailable(503);
        try {
          const session = await this.muxSigner.createDownload({
            playbackId: movie.protectedPlaybackId,
            renditionName: rendition.name,
            now,
            ttlSeconds: this.config.mux.downloadTokenTtlSeconds,
          });
          return {
            status: 'READY',
            quality,
            message: 'Your offline copy is ready.',
            downloadUrl: session.downloadUrl,
            expiresAt: session.expiresAt,
          };
        } catch {
          throw this.unavailable(503);
        }
    }
  }

  private preparing(quality: DownloadQuality): DownloadSession {
    return {
      status: 'PREPARING',
      quality,
      message: 'Your offline copy is being prepared.',
      retryAfterSeconds,
    };
  }

  private unavailable(status = 404): ApiHttpException {
    return new ApiHttpException(
      'DOWNLOAD_UNAVAILABLE',
      'This download is not available.',
      status,
    );
  }
}

function resolutionFor(
  quality: DownloadQuality,
): MuxStaticRenditionResolution {
  switch (quality) {
    case 'DATA_SAVER':
      return '360p';
    case '480P':
      return '480p';
    case '720P':
      return '720p';
  }
}
