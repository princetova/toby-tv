import { Module } from '@nestjs/common';

import { AuthModule } from '../auth/auth.module.js';
import { PlaybackModule } from '../playback/playback.module.js';
import { CatalogueService } from './application/catalogue.service.js';
import { CATALOGUE_REPOSITORY } from './domain/catalogue.ports.js';
import { PrismaCatalogueRepository } from './infrastructure/prisma-catalogue.repository.js';
import { CatalogueController } from './presentation/catalogue.controller.js';

@Module({
  imports: [AuthModule, PlaybackModule],
  controllers: [CatalogueController],
  providers: [
    CatalogueService,
    {
      provide: CATALOGUE_REPOSITORY,
      useClass: PrismaCatalogueRepository,
    },
  ],
})
export class CatalogueModule {}
