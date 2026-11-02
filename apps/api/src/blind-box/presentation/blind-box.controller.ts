import { Body, Controller, Post, UseGuards, UseInterceptors } from '@nestjs/common';
import { minutes, Throttle } from '@nestjs/throttler';

import type { FirebaseIdentity } from '../../auth/domain/auth.models.js';
import { AccessTokenGuard } from '../../auth/presentation/access-token.guard.js';
import { CurrentFirebaseUser } from '../../auth/presentation/current-firebase-user.decorator.js';
import { NoStoreInterceptor } from '../../common/http/no-store.interceptor.js';
import { BlindBoxService } from '../application/blind-box.service.js';
import { BlindBoxPickDto } from './blind-box.dto.js';

@Controller('blind-box')
@UseGuards(AccessTokenGuard)
@UseInterceptors(NoStoreInterceptor)
export class BlindBoxController {
  constructor(private readonly blindBox: BlindBoxService) {}

  @Post('pick')
  @Throttle({ default: { limit: 12, ttl: minutes(1) } })
  pick(
    @CurrentFirebaseUser() identity: FirebaseIdentity,
    @Body() body: BlindBoxPickDto,
  ) {
    return this.blindBox.pick(identity, body.mood);
  }
}
