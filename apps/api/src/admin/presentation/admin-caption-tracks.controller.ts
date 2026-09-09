import { Body, Controller, Get, Param, Post, UseGuards, UseInterceptors } from '@nestjs/common';
import { seconds, Throttle } from '@nestjs/throttler';

import { AccessTokenGuard } from '../../auth/presentation/access-token.guard.js';
import { NoStoreInterceptor } from '../../common/http/no-store.interceptor.js';
import { CaptionTrackService } from '../application/caption-track.service.js';
import type { AdminIdentity } from '../domain/admin.models.js';
import { AdminGuard } from './admin.guard.js';
import {
  AdminCaptionTrackParamsDto,
  AdminTitleIdDto,
  CreateCaptionUploadSessionDto,
} from './admin.dto.js';
import { CurrentAdmin } from './current-admin.decorator.js';

@Controller('admin/catalogue/:titleId/captions')
@UseGuards(AccessTokenGuard, AdminGuard)
@UseInterceptors(NoStoreInterceptor)
@Throttle({ default: { limit: 20, ttl: seconds(60) } })
export class AdminCaptionTracksController {
  constructor(private readonly captions: CaptionTrackService) {}

  @Get()
  async list(
    @CurrentAdmin() actor: AdminIdentity,
    @Param() params: AdminTitleIdDto,
  ) {
    return { tracks: await this.captions.list(actor, params.titleId) };
  }

  @Post('upload-session')
  @Throttle({ default: { limit: 6, ttl: seconds(60) } })
  createUploadSession(
    @CurrentAdmin() actor: AdminIdentity,
    @Param() params: AdminTitleIdDto,
    @Body() input: CreateCaptionUploadSessionDto,
  ) {
    return this.captions.createUploadSession(actor, params.titleId, input);
  }

  @Post(':captionTrackId/complete')
  @Throttle({ default: { limit: 6, ttl: seconds(60) } })
  complete(
    @CurrentAdmin() actor: AdminIdentity,
    @Param() params: AdminCaptionTrackParamsDto,
  ) {
    return this.captions.complete(actor, params.titleId, params.captionTrackId);
  }
}
