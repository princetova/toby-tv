import { Module } from '@nestjs/common';

import { AuthModule } from '../auth/auth.module.js';
import { AdminService } from './application/admin.service.js';
import { MediaIngestionService } from './application/media-ingestion.service.js';
import { MUX_INGESTION_GATEWAY } from './domain/media-ingestion.ports.js';
import { HttpMuxIngestionGateway } from './infrastructure/mux-ingestion.gateway.js';
import { MuxWebhookVerifier } from './infrastructure/mux-webhook.verifier.js';
import { AdminMediaIngestionController } from './presentation/admin-media-ingestion.controller.js';
import { AdminController } from './presentation/admin.controller.js';
import { AdminGuard } from './presentation/admin.guard.js';
import { MuxWebhookController } from './presentation/mux-webhook.controller.js';

@Module({
  imports: [AuthModule],
  controllers: [
    AdminController,
    AdminMediaIngestionController,
    MuxWebhookController,
  ],
  providers: [
    AdminService,
    MediaIngestionService,
    AdminGuard,
    MuxWebhookVerifier,
    HttpMuxIngestionGateway,
    { provide: MUX_INGESTION_GATEWAY, useExisting: HttpMuxIngestionGateway },
  ],
})
export class AdminModule {}
