import { Module } from '@nestjs/common';

import { AuthModule } from '../auth/auth.module.js';
import { CommentService } from './application/comment.service.js';
import { COMMENT_REPOSITORY } from './domain/comment.ports.js';
import { PrismaCommentRepository } from './infrastructure/prisma-comment.repository.js';
import { CommentController } from './presentation/comment.controller.js';

@Module({
  imports: [AuthModule],
  controllers: [CommentController],
  providers: [
    CommentService,
    { provide: COMMENT_REPOSITORY, useClass: PrismaCommentRepository },
  ],
})
export class CommentsModule {}
