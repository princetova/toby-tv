import {
  Controller,
  Get,
  Param,
  Post,
  Query,
  UseGuards,
  UseInterceptors,
} from '@nestjs/common';
import { Throttle, minutes } from '@nestjs/throttler';
import { Type } from 'class-transformer';
import {
  IsIn,
  IsInt,
  IsOptional,
  IsString,
  IsUUID,
  Max,
  MaxLength,
  Min,
} from 'class-validator';
import { AccessTokenGuard } from '../../auth/presentation/access-token.guard.js';
import { NoStoreInterceptor } from '../../common/http/no-store.interceptor.js';
import type { CommentReportState } from '../../generated/prisma/client.js';
import { CommentReportsService } from '../application/comment-reports.service.js';
import type { AdminIdentity } from '../domain/admin.models.js';
import { AdminGuard } from './admin.guard.js';
import { CurrentAdmin } from './current-admin.decorator.js';

export class CommentReportsQuery {
  @IsIn(['PENDING', 'REVIEWED', 'DISMISSED']) state: CommentReportState =
    'PENDING';
  @Type(() => Number) @IsInt() @Min(1) @Max(50) limit = 20;
  @IsOptional() @IsString() @MaxLength(512) cursor?: string;
}
export class ReportCommentParams {
  @IsUUID() commentId!: string;
}

@Controller('admin/comment-reports')
@UseGuards(AccessTokenGuard, AdminGuard)
@UseInterceptors(NoStoreInterceptor)
@Throttle({ default: { limit: 30, ttl: minutes(1) } })
export class CommentReportsController {
  constructor(private readonly reports: CommentReportsService) {}
  @Get()
  list(
    @CurrentAdmin() actor: AdminIdentity,
    @Query() query: CommentReportsQuery,
  ) {
    return this.reports.list(actor, query);
  }
  @Post(':commentId/dismiss')
  dismiss(
    @CurrentAdmin() actor: AdminIdentity,
    @Param() params: ReportCommentParams,
  ) {
    return this.reports.act(actor, params.commentId, 'dismiss');
  }
  @Post(':commentId/hide')
  hide(
    @CurrentAdmin() actor: AdminIdentity,
    @Param() params: ReportCommentParams,
  ) {
    return this.reports.act(actor, params.commentId, 'hide');
  }
  @Post(':commentId/restore')
  restore(
    @CurrentAdmin() actor: AdminIdentity,
    @Param() params: ReportCommentParams,
  ) {
    return this.reports.act(actor, params.commentId, 'restore');
  }
}
