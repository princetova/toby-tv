import { Body, Controller, Get, Param, Patch, UseGuards, UseInterceptors } from '@nestjs/common';
import { minutes, Throttle } from '@nestjs/throttler';

import type { FirebaseIdentity } from '../../auth/domain/auth.models.js';
import { AccessTokenGuard } from '../../auth/presentation/access-token.guard.js';
import { CurrentFirebaseUser } from '../../auth/presentation/current-firebase-user.decorator.js';
import { NoStoreInterceptor } from '../../common/http/no-store.interceptor.js';
import { MicroReviewService } from '../application/micro-review.service.js';
import {
  EpisodeMicroReviewParamsDto,
  MovieMicroReviewParamsDto,
  ReplaceMicroReviewSelectionsDto,
} from './micro-review.dto.js';

@Controller()
@UseGuards(AccessTokenGuard)
@UseInterceptors(NoStoreInterceptor)
export class MicroReviewController {
  constructor(private readonly microReviews: MicroReviewService) {}

  @Get('micro-review-tags')
  tags(@CurrentFirebaseUser() identity: FirebaseIdentity) {
    return this.microReviews.activeTags(identity);
  }

  @Get('catalogue/movies/:titleId/micro-reviews')
  summary(
    @CurrentFirebaseUser() identity: FirebaseIdentity,
    @Param() params: MovieMicroReviewParamsDto,
  ) {
    return this.microReviews.summary(identity, params.titleId);
  }

  @Patch('catalogue/movies/:titleId/micro-reviews/me')
  @Throttle({ default: { limit: 12, ttl: minutes(1) } })
  replace(
    @CurrentFirebaseUser() identity: FirebaseIdentity,
    @Param() params: MovieMicroReviewParamsDto,
    @Body() body: ReplaceMicroReviewSelectionsDto,
  ) {
    return this.microReviews.replaceSelections(identity, params.titleId, body.tagIds);
  }

  @Get('catalogue/episodes/:episodeId/micro-reviews')
  episodeSummary(
    @CurrentFirebaseUser() identity: FirebaseIdentity,
    @Param() params: EpisodeMicroReviewParamsDto,
  ) {
    return this.microReviews.episodeSummary(identity, params.episodeId);
  }

  @Patch('catalogue/episodes/:episodeId/micro-reviews/me')
  @Throttle({ default: { limit: 12, ttl: minutes(1) } })
  replaceEpisode(
    @CurrentFirebaseUser() identity: FirebaseIdentity,
    @Param() params: EpisodeMicroReviewParamsDto,
    @Body() body: ReplaceMicroReviewSelectionsDto,
  ) {
    return this.microReviews.replaceEpisodeSelections(
      identity,
      params.episodeId,
      body.tagIds,
    );
  }
}
