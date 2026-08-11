import { Inject, Injectable } from '@nestjs/common';

import type { FirebaseIdentity } from '../../auth/domain/auth.models.js';
import { ApiHttpException } from '../../common/http/api-http.exception.js';
import { APP_CONFIG, type AppConfig } from '../../config/app-config.js';
import {
  MUX_PLAYBACK_SIGNER,
  type MuxPlaybackSigner,
  PLAYBACK_REPOSITORY,
  type PlaybackRepository,
} from '../domain/playback.ports.js';

export interface CreatePlaybackSessionRequest {
  readonly titleId: string;
  readonly episodeId?: string;
}

@Injectable()
export class PlaybackService {
  constructor(
    @Inject(PLAYBACK_REPOSITORY)
    private readonly repository: PlaybackRepository,
    @Inject(MUX_PLAYBACK_SIGNER)
    private readonly muxSigner: MuxPlaybackSigner,
    @Inject(APP_CONFIG)
    private readonly config: AppConfig,
  ) {}

  async createSession(
    identity: FirebaseIdentity,
    input: CreatePlaybackSessionRequest,
  ) {
    if (!identity.emailVerified) {
      throw new ApiHttpException(
        'EMAIL_NOT_VERIFIED',
        'Verify your email before continuing.',
        403,
      );
    }

    const now = new Date();
    const content = await this.repository.findPlayableContent({
      firebaseUid: identity.uid,
      titleId: input.titleId,
      episodeId: input.episodeId ?? null,
      now,
    });
    if (!content || content.provider !== 'MUX') {
      throw this.unavailable();
    }

    try {
      return await this.muxSigner.createSession({
        playbackId: content.protectedPlaybackId,
        now,
        ttlSeconds: this.config.mux.playbackTokenTtlSeconds,
      });
    } catch {
      throw this.unavailable(503);
    }
  }

  private unavailable(status = 404) {
    return new ApiHttpException(
      'PLAYBACK_UNAVAILABLE',
      'This video is not available.',
      status,
    );
  }
}
