import {
  Body,
  Controller,
  Delete,
  Get,
  Param,
  Patch,
  Post,
  Query,
  UseGuards,
  UseInterceptors,
} from '@nestjs/common';
import { Throttle, minutes, seconds } from '@nestjs/throttler';

import type { FirebaseIdentity } from '../../auth/domain/auth.models.js';
import { AccessTokenGuard } from '../../auth/presentation/access-token.guard.js';
import { CurrentFirebaseUser } from '../../auth/presentation/current-firebase-user.decorator.js';
import { NoStoreInterceptor } from '../../common/http/no-store.interceptor.js';
import { CommentService } from '../application/comment.service.js';
import {
  CommentContentDto,
  CommentEditDto,
  CommentParamsDto,
  CommentReportDto,
  EpisodeCommentParamsDto,
  MovieCommentParamsDto,
  ReplyPageDto,
  TopLevelCommentPageDto,
} from './comment.dto.js';

@Controller()
@UseGuards(AccessTokenGuard)
@UseInterceptors(NoStoreInterceptor)
export class CommentController {
  constructor(private readonly comments: CommentService) {}

  @Get('catalogue/movies/:titleId/comments')
  list(
    @CurrentFirebaseUser() identity: FirebaseIdentity,
    @Param() params: MovieCommentParamsDto,
    @Query() query: TopLevelCommentPageDto,
  ) {
    return this.comments.list(identity, params.titleId, query);
  }

  @Post('catalogue/movies/:titleId/comments')
  @Throttle({ default: { limit: 6, ttl: minutes(1) } })
  create(
    @CurrentFirebaseUser() identity: FirebaseIdentity,
    @Param() params: MovieCommentParamsDto,
    @Body() body: CommentContentDto,
  ) {
    return this.comments.create(identity, params.titleId, body);
  }

  @Get('catalogue/episodes/:episodeId/comments')
  listEpisode(
    @CurrentFirebaseUser() identity: FirebaseIdentity,
    @Param() params: EpisodeCommentParamsDto,
    @Query() query: TopLevelCommentPageDto,
  ) {
    return this.comments.listEpisode(identity, params.episodeId, query);
  }

  @Post('catalogue/episodes/:episodeId/comments')
  @Throttle({ default: { limit: 6, ttl: minutes(1) } })
  createEpisode(
    @CurrentFirebaseUser() identity: FirebaseIdentity,
    @Param() params: EpisodeCommentParamsDto,
    @Body() body: CommentContentDto,
  ) {
    return this.comments.createEpisode(identity, params.episodeId, body);
  }

  @Get('comments/:commentId/replies')
  replies(
    @CurrentFirebaseUser() identity: FirebaseIdentity,
    @Param() params: CommentParamsDto,
    @Query() query: ReplyPageDto,
  ) {
    return this.comments.listReplies(identity, params.commentId, query);
  }

  @Post('comments/:commentId/replies')
  @Throttle({ default: { limit: 10, ttl: minutes(1) } })
  reply(
    @CurrentFirebaseUser() identity: FirebaseIdentity,
    @Param() params: CommentParamsDto,
    @Body() body: CommentContentDto,
  ) {
    return this.comments.reply(identity, params.commentId, body);
  }

  @Patch('comments/:commentId')
  @Throttle({ default: { limit: 20, ttl: minutes(1) } })
  edit(
    @CurrentFirebaseUser() identity: FirebaseIdentity,
    @Param() params: CommentParamsDto,
    @Body() body: CommentEditDto,
  ) {
    return this.comments.edit(identity, params.commentId, body);
  }

  @Delete('comments/:commentId')
  @Throttle({ default: { limit: 20, ttl: minutes(1) } })
  remove(
    @CurrentFirebaseUser() identity: FirebaseIdentity,
    @Param() params: CommentParamsDto,
  ) {
    return this.comments.remove(identity, params.commentId);
  }

  @Post('comments/:commentId/likes')
  @Throttle({ default: { limit: 30, ttl: seconds(60) } })
  like(
    @CurrentFirebaseUser() identity: FirebaseIdentity,
    @Param() params: CommentParamsDto,
  ) {
    return this.comments.like(identity, params.commentId, true);
  }

  @Delete('comments/:commentId/likes')
  @Throttle({ default: { limit: 30, ttl: seconds(60) } })
  unlike(
    @CurrentFirebaseUser() identity: FirebaseIdentity,
    @Param() params: CommentParamsDto,
  ) {
    return this.comments.like(identity, params.commentId, false);
  }

  @Post('comments/:commentId/reports')
  @Throttle({ default: { limit: 5, ttl: minutes(10) } })
  report(
    @CurrentFirebaseUser() identity: FirebaseIdentity,
    @Param() params: CommentParamsDto,
    @Body() body: CommentReportDto,
  ) {
    return this.comments.report(identity, params.commentId, body.reason);
  }
}
