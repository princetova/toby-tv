import { Module } from '@nestjs/common';

import { AuthService } from './application/auth.service.js';
import {
  AUTH_REPOSITORY,
  FIREBASE_TOKEN_VERIFIER,
} from './domain/auth.ports.js';
import { FirebaseAdminTokenVerifier } from './infrastructure/firebase-token-verifier.js';
import { PrismaAuthRepository } from './infrastructure/prisma-auth.repository.js';
import { AccessTokenGuard } from './presentation/access-token.guard.js';
import { AuthController } from './presentation/auth.controller.js';

@Module({
  controllers: [AuthController],
  providers: [
    AuthService,
    AccessTokenGuard,
    { provide: AUTH_REPOSITORY, useClass: PrismaAuthRepository },
    {
      provide: FIREBASE_TOKEN_VERIFIER,
      useClass: FirebaseAdminTokenVerifier,
    },
  ],
  exports: [AccessTokenGuard, FIREBASE_TOKEN_VERIFIER],
})
export class AuthModule {}
