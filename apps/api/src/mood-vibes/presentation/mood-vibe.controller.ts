import { Controller, Get, Param, Query, UseGuards, UseInterceptors } from '@nestjs/common';

import type { FirebaseIdentity } from '../../auth/domain/auth.models.js';
import { AccessTokenGuard } from '../../auth/presentation/access-token.guard.js';
import { CurrentFirebaseUser } from '../../auth/presentation/current-firebase-user.decorator.js';
import { NoStoreInterceptor } from '../../common/http/no-store.interceptor.js';
import { MoodVibeService } from '../application/mood-vibe.service.js';
import {
  BrowseMoodVibeTitlesDto,
  MoodVibeParamsDto,
  TitleMoodVibeParamsDto,
} from './mood-vibe.dto.js';

@Controller()
@UseGuards(AccessTokenGuard)
@UseInterceptors(NoStoreInterceptor)
export class MoodVibeController {
  constructor(private readonly moodVibes: MoodVibeService) {}

  @Get('mood-vibes')
  vocabulary(@CurrentFirebaseUser() identity: FirebaseIdentity) {
    return this.moodVibes.enabledVocabulary(identity);
  }

  @Get('mood-vibes/:vibeId/titles')
  titles(
    @CurrentFirebaseUser() identity: FirebaseIdentity,
    @Param() params: MoodVibeParamsDto,
    @Query() query: BrowseMoodVibeTitlesDto,
  ) {
    return this.moodVibes.browseTitles(identity, params.vibeId, query);
  }

  @Get('catalogue/titles/:titleId/mood-vibes')
  title(
    @CurrentFirebaseUser() identity: FirebaseIdentity,
    @Param() params: TitleMoodVibeParamsDto,
  ) {
    return this.moodVibes.titleVibes(identity, params.titleId);
  }
}
