import { Module } from '@nestjs/common';

import { AuthModule } from '../auth/auth.module.js';
import { PlaybackService } from './application/playback.service.js';
import {
  MUX_PLAYBACK_SIGNER,
  PLAYBACK_REPOSITORY,
} from './domain/playback.ports.js';
import { Rs256MuxPlaybackSigner } from './infrastructure/mux-playback.signer.js';
import { PrismaPlaybackRepository } from './infrastructure/prisma-playback.repository.js';
import { PlaybackController } from './presentation/playback.controller.js';

@Module({
  imports: [AuthModule],
  controllers: [PlaybackController],
  providers: [
    PlaybackService,
    {
      provide: PLAYBACK_REPOSITORY,
      useClass: PrismaPlaybackRepository,
    },
    {
      provide: MUX_PLAYBACK_SIGNER,
      useClass: Rs256MuxPlaybackSigner,
    },
  ],
  exports: [MUX_PLAYBACK_SIGNER],
})
export class PlaybackModule {}
