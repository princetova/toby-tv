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

import type { FirebaseIdentity } from '../auth/domain/auth.models.js';
import { AccessTokenGuard } from '../auth/presentation/access-token.guard.js';
import { CurrentFirebaseUser } from '../auth/presentation/current-firebase-user.decorator.js';
import { NoStoreInterceptor } from '../common/http/no-store.interceptor.js';
import {
  MessageImageService,
  PRIVATE_MESSAGE_IMAGE_MAX_BYTES,
} from './message-image.service.js';

export class CreateMessageImageUploadDto {
  @IsUUID() recipientPublicProfileId!: string;
  @IsIn(['image/png']) mimeType!: 'image/png';
  @IsInt() @Min(1) @Max(PRIVATE_MESSAGE_IMAGE_MAX_BYTES)
  fileSizeBytes!: number;
}

export class MessageImageUploadParamsDto {
  @IsUUID() uploadId!: string;
}

@Controller('messages/images/uploads')
@UseGuards(AccessTokenGuard)
@UseInterceptors(NoStoreInterceptor)
export class MessageImageController {
  constructor(private readonly images: MessageImageService) {}

  @Post()
  @Throttle({ default: { limit: 6, ttl: minutes(1) } })
  create(
    @CurrentFirebaseUser() identity: FirebaseIdentity,
    @Body() body: CreateMessageImageUploadDto,
  ) {
    return this.images.create(identity, body);
  }

  @Post(':uploadId/complete')
  @Throttle({ default: { limit: 12, ttl: minutes(1) } })
  complete(
    @CurrentFirebaseUser() identity: FirebaseIdentity,
    @Param() params: MessageImageUploadParamsDto,
  ) {
    return this.images.complete(identity, params.uploadId);
  }

  @Delete(':uploadId')
  @Throttle({ default: { limit: 12, ttl: minutes(1) } })
  cancel(
    @CurrentFirebaseUser() identity: FirebaseIdentity,
    @Param() params: MessageImageUploadParamsDto,
  ) {
    return this.images.cancel(identity, params.uploadId);
  }
}
