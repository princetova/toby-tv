import { Module } from '@nestjs/common';

import { AuthModule } from '../auth/auth.module.js';
import { PlaybackModule } from '../playback/playback.module.js';
import { BlindBoxService } from './application/blind-box.service.js';
import { BlindBoxController } from './presentation/blind-box.controller.js';

@Module({
  imports: [AuthModule, PlaybackModule],
  controllers: [BlindBoxController],
  providers: [BlindBoxService],
})
export class BlindBoxModule {}
