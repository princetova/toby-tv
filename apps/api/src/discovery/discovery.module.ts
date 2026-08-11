import { Module } from '@nestjs/common';

import { AuthModule } from '../auth/auth.module.js';
import { PlaybackModule } from '../playback/playback.module.js';
import { DiscoveryService } from './application/discovery.service.js';
import { DISCOVERY_REPOSITORY } from './domain/discovery.ports.js';
import { PrismaDiscoveryRepository } from './infrastructure/prisma-discovery.repository.js';
import { DiscoveryController } from './presentation/discovery.controller.js';

@Module({
  imports: [AuthModule, PlaybackModule],
  controllers: [DiscoveryController],
  providers: [
    DiscoveryService,
    {
      provide: DISCOVERY_REPOSITORY,
      useClass: PrismaDiscoveryRepository,
    },
  ],
})
export class DiscoveryModule {}
