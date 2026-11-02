import { Module } from '@nestjs/common';

import { AuthService } from './application/auth.service.js';
import { AccountDeletionService } from './application/account-deletion.service.js';
import { S3ArtworkStorage } from '../admin/infrastructure/s3-artwork.storage.js';
import {
  ACCOUNT_DELETION_REPOSITORY,
  AUTH_REPOSITORY,
  FIREBASE_ACCOUNT_ADMIN,
  FIREBASE_TOKEN_VERIFIER,
} from './domain/auth.ports.js';
import { FirebaseAdminTokenVerifier } from './infrastructure/firebase-token-verifier.js';
import { PrismaAccountDeletionRepository } from './infrastructure/prisma-account-deletion.repository.js';
import { PrismaAuthRepository } from './infrastructure/prisma-auth.repository.js';
import { AccessTokenGuard } from './presentation/access-token.guard.js';
import { AuthController } from './presentation/auth.controller.js';

@Module({
  controllers: [AuthController],
  providers: [
    AuthService,
    AccountDeletionService,
    AccessTokenGuard,
    FirebaseAdminTokenVerifier,
    S3ArtworkStorage,
    { provide: AUTH_REPOSITORY, useClass: PrismaAuthRepository },
    {
      provide: FIREBASE_TOKEN_VERIFIER,
      useExisting: FirebaseAdminTokenVerifier,
    },
    {
      provide: FIREBASE_ACCOUNT_ADMIN,
      useExisting: FirebaseAdminTokenVerifier,
    },
    {
      provide: ACCOUNT_DELETION_REPOSITORY,
      useClass: PrismaAccountDeletionRepository,
    },
  ],
  exports: [AccessTokenGuard, FIREBASE_TOKEN_VERIFIER],
})
export class AuthModule {}
