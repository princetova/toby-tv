import { Module } from '@nestjs/common';

import { AuthService } from './application/auth.service.js';
import {
  AUTH_REPOSITORY,
  CLOCK,
  EMAIL_SENDER,
  PASSWORD_HASHER,
  TOKEN_ISSUER,
} from './domain/auth.ports.js';
import { Argon2PasswordHasher } from './infrastructure/argon2-password-hasher.js';
import { ConsoleEmailSender } from './infrastructure/console-email-sender.js';
import { JoseTokenIssuer } from './infrastructure/jose-token-issuer.js';
import { PrismaAuthRepository } from './infrastructure/prisma-auth.repository.js';
import { SystemClock } from './infrastructure/system-clock.js';
import { AccessTokenGuard } from './presentation/access-token.guard.js';
import { AuthController } from './presentation/auth.controller.js';

@Module({
  controllers: [AuthController],
  providers: [
    AuthService,
    AccessTokenGuard,
    { provide: AUTH_REPOSITORY, useClass: PrismaAuthRepository },
    { provide: PASSWORD_HASHER, useClass: Argon2PasswordHasher },
    { provide: TOKEN_ISSUER, useClass: JoseTokenIssuer },
    { provide: EMAIL_SENDER, useClass: ConsoleEmailSender },
    { provide: CLOCK, useClass: SystemClock },
  ],
})
export class AuthModule {}
