import {
  Body,
  Controller,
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
import { ChatRequestService } from './chat-request.service.js';

export class SendChatRequestDto {
  @IsUUID() recipientPublicProfileId!: string;
}
export class RelationshipParamsDto {
  @IsUUID() publicProfileId!: string;
}
export class RequestParamsDto {
  @IsUUID() requestId!: string;
}
export class IncomingRequestsDto {
  @IsOptional() @Type(() => Number) @IsInt() @Min(1) @Max(50) limit = 20;
  @IsOptional() @IsString() @MaxLength(512) cursor?: string;
}

@Controller('chat-requests')
@UseGuards(AccessTokenGuard)
@UseInterceptors(NoStoreInterceptor)
export class ChatRequestController {
  constructor(private readonly requests: ChatRequestService) {}
  @Get('incoming')
  incoming(
    @CurrentFirebaseUser() identity: FirebaseIdentity,
    @Query() query: IncomingRequestsDto,
  ) {
    return this.requests.incoming(identity, query);
  }
  @Get('relationships/:publicProfileId')
  relationship(
    @CurrentFirebaseUser() identity: FirebaseIdentity,
    @Param() params: RelationshipParamsDto,
  ) {
    return this.requests.relationship(identity, params.publicProfileId);
  }
  @Post()
  @Throttle({ default: { limit: 5, ttl: minutes(1) } })
  send(
    @CurrentFirebaseUser() identity: FirebaseIdentity,
    @Body() body: SendChatRequestDto,
  ) {
    return this.requests.send(identity, body.recipientPublicProfileId);
  }
  @Post(':requestId/accept')
  @Throttle({ default: { limit: 20, ttl: minutes(1) } })
  accept(
    @CurrentFirebaseUser() identity: FirebaseIdentity,
    @Param() params: RequestParamsDto,
  ) {
    return this.requests.act(identity, params.requestId, 'accept');
  }
  @Post(':requestId/decline')
  @Throttle({ default: { limit: 20, ttl: minutes(1) } })
  decline(
    @CurrentFirebaseUser() identity: FirebaseIdentity,
    @Param() params: RequestParamsDto,
  ) {
    return this.requests.act(identity, params.requestId, 'decline');
  }
  @Post(':requestId/cancel')
  @Throttle({ default: { limit: 10, ttl: minutes(1) } })
  cancel(
    @CurrentFirebaseUser() identity: FirebaseIdentity,
    @Param() params: RequestParamsDto,
  ) {
    return this.requests.act(identity, params.requestId, 'cancel');
  }
}
