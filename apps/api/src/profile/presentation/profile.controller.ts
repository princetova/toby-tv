import {
  Body,
  Controller,
  Get,
  Param,
  Patch,
  Post,
  UseGuards,
  UseInterceptors,
} from '@nestjs/common';

import type { FirebaseIdentity } from '../../auth/domain/auth.models.js';
import { AccessTokenGuard } from '../../auth/presentation/access-token.guard.js';
import { CurrentFirebaseUser } from '../../auth/presentation/current-firebase-user.decorator.js';
import { NoStoreInterceptor } from '../../common/http/no-store.interceptor.js';
import { ProfileService } from '../application/profile.service.js';
import {
  CreateViewingProfileDto,
  PublicProfileParamsDto,
  UpdateViewingProfileDto,
} from './profile.dto.js';

@Controller('profile')
@UseGuards(AccessTokenGuard)
@UseInterceptors(NoStoreInterceptor)
export class ProfileController {
  constructor(private readonly profileService: ProfileService) {}

  @Get()
  get(@CurrentFirebaseUser() identity: FirebaseIdentity) {
    return this.profileService.get(identity);
  }

  @Get('public/:publicProfileId')
  getPublic(
    @CurrentFirebaseUser() identity: FirebaseIdentity,
    @Param() params: PublicProfileParamsDto,
  ) {
    return this.profileService.getPublic(identity, params.publicProfileId);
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
