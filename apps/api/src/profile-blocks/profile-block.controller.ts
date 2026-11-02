import {
  Controller,
  Delete,
  Get,
  Param,
  Post,
  Query,
  UseGuards,
  UseInterceptors,
} from '@nestjs/common';
import { Throttle, minutes } from '@nestjs/throttler';
import { Type } from 'class-transformer';
import {
  IsInt,
  IsOptional,
  IsString,
  IsUUID,
  Max,
  MaxLength,
  Min,
} from 'class-validator';

import type { FirebaseIdentity } from '../auth/domain/auth.models.js';
import { AccessTokenGuard } from '../auth/presentation/access-token.guard.js';
import { CurrentFirebaseUser } from '../auth/presentation/current-firebase-user.decorator.js';
import { NoStoreInterceptor } from '../common/http/no-store.interceptor.js';
import { ProfileBlockService } from './profile-block.service.js';

export class ProfileBlockParamsDto {
  @IsUUID()
  publicProfileId!: string;
}

export class BlockedProfilesQueryDto {
  @IsOptional()
  @Type(() => Number)
  @IsInt()
  @Min(1)
  @Max(50)
  limit = 20;

  @IsOptional()
  @IsString()
  @MaxLength(512)
  cursor?: string;
}

@Controller('profile-blocks')
@UseGuards(AccessTokenGuard)
@UseInterceptors(NoStoreInterceptor)
export class ProfileBlockController {
  constructor(private readonly blocks: ProfileBlockService) {}

  @Get()
  list(
    @CurrentFirebaseUser() identity: FirebaseIdentity,
    @Query() query: BlockedProfilesQueryDto,
  ) {
    return this.blocks.list(identity, query);
  }

  @Post(':publicProfileId')
  @Throttle({ default: { limit: 10, ttl: minutes(1) } })
  block(
    @CurrentFirebaseUser() identity: FirebaseIdentity,
    @Param() params: ProfileBlockParamsDto,
  ) {
    return this.blocks.block(identity, params.publicProfileId);
  }

  @Delete(':publicProfileId')
  @Throttle({ default: { limit: 10, ttl: minutes(1) } })
  unblock(
    @CurrentFirebaseUser() identity: FirebaseIdentity,
    @Param() params: ProfileBlockParamsDto,
  ) {
    return this.blocks.unblock(identity, params.publicProfileId);
  }
}
