import {
  Body,
  Controller,
  Delete,
  Param,
  Post,
  UseGuards,
  UseInterceptors,
} from '@nestjs/common';
import { Throttle, minutes } from '@nestjs/throttler';
import { IsIn, IsInt, IsUUID, Max, Min } from 'class-validator';
import type { FirebaseIdentity } from '../../auth/domain/auth.models.js';
import { AccessTokenGuard } from '../../auth/presentation/access-token.guard.js';
import { CurrentFirebaseUser } from '../../auth/presentation/current-firebase-user.decorator.js';
import { NoStoreInterceptor } from '../../common/http/no-store.interceptor.js';
import { ProfileAvatarService } from '../application/profile-avatar.service.js';

export class AvatarUploadDto {
  @IsIn(['image/jpeg', 'image/png', 'image/webp'])
  mimeType!: string;

  @IsInt()
  @Min(1)
  @Max(2097152)
  fileSizeBytes!: number;
}

export class AvatarUploadParams {
  @IsUUID()
  uploadId!: string;
}

@Controller('profile/avatar')
@UseGuards(AccessTokenGuard)
@UseInterceptors(NoStoreInterceptor)
export class ProfileAvatarController {
  constructor(private readonly avatars: ProfileAvatarService) {}

  @Post('uploads')
  @Throttle({ default: { limit: 6, ttl: minutes(1) } })
  create(
    @CurrentFirebaseUser() identity: FirebaseIdentity,
    @Body() input: AvatarUploadDto,
  ) {
    return this.avatars.create(identity, input);
  }

  @Post('uploads/:uploadId/complete')
  @Throttle({ default: { limit: 12, ttl: minutes(1) } })
  complete(
    @CurrentFirebaseUser() identity: FirebaseIdentity,
    @Param() params: AvatarUploadParams,
  ) {
    return this.avatars.complete(identity, params.uploadId);
  }

  @Delete()
  @Throttle({ default: { limit: 10, ttl: minutes(1) } })
  remove(@CurrentFirebaseUser() identity: FirebaseIdentity) {
    return this.avatars.remove(identity);
  }
}
