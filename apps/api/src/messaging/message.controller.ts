import {
  Body,
  Controller,
  Get,
  Param,
  Patch,
  Post,
  Query,
  Sse,
  UseGuards,
  UseInterceptors,
} from '@nestjs/common';
import { Throttle, minutes } from '@nestjs/throttler';
import { Type } from 'class-transformer';
import {
  IsIn,
  IsInt,
  IsBoolean,
  ArrayMaxSize,
  ArrayMinSize,
  IsArray,
  IsOptional,
  IsString,
  IsUUID,
  Max,
  MaxLength,
  Min,
  ValidateNested,
} from 'class-validator';

import type { FirebaseIdentity } from '../auth/domain/auth.models.js';
import { AccessTokenGuard } from '../auth/presentation/access-token.guard.js';
import { CurrentFirebaseUser } from '../auth/presentation/current-firebase-user.decorator.js';
import { NoStoreInterceptor } from '../common/http/no-store.interceptor.js';
import { MessageService, PRIVATE_MESSAGE_MAX_LENGTH } from './message.service.js';

export class SendMessageMediaDto {
  @IsIn(['TENOR', 'TOBY_TV']) provider!: 'TENOR' | 'TOBY_TV';
  @IsString() @MaxLength(128) mediaId!: string;
}

export class SendMessageDto {
  @IsUUID() recipientPublicProfileId!: string;
  @IsUUID() clientOperationId!: string;
  @IsIn(['TEXT', 'IMAGE', 'GIF', 'STICKER']) type!: string;
  @IsOptional() @IsString() @MaxLength(PRIVATE_MESSAGE_MAX_LENGTH) body?: string;
  @IsOptional()
  @ValidateNested()
  @Type(() => SendMessageMediaDto)
  media?: SendMessageMediaDto;
  @IsOptional() @IsUUID() imageUploadId?: string;
  @IsOptional()
  @IsArray()
  @ArrayMinSize(1)
  @ArrayMaxSize(10)
  @IsUUID('4', { each: true })
  imageUploadIds?: string[];
  @IsOptional() @IsUUID() replyToMessageId?: string;
}

export class MessagePeerParamsDto {
  @IsUUID() publicProfileId!: string;
}

export class ConversationPageDto {
  @IsOptional() @Type(() => Number) @IsInt() @Min(1) @Max(50) limit = 20;
  @IsOptional() @IsString() @MaxLength(512) cursor?: string;
}

export class MessageHistoryPageDto {
  @IsOptional() @Type(() => Number) @IsInt() @Min(1) @Max(50) limit = 40;
  @IsOptional() @IsString() @MaxLength(512) cursor?: string;
}

export class MarkConversationReadDto {
  @IsUUID() throughMessageId!: string;
}

export class MessageIdParamsDto {
  @IsUUID() messageId!: string;
}

export class EditMessageDto {
  @IsString() @MaxLength(PRIVATE_MESSAGE_MAX_LENGTH) body!: string;
}

export class ReactionDto {
  @IsOptional() @IsIn(['👍', '❤️', '😂', '😮', '😢', '🙏']) reaction?: string | null;
}

export class MessagePreferenceDto {
  @IsIn(['STAR', 'PIN']) kind!: 'STAR' | 'PIN';
  @IsBoolean() enabled!: boolean;
}

export class DeleteMessageDto {
  @IsIn(['ME', 'EVERYONE']) scope!: 'ME' | 'EVERYONE';
}

export class ForwardMessageDto {
  @IsUUID() recipientPublicProfileId!: string;
  @IsUUID() clientOperationId!: string;
}

@Controller('messages')
@UseGuards(AccessTokenGuard)
@UseInterceptors(NoStoreInterceptor)
export class MessageController {
  constructor(private readonly messages: MessageService) {}

