import { Module } from '@nestjs/common';

import { AuthModule } from '../auth/auth.module.js';
import { MicroReviewService } from './application/micro-review.service.js';
import { MicroReviewController } from './presentation/micro-review.controller.js';

@Module({
  imports: [AuthModule],
  controllers: [MicroReviewController],
  providers: [MicroReviewService],
  exports: [MicroReviewService],
})
export class MicroReviewsModule {}
