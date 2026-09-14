import { Module } from '@nestjs/common';

import { AuthModule } from '../auth/auth.module.js';
import { PlaybackModule } from '../playback/playback.module.js';
import { MoodVibeService } from './application/mood-vibe.service.js';
import { MoodVibeController } from './presentation/mood-vibe.controller.js';

@Module({
  imports: [AuthModule, PlaybackModule],
  controllers: [MoodVibeController],
  providers: [MoodVibeService],
  exports: [MoodVibeService],
})
export class MoodVibesModule {}
