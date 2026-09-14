import {
  Body,
  Controller,
  Get,
  Param,
  Patch,
  Post,
  UseGuards,
  UseInterceptors,
} from '@nestjs/common';
import { minutes, Throttle } from '@nestjs/throttler';

import { AccessTokenGuard } from '../../auth/presentation/access-token.guard.js';
import { NoStoreInterceptor } from '../../common/http/no-store.interceptor.js';
import { MoodVibeService } from '../../mood-vibes/application/mood-vibe.service.js';
import {
  CreateMoodVibeDto,
  MoodVibeParamsDto,
  ReplaceTitleMoodVibesDto,
  TitleMoodVibeParamsDto,
  UpdateMoodVibeDto,
} from '../../mood-vibes/presentation/mood-vibe.dto.js';
import type { AdminIdentity } from '../domain/admin.models.js';
import { AdminGuard } from './admin.guard.js';
import { CurrentAdmin } from './current-admin.decorator.js';

@Controller('admin/catalogue/discovery/mood-vibes')
@UseGuards(AccessTokenGuard, AdminGuard)
@UseInterceptors(NoStoreInterceptor)
@Throttle({ default: { limit: 30, ttl: minutes(1) } })
export class AdminMoodVibesController {
  constructor(private readonly moodVibes: MoodVibeService) {}

  @Get()
  vocabulary(@CurrentAdmin() actor: AdminIdentity) {
    return this.moodVibes.adminVocabulary(actor);
  }

  @Post()
  @Throttle({ default: { limit: 10, ttl: minutes(1) } })
  create(
    @CurrentAdmin() actor: AdminIdentity,
    @Body() body: CreateMoodVibeDto,
  ) {
    return this.moodVibes.create(actor, body);
  }

  @Patch(':vibeId')
  update(
    @CurrentAdmin() actor: AdminIdentity,
    @Param() params: MoodVibeParamsDto,
    @Body() body: UpdateMoodVibeDto,
  ) {
    return this.moodVibes.update(actor, params.vibeId, body);
  }

  @Get('titles/:titleId')
  title(
    @CurrentAdmin() actor: AdminIdentity,
    @Param() params: TitleMoodVibeParamsDto,
  ) {
    return this.moodVibes.adminTitle(actor, params.titleId);
  }

  @Patch('titles/:titleId')
  replaceTitle(
    @CurrentAdmin() actor: AdminIdentity,
    @Param() params: TitleMoodVibeParamsDto,
    @Body() body: ReplaceTitleMoodVibesDto,
  ) {
    return this.moodVibes.replaceTitle(actor, params.titleId, body.vibeIds);
  }
}
