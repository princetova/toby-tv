import { Body, Controller, Delete, Get, Post, UseGuards } from '@nestjs/common';
import { minutes, Throttle } from '@nestjs/throttler';

import { AuthService } from '../application/auth.service.js';
import { AccountDeletionService } from '../application/account-deletion.service.js';
import type { FirebaseIdentity } from '../domain/auth.models.js';
import { AccessTokenGuard } from './access-token.guard.js';
import { DeleteAccountDto, SyncProfileDto } from './auth.dto.js';
import { CurrentFirebaseUser } from './current-firebase-user.decorator.js';

@Controller('auth')
@UseGuards(AccessTokenGuard)
export class AuthController {
  constructor(
    private readonly authService: AuthService,
    private readonly accountDeletion: AccountDeletionService,
  ) {}

  @Post('profile')
  @Throttle({ default: { limit: 10, ttl: minutes(1) } })
  syncProfile(
    @CurrentFirebaseUser() identity: FirebaseIdentity,
    @Body() input: SyncProfileDto,
  ) {
    return this.authService.syncProfile(identity, input);
  }

  @Get('me')
  getCurrentUser(@CurrentFirebaseUser() identity: FirebaseIdentity) {
    return this.authService.getCurrentUser(identity);
  }

  @Delete('account')
  @Throttle({ default: { limit: 3, ttl: minutes(60) } })
  deleteAccount(
    @CurrentFirebaseUser() identity: FirebaseIdentity,
    @Body() _input: DeleteAccountDto,
  ) {
    return this.accountDeletion.delete(identity);
  }
}
