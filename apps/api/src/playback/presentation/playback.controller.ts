import {
  Body,
  Controller,
  HttpCode,
  HttpStatus,
  Post,
  Res,
  UseGuards,
} from '@nestjs/common';
import { seconds, Throttle } from '@nestjs/throttler';
import type { Response } from 'express';

import type { FirebaseIdentity } from '../../auth/domain/auth.models.js';
import { AccessTokenGuard } from '../../auth/presentation/access-token.guard.js';
import { CurrentFirebaseUser } from '../../auth/presentation/current-firebase-user.decorator.js';
import { PlaybackService } from '../application/playback.service.js';
import { CreatePlaybackSessionDto } from './playback.dto.js';

@Controller('playback')
@UseGuards(AccessTokenGuard)
export class PlaybackController {
  constructor(private readonly playbackService: PlaybackService) {}

  @Post('sessions')
  @HttpCode(HttpStatus.OK)
  @Throttle({ default: { limit: 10, ttl: seconds(60) } })
  createSession(
    @CurrentFirebaseUser() identity: FirebaseIdentity,
    @Body() input: CreatePlaybackSessionDto,
    @Res({ passthrough: true }) response: Response,
  ) {
    response.setHeader('Cache-Control', 'no-store');
    return this.playbackService.createSession(identity, input);
  }
}
