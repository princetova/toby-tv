import { Module } from '@nestjs/common';
import { AuthModule } from '../auth/auth.module.js';
import { ChatRequestController } from './chat-request.controller.js';
import { ChatRequestService } from './chat-request.service.js';
import { CHAT_REQUEST_STORE } from './chat-request.models.js';
import { PrismaChatRequestStore } from './prisma-chat-request.store.js';
import { ProfileBlocksModule } from '../profile-blocks/profile-blocks.module.js';

@Module({
  imports: [AuthModule, ProfileBlocksModule],
  controllers: [ChatRequestController],
  providers: [
    ChatRequestService,
    { provide: CHAT_REQUEST_STORE, useClass: PrismaChatRequestStore },
  ],
  exports: [ChatRequestService],
})
export class ChatRequestsModule {}
