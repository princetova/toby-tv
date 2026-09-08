import { Module } from '@nestjs/common';

import { AuthModule } from '../auth/auth.module.js';
import { S3ArtworkStorage } from '../admin/infrastructure/s3-artwork.storage.js';
import { ProfileAvatarService } from './application/profile-avatar.service.js';
import { ProfileAvatarController } from './presentation/profile-avatar.controller.js';
import { ProfileService } from './application/profile.service.js';
import { VIEWING_PROFILE_REPOSITORY } from './domain/profile.ports.js';
import { PrismaViewingProfileRepository } from './infrastructure/prisma-profile.repository.js';
import { ProfileController } from './presentation/profile.controller.js';

@Module({
  imports: [AuthModule],
  controllers: [ProfileController, ProfileAvatarController],
  providers: [
    ProfileService,
    ProfileAvatarService,
    S3ArtworkStorage,
    {
      provide: VIEWING_PROFILE_REPOSITORY,
      useClass: PrismaViewingProfileRepository,
    },
  ],
})
export class ProfileModule {}
