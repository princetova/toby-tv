import { Module } from '@nestjs/common';

import { AuthModule } from '../auth/auth.module.js';
import { ProfileBlockController } from './profile-block.controller.js';
import { PROFILE_BLOCK_STORE } from './profile-block.models.js';
import { ProfileBlockService } from './profile-block.service.js';
import { PrismaProfileBlockStore } from './prisma-profile-block.store.js';

@Module({
  imports: [AuthModule],
  controllers: [ProfileBlockController],
  providers: [
    ProfileBlockService,
    { provide: PROFILE_BLOCK_STORE, useClass: PrismaProfileBlockStore },
  ],
  exports: [ProfileBlockService, PROFILE_BLOCK_STORE],
})
export class ProfileBlocksModule {}
