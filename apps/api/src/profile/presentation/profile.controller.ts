import { Body, Controller, Get, Patch, Post, UseGuards } from '@nestjs/common';

import type { FirebaseIdentity } from '../../auth/domain/auth.models.js';
import { AccessTokenGuard } from '../../auth/presentation/access-token.guard.js';
import { CurrentFirebaseUser } from '../../auth/presentation/current-firebase-user.decorator.js';
import { ProfileService } from '../application/profile.service.js';
import {
  CreateViewingProfileDto,
  UpdateViewingProfileDto,
} from './profile.dto.js';

@Controller('profile')
@UseGuards(AccessTokenGuard)
export class ProfileController {
  constructor(private readonly profileService: ProfileService) {}

  @Get()
  get(@CurrentFirebaseUser() identity: FirebaseIdentity) {
    return this.profileService.get(identity);
  }

  @Post()
  create(
    @CurrentFirebaseUser() identity: FirebaseIdentity,
    @Body() input: CreateViewingProfileDto,
  ) {
    return this.profileService.create(identity, input);
  }

  @Patch()
  update(
    @CurrentFirebaseUser() identity: FirebaseIdentity,
    @Body() input: UpdateViewingProfileDto,
  ) {
    return this.profileService.update(identity, input);
  }
}
