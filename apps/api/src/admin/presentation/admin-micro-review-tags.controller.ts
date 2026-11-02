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
import { MicroReviewService } from '../../micro-reviews/application/micro-review.service.js';
import {
  CreateMicroReviewTagDto,
  MicroReviewTagParamsDto,
  UpdateMicroReviewTagDto,
} from '../../micro-reviews/presentation/micro-review.dto.js';
import type { AdminIdentity } from '../domain/admin.models.js';
import { AdminGuard } from './admin.guard.js';
import { CurrentAdmin } from './current-admin.decorator.js';

@Controller('admin/community/micro-review-tags')
@UseGuards(AccessTokenGuard, AdminGuard)
@UseInterceptors(NoStoreInterceptor)
@Throttle({ default: { limit: 30, ttl: minutes(1) } })
export class AdminMicroReviewTagsController {
  constructor(private readonly microReviews: MicroReviewService) {}

  @Get()
  list(@CurrentAdmin() actor: AdminIdentity) {
    return this.microReviews.adminTags(actor);
  }

  @Post()
  @Throttle({ default: { limit: 10, ttl: minutes(1) } })
  create(
    @CurrentAdmin() actor: AdminIdentity,
    @Body() body: CreateMicroReviewTagDto,
  ) {
    return this.microReviews.createTag(actor, body);
  }

  @Patch(':tagId')
  update(
    @CurrentAdmin() actor: AdminIdentity,
    @Param() params: MicroReviewTagParamsDto,
    @Body() body: UpdateMicroReviewTagDto,
  ) {
    return this.microReviews.updateTag(actor, params.tagId, body);
  }
}
