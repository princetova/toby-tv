import { Inject, Injectable } from "@nestjs/common";

import type { FirebaseIdentity } from "../../auth/domain/auth.models.js";
import { ApiHttpException } from "../../common/http/api-http.exception.js";
import { APP_CONFIG, type AppConfig } from "../../config/app-config.js";
import {
  MUX_PLAYBACK_SIGNER,
  type MuxPlaybackSigner,
  PLAYBACK_REPOSITORY,
  type PlaybackRepository,
} from "../domain/playback.ports.js";

import type {
  MuxMaxResolution,
  PlaybackQuality,
} from "../domain/playback.models.js";

export interface CreatePlaybackSessionRequest {
  readonly titleId: string;
  readonly episodeId?: string;
  readonly quality?: PlaybackQuality;
  readonly subtitleTrackId?: string;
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
        "EMAIL_NOT_VERIFIED",
        "Verify your email before continuing.",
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
    if (!content || content.provider !== "MUX") {
      throw this.unavailable();
    }

    try {
      const maxResolution = this.maxResolutionForQuality(
        input.quality ?? "AUTO",
      );

      const selectedSubtitle = input.subtitleTrackId
        ? content.subtitleTracks.find((track) => track.id === input.subtitleTrackId)
        : undefined;
      if (input.subtitleTrackId && !selectedSubtitle) {
        throw this.unavailable();
      }

      const session = await this.muxSigner.createSession({
        playbackId: content.protectedPlaybackId,
        now,
        ttlSeconds: this.config.mux.playbackTokenTtlSeconds,
        ...(maxResolution ? { maxResolution } : {}),
        ...(selectedSubtitle
          ? { defaultSubtitleLanguageCode: selectedSubtitle.languageCode }
          : {}),
      });
      return {
        ...session,
        mediaAssetId: content.mediaAssetId,
        subtitleTracks: content.subtitleTracks,
      };
    } catch (error) {
      if (error instanceof ApiHttpException) throw error;
      throw this.unavailable(503);
    }
  }

  private maxResolutionForQuality(
    quality: PlaybackQuality,
  ): MuxMaxResolution | undefined {
    return switchQuality(quality);
  }

  private unavailable(status = 404) {
    return new ApiHttpException(
      "PLAYBACK_UNAVAILABLE",
      "This video is not available.",
      status,
    );
  }
}

function switchQuality(quality: PlaybackQuality): MuxMaxResolution | undefined {
  switch (quality) {
    case "AUTO":
      return undefined;
    case "DATA_SAVER":
      return "360p";
    case "480P":
      return "480p";
    case "720P":
      return "720p";
    case "1080P":
      return "1080p";
  }
}
