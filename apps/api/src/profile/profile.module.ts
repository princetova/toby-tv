import { Module } from '@nestjs/common';

import { AuthModule } from '../auth/auth.module.js';
import { ProfileService } from './application/profile.service.js';
import { VIEWING_PROFILE_REPOSITORY } from './domain/profile.ports.js';
import { PrismaViewingProfileRepository } from './infrastructure/prisma-profile.repository.js';
import { ProfileController } from './presentation/profile.controller.js';

@Module({
  imports: [AuthModule],
  controllers: [ProfileController],
  providers: [
    ProfileService,
    {
      provide: VIEWING_PROFILE_REPOSITORY,
      useClass: PrismaViewingProfileRepository,
    },
  ],
})
export class ProfileModule {}
