import {
  Controller,
  Get,
  Param,
  Post,
  UseGuards,
  UseInterceptors,
} from '@nestjs/common';
import { seconds, Throttle } from '@nestjs/throttler';

import { AccessTokenGuard } from '../../auth/presentation/access-token.guard.js';
import { NoStoreInterceptor } from '../../common/http/no-store.interceptor.js';
import { MediaIngestionService } from '../application/media-ingestion.service.js';
import type { AdminIdentity } from '../domain/admin.models.js';
import { AdminGuard } from './admin.guard.js';
import {
  AdminEpisodeParamsDto,
  AdminIngestionIdDto,
  AdminTitleIdDto,
} from './admin.dto.js';
import { CurrentAdmin } from './current-admin.decorator.js';

@Controller('admin')
@UseGuards(AccessTokenGuard, AdminGuard)
@UseInterceptors(NoStoreInterceptor)
@Throttle({ default: { limit: 20, ttl: seconds(60) } })
export class AdminMediaIngestionController {
  constructor(private readonly ingestion: MediaIngestionService) {}

  @Post('catalogue/:titleId/media-ingestion')
  create(
    @CurrentAdmin() actor: AdminIdentity,
    @Param() params: AdminTitleIdDto,
  ) {
    return this.ingestion.create(actor, params.titleId);
  }

  @Get('catalogue/:titleId/media-ingestion/current')
  async current(
    @CurrentAdmin() actor: AdminIdentity,
    @Param() params: AdminTitleIdDto,
  ) {
    return { job: await this.ingestion.current(actor, params.titleId) };
  }

  @Post('catalogue/:titleId/seasons/:seasonId/episodes/:episodeId/media-ingestion')
  createEpisode(
    @CurrentAdmin() actor: AdminIdentity,
    @Param() params: AdminEpisodeParamsDto,
  ) {
    return this.ingestion.createEpisode(
      actor,
      params.titleId,
      params.seasonId,
      params.episodeId,
    );
  }

  @Get('catalogue/:titleId/seasons/:seasonId/episodes/:episodeId/media-ingestion/current')
  async currentEpisode(
    @CurrentAdmin() actor: AdminIdentity,
    @Param() params: AdminEpisodeParamsDto,
  ) {
    return {
      job: await this.ingestion.currentEpisode(
        actor,
        params.titleId,
        params.seasonId,
        params.episodeId,
      ),
    };
  }

  @Get('media-ingestion/:ingestionId')
  detail(
    @CurrentAdmin() actor: AdminIdentity,
    @Param() params: AdminIngestionIdDto,
  ) {
    return this.ingestion.detail(actor, params.ingestionId);
  }

  @Post('media-ingestion/:ingestionId/uploading')
  uploading(
    @CurrentAdmin() actor: AdminIdentity,
    @Param() params: AdminIngestionIdDto,
  ) {
    return this.ingestion.markUploading(actor, params.ingestionId);
  }

  @Post('media-ingestion/:ingestionId/failed')
  failed(
    @CurrentAdmin() actor: AdminIdentity,
    @Param() params: AdminIngestionIdDto,
  ) {
    return this.ingestion.reportUploadFailed(actor, params.ingestionId);
  }

  @Post('media-ingestion/:ingestionId/cancel')
  cancel(
    @CurrentAdmin() actor: AdminIdentity,
    @Param() params: AdminIngestionIdDto,
  ) {
    return this.ingestion.cancel(actor, params.ingestionId);
  }

  @Post('media-ingestion/:ingestionId/retry')
  retry(
    @CurrentAdmin() actor: AdminIdentity,
    @Param() params: AdminIngestionIdDto,
  ) {
    return this.ingestion.retry(actor, params.ingestionId);
  }
}
