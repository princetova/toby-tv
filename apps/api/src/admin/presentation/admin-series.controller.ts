import { Body, Controller, Get, Param, Patch, Post, UseGuards, UseInterceptors } from '@nestjs/common';
import { seconds, Throttle } from '@nestjs/throttler';

import { AccessTokenGuard } from '../../auth/presentation/access-token.guard.js';
import { NoStoreInterceptor } from '../../common/http/no-store.interceptor.js';
import { SeriesAdminService } from '../application/series-admin.service.js';
import type { AdminIdentity } from '../domain/admin.models.js';
import {
  AdminEpisodeParamsDto,
  AdminSeasonParamsDto,
  AdminTitleIdDto,
  CreateEpisodeDto,
  CreateSeasonDto,
  UpdateEpisodeDto,
  UpdateSeasonDto,
} from './admin.dto.js';
import { AdminGuard } from './admin.guard.js';
import { CurrentAdmin } from './current-admin.decorator.js';

@Controller('admin/catalogue/:titleId/seasons')
@UseGuards(AccessTokenGuard, AdminGuard)
@UseInterceptors(NoStoreInterceptor)
@Throttle({ default: { limit: 30, ttl: seconds(60) } })
export class AdminSeriesController {
  constructor(private readonly series: SeriesAdminService) {}

  @Get()
  listSeasons(@CurrentAdmin() actor: AdminIdentity, @Param() params: AdminTitleIdDto) {
    return this.series.listSeasons(actor, params.titleId);
  }

  @Post()
  createSeason(
    @CurrentAdmin() actor: AdminIdentity,
    @Param() params: AdminTitleIdDto,
    @Body() input: CreateSeasonDto,
  ) {
    return this.series.createSeason(actor, params.titleId, input);
  }

  @Patch(':seasonId')
  updateSeason(
    @CurrentAdmin() actor: AdminIdentity,
    @Param() params: AdminSeasonParamsDto,
    @Body() input: UpdateSeasonDto,
  ) {
    return this.series.updateSeason(actor, params.titleId, params.seasonId, input);
  }

  @Post(':seasonId/publish')
  publishSeason(
    @CurrentAdmin() actor: AdminIdentity,
    @Param() params: AdminSeasonParamsDto,
  ) {
    return this.series.seasonAction(actor, params.titleId, params.seasonId, 'publish');
  }

  @Post(':seasonId/unpublish')
  unpublishSeason(
    @CurrentAdmin() actor: AdminIdentity,
    @Param() params: AdminSeasonParamsDto,
  ) {
    return this.series.seasonAction(actor, params.titleId, params.seasonId, 'unpublish');
  }

  @Post(':seasonId/archive')
  archiveSeason(
    @CurrentAdmin() actor: AdminIdentity,
    @Param() params: AdminSeasonParamsDto,
  ) {
    return this.series.seasonAction(actor, params.titleId, params.seasonId, 'archive');
  }

  @Get(':seasonId/episodes')
  listEpisodes(@CurrentAdmin() actor: AdminIdentity, @Param() params: AdminSeasonParamsDto) {
    return this.series.listEpisodes(actor, params.titleId, params.seasonId);
  }

  @Post(':seasonId/episodes')
  createEpisode(
    @CurrentAdmin() actor: AdminIdentity,
    @Param() params: AdminSeasonParamsDto,
    @Body() input: CreateEpisodeDto,
  ) {
    return this.series.createEpisode(actor, params.titleId, params.seasonId, input);
  }

  @Patch(':seasonId/episodes/:episodeId')
  updateEpisode(
    @CurrentAdmin() actor: AdminIdentity,
    @Param() params: AdminEpisodeParamsDto,
    @Body() input: UpdateEpisodeDto,
  ) {
    return this.series.updateEpisode(
      actor,
      params.titleId,
      params.seasonId,
      params.episodeId,
      input,
    );
  }

  @Post(':seasonId/episodes/:episodeId/publish')
  publishEpisode(
    @CurrentAdmin() actor: AdminIdentity,
    @Param() params: AdminEpisodeParamsDto,
  ) {
    return this.series.episodeAction(
      actor,
      params.titleId,
      params.seasonId,
      params.episodeId,
      'publish',
    );
  }

  @Post(':seasonId/episodes/:episodeId/unpublish')
  unpublishEpisode(
    @CurrentAdmin() actor: AdminIdentity,
    @Param() params: AdminEpisodeParamsDto,
  ) {
    return this.series.episodeAction(
      actor,
      params.titleId,
      params.seasonId,
      params.episodeId,
      'unpublish',
    );
  }

  @Post(':seasonId/episodes/:episodeId/archive')
  archiveEpisode(
    @CurrentAdmin() actor: AdminIdentity,
    @Param() params: AdminEpisodeParamsDto,
  ) {
    return this.series.episodeAction(
      actor,
      params.titleId,
      params.seasonId,
      params.episodeId,
      'archive',
    );
  }
}
