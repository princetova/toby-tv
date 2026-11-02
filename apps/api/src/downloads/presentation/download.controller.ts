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
import { DownloadService } from '../application/download.service.js';
import { CreateDownloadSessionDto } from './download.dto.js';

@Controller('downloads')
@UseGuards(AccessTokenGuard)
export class DownloadController {
  constructor(private readonly downloadService: DownloadService) {}

  @Post('sessions')
  @HttpCode(HttpStatus.OK)
  @Throttle({ default: { limit: 30, ttl: seconds(60) } })
  createSession(
    @CurrentFirebaseUser() identity: FirebaseIdentity,
    @Body() input: CreateDownloadSessionDto,
    @Res({ passthrough: true }) response: Response,
  ) {
    response.setHeader('Cache-Control', 'no-store');
    return this.downloadService.createSession(identity, input);
  }
}