  @Get('conversations')
  conversations(
    @CurrentFirebaseUser() identity: FirebaseIdentity,
    @Query() query: ConversationPageDto,
  ) {
    return this.messages.conversations(identity, query);
  }

  @Get('unread-count')
  unreadCount(@CurrentFirebaseUser() identity: FirebaseIdentity) {
    return this.messages.unreadCount(identity);
  }

  @Get('forward-targets')
  forwardTargets(@CurrentFirebaseUser() identity: FirebaseIdentity) {
    return this.messages.forwardTargets(identity);
  }

  @Sse('events')
  events(@CurrentFirebaseUser() identity: FirebaseIdentity) {
    return this.messages.events(identity);
  }

  @Get('with/:publicProfileId')
  history(
    @CurrentFirebaseUser() identity: FirebaseIdentity,
    @Param() params: MessagePeerParamsDto,
    @Query() query: MessageHistoryPageDto,
  ) {
    return this.messages.history(identity, params.publicProfileId, query);
  }

  @Post()
  @Throttle({ default: { limit: 30, ttl: minutes(1) } })
  send(
    @CurrentFirebaseUser() identity: FirebaseIdentity,
    @Body() body: SendMessageDto,
  ) {
    return this.messages.send(identity, body);
  }

  @Patch(':messageId')
  edit(
    @CurrentFirebaseUser() identity: FirebaseIdentity,
    @Param() params: MessageIdParamsDto,
    @Body() body: EditMessageDto,
  ) {
    return this.messages.edit(identity, params.messageId, body.body);
  }

  @Post(':messageId/reaction')
  @Throttle({ default: { limit: 60, ttl: minutes(1) } })
  react(
    @CurrentFirebaseUser() identity: FirebaseIdentity,
    @Param() params: MessageIdParamsDto,
    @Body() body: ReactionDto,
  ) {
    return this.messages.react(identity, params.messageId, body.reaction ?? null);
  }

  @Post(':messageId/preference')
  preference(
    @CurrentFirebaseUser() identity: FirebaseIdentity,
    @Param() params: MessageIdParamsDto,
    @Body() body: MessagePreferenceDto,
  ) {
    return this.messages.preference(
      identity,
      params.messageId,
      body.kind,
      body.enabled,
    );
  }

  @Post(':messageId/delete')
  deleteMessage(
    @CurrentFirebaseUser() identity: FirebaseIdentity,
    @Param() params: MessageIdParamsDto,
    @Body() body: DeleteMessageDto,
  ) {
    return this.messages.delete(identity, params.messageId, body.scope);
  }

  @Get(':messageId/info')
  info(
    @CurrentFirebaseUser() identity: FirebaseIdentity,
    @Param() params: MessageIdParamsDto,
  ) {
    return this.messages.info(identity, params.messageId);
  }

  @Post(':messageId/forward')
  @Throttle({ default: { limit: 30, ttl: minutes(1) } })
  forward(
    @CurrentFirebaseUser() identity: FirebaseIdentity,
    @Param() params: MessageIdParamsDto,
    @Body() body: ForwardMessageDto,
  ) {
    return this.messages.forward(
      identity,
      params.messageId,
      body.recipientPublicProfileId,
      body.clientOperationId,
    );
  }

  @Post('with/:publicProfileId/read')
  markRead(
    @CurrentFirebaseUser() identity: FirebaseIdentity,
    @Param() params: MessagePeerParamsDto,
    @Body() body: MarkConversationReadDto,
  ) {
    return this.messages.markRead(
      identity,
      params.publicProfileId,
      body.throughMessageId,
    );
  }

  @Post('with/:publicProfileId/delivered')
  markDelivered(
    @CurrentFirebaseUser() identity: FirebaseIdentity,
    @Param() params: MessagePeerParamsDto,
    @Body() body: MarkConversationReadDto,
  ) {
    return this.messages.markDelivered(
      identity,
      params.publicProfileId,
      body.throughMessageId,
    );
  }
}
