import { Module } from '@nestjs/common';

import { AdminModule } from '../admin/admin.module.js';
import { AuthModule } from '../auth/auth.module.js';
import { PlaybackModule } from '../playback/playback.module.js';
import { DownloadService } from './application/download.service.js';
import { DOWNLOAD_REPOSITORY } from './domain/download.models.js';
import { PrismaDownloadRepository } from './infrastructure/prisma-download.repository.js';
import { DownloadController } from './presentation/download.controller.js';

@Module({
  imports: [AuthModule, AdminModule, PlaybackModule],
  controllers: [DownloadController],
  providers: [
    DownloadService,
    {
      provide: DOWNLOAD_REPOSITORY,
      useClass: PrismaDownloadRepository,
    },
  ],
})
export class DownloadsModule {}
