import { Body, Controller, Delete, Get, Param, Post, UseGuards, UseInterceptors } from '@nestjs/common';
import { seconds, Throttle } from '@nestjs/throttler';

import { AccessTokenGuard } from '../../auth/presentation/access-token.guard.js';
import { NoStoreInterceptor } from '../../common/http/no-store.interceptor.js';
import { CaptionTrackService } from '../application/caption-track.service.js';
import type { AdminIdentity } from '../domain/admin.models.js';
import { AdminGuard } from './admin.guard.js';
import {
  AdminEpisodeCaptionTrackParamsDto,
  AdminEpisodeParamsDto,
  CreateCaptionUploadSessionDto,
} from './admin.dto.js';
import { CurrentAdmin } from './current-admin.decorator.js';

/** Captions are scoped to the exact episode media asset, never its series or season. */
@Controller('admin/catalogue/:titleId/seasons/:seasonId/episodes/:episodeId/captions')
@UseGuards(AccessTokenGuard, AdminGuard)
@UseInterceptors(NoStoreInterceptor)
@Throttle({ default: { limit: 20, ttl: seconds(60) } })
export class AdminEpisodeCaptionTracksController {
  constructor(private readonly captions: CaptionTrackService) {}

  @Get()
  async list(@CurrentAdmin() actor: AdminIdentity, @Param() params: AdminEpisodeParamsDto) {
    return {
      tracks: await this.captions.listEpisodeCaptions(
        actor,
        params.titleId,
        params.seasonId,
        params.episodeId,
      ),
    };
  }

  @Post('upload-session')
  @Throttle({ default: { limit: 6, ttl: seconds(60) } })
  createUploadSession(
    @CurrentAdmin() actor: AdminIdentity,
    @Param() params: AdminEpisodeParamsDto,
    @Body() input: CreateCaptionUploadSessionDto,
  ) {
    return this.captions.createEpisodeUploadSession(
      actor,
      params.titleId,
      params.seasonId,
      params.episodeId,
      input,
    );
  }

  @Post(':captionTrackId/complete')
  @Throttle({ default: { limit: 6, ttl: seconds(60) } })
  complete(@CurrentAdmin() actor: AdminIdentity, @Param() params: AdminEpisodeCaptionTrackParamsDto) {
    return this.captions.completeEpisodeUpload(
      actor,
      params.titleId,
      params.seasonId,
      params.episodeId,
      params.captionTrackId,
    );
  }

  @Post(':captionTrackId/replacement-upload-session')
  @Throttle({ default: { limit: 6, ttl: seconds(60) } })
  createReplacementUploadSession(
    @CurrentAdmin() actor: AdminIdentity,
    @Param() params: AdminEpisodeCaptionTrackParamsDto,
    @Body() input: CreateCaptionUploadSessionDto,
  ) {
    return this.captions.createEpisodeReplacementUploadSession(
      actor,
      params.titleId,
      params.seasonId,
      params.episodeId,
      params.captionTrackId,
      input,
    );
  }

  @Post(':captionTrackId/replacement-complete')
  @Throttle({ default: { limit: 6, ttl: seconds(60) } })
  completeReplacement(
    @CurrentAdmin() actor: AdminIdentity,
    @Param() params: AdminEpisodeCaptionTrackParamsDto,
  ) {
    return this.captions.completeEpisodeReplacement(
      actor,
      params.titleId,
      params.seasonId,
      params.episodeId,
      params.captionTrackId,
    );
  }

  @Delete(':captionTrackId')
  async remove(
    @CurrentAdmin() actor: AdminIdentity,
    @Param() params: AdminEpisodeCaptionTrackParamsDto,
  ) {
    await this.captions.removeEpisodeCaption(
      actor,
      params.titleId,
      params.seasonId,
      params.episodeId,
      params.captionTrackId,
    );
    return { removed: true };
  }
}
