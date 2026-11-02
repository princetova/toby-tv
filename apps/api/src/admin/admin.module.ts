import { Module } from '@nestjs/common';

import { AuthModule } from '../auth/auth.module.js';
import { AdminService } from './application/admin.service.js';
import { CommentReportsService } from './application/comment-reports.service.js';
import { CommentReportsController } from './presentation/comment-reports.controller.js';
import { ArtworkService } from './application/artwork.service.js';
import { MediaIngestionService } from './application/media-ingestion.service.js';
import { CaptionTrackService } from './application/caption-track.service.js';
import { MUX_INGESTION_GATEWAY } from './domain/media-ingestion.ports.js';
import { ARTWORK_STORAGE } from './domain/artwork-storage.port.js';
import { CAPTION_STORAGE } from './domain/caption-storage.port.js';
import { HttpMuxIngestionGateway } from './infrastructure/mux-ingestion.gateway.js';
import { MuxWebhookVerifier } from './infrastructure/mux-webhook.verifier.js';
import { S3ArtworkStorage } from './infrastructure/s3-artwork.storage.js';
import { AdminMediaIngestionController } from './presentation/admin-media-ingestion.controller.js';
import { AdminController } from './presentation/admin.controller.js';
import { AdminGuard } from './presentation/admin.guard.js';
import { MuxWebhookController } from './presentation/mux-webhook.controller.js';
import { AdminCaptionTracksController } from './presentation/admin-caption-tracks.controller.js';
import { AdminEpisodeCaptionTracksController } from './presentation/admin-episode-caption-tracks.controller.js';
import { MicroReviewsModule } from '../micro-reviews/micro-reviews.module.js';
import { AdminMicroReviewTagsController } from './presentation/admin-micro-review-tags.controller.js';
import { MoodVibesModule } from '../mood-vibes/mood-vibes.module.js';
import { AdminMoodVibesController } from './presentation/admin-mood-vibes.controller.js';
import { AdminSeriesController } from './presentation/admin-series.controller.js';
import { SeriesAdminService } from './application/series-admin.service.js';
import { AdminUsersService } from './application/admin-users.service.js';
import { AdminUsersController } from './presentation/admin-users.controller.js';

@Module({
  imports: [AuthModule, MicroReviewsModule, MoodVibesModule],
  controllers: [
    CommentReportsController,
    AdminController,
    AdminMediaIngestionController,
    MuxWebhookController,
    AdminCaptionTracksController,
    AdminEpisodeCaptionTracksController,
    AdminMicroReviewTagsController,
    AdminMoodVibesController,
    AdminSeriesController,
    AdminUsersController,
  ],
  providers: [
    CommentReportsService,
    AdminService,
    ArtworkService,
    MediaIngestionService,
    CaptionTrackService,
    SeriesAdminService,
    AdminUsersService,
    AdminGuard,
    MuxWebhookVerifier,
    HttpMuxIngestionGateway,
    S3ArtworkStorage,
    { provide: MUX_INGESTION_GATEWAY, useExisting: HttpMuxIngestionGateway },
    { provide: ARTWORK_STORAGE, useExisting: S3ArtworkStorage },
    { provide: CAPTION_STORAGE, useExisting: S3ArtworkStorage },
  ],
  exports: [MUX_INGESTION_GATEWAY],
})
export class AdminModule {}
