import { Inject, Injectable, Logger } from '@nestjs/common';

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
  type DownloadableContent,
  type DownloadRepository,
  type DownloadSession,
  type DownloadTarget,
} from '../domain/download.models.js';

const retryAfterSeconds = 5;

export interface CreateDownloadSessionRequest {
  readonly titleId?: string;
  readonly episodeId?: string;
  readonly quality: DownloadQuality;
}

@Injectable()
export class DownloadService {
  private readonly logger = new Logger(DownloadService.name);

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
    const target = this.targetFor(input);
    const content = await this.repository.findDownloadableContent({
      firebaseUid: identity.uid,
      target,
      now,
    });
    if (!content) throw this.unavailable();

    const resolution = resolutionFor(input.quality);
    let rendition: MuxStaticRendition | undefined;
    try {
      const renditions = await this.muxGateway.getStaticRenditions(
        content.muxAssetId,
      );
      rendition = renditions.find((value) => value.resolution === resolution);
    } catch {
      this.logger.warn(
        `Download rendition lookup failed; requested=${resolution}.`,
      );
      throw this.unavailable(503);
    }

    if (!rendition) {
      try {
        await this.muxGateway.createStaticRendition(
          content.muxAssetId,
          resolution,
        );
        this.logger.log(
          `Download rendition requested; requested=${resolution}; state=preparing.`,
        );
        return this.preparing(input.quality, content.mediaVersion);
      } catch {
        this.logger.warn(
          `Download rendition creation did not complete; requested=${resolution}; refetching.`,
        );
        rendition = await this.refetchAfterCreationRace(content, resolution);
      }
    }

    return this.fromRendition(content, input.quality, rendition, now);
  }

  private targetFor(input: CreateDownloadSessionRequest): DownloadTarget {
    if (input.titleId && !input.episodeId) {
      return { kind: 'MOVIE', titleId: input.titleId };
    }
    if (input.episodeId && !input.titleId) {
      return { kind: 'EPISODE', episodeId: input.episodeId };
    }
    throw this.unavailable();
  }

  private async refetchAfterCreationRace(
    content: DownloadableContent,
    resolution: MuxStaticRenditionResolution,
  ): Promise<MuxStaticRendition> {
    try {
      const renditions = await this.muxGateway.getStaticRenditions(
        content.muxAssetId,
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
    content: DownloadableContent,
    quality: DownloadQuality,
    rendition: MuxStaticRendition,
    now: Date,
  ): Promise<DownloadSession> {
    this.logger.log(
      `Download rendition resolved; requested=${quality}; state=${rendition.state}.`,
    );
    switch (rendition.state) {
      case 'preparing':
        return this.preparing(quality, content.mediaVersion);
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
            playbackId: content.protectedPlaybackId,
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
            mediaVersion: content.mediaVersion,
          };
        } catch {
          throw this.unavailable(503);
        }
    }
  }

  private preparing(
    quality: DownloadQuality,
    mediaVersion: string,
  ): DownloadSession {
    return {
      status: 'PREPARING',
      quality,
      message: 'Your offline copy is being prepared.',
      retryAfterSeconds,
      mediaVersion,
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
