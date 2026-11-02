import { Module } from '@nestjs/common';

import { AuthModule } from '../auth/auth.module.js';
import { ProfileBlocksModule } from '../profile-blocks/profile-blocks.module.js';
import { SocialMediaModule } from '../social-media/social-media.module.js';
import { MessageController } from './message.controller.js';
import { MessageImageController } from './message-image.controller.js';
import { MessageImageService } from './message-image.service.js';
import { MessageRealtimeService } from './message-realtime.service.js';
import { S3ArtworkStorage } from '../admin/infrastructure/s3-artwork.storage.js';
import { MESSAGE_STORE } from './message.models.js';
import { MessageService } from './message.service.js';
import { PrismaMessageStore } from './prisma-message.store.js';

@Module({
  imports: [AuthModule, ProfileBlocksModule, SocialMediaModule],
  controllers: [MessageController, MessageImageController],
  providers: [
    MessageService,
    MessageImageService,
    MessageRealtimeService,
    S3ArtworkStorage,
    { provide: MESSAGE_STORE, useClass: PrismaMessageStore },
  ],
})
export class MessagingModule {}
