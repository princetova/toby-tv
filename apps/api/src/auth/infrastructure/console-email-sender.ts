import { Inject, Injectable, Logger } from '@nestjs/common';

import { APP_CONFIG, type AppConfig } from '../../config/app-config.js';
import type { EmailSender } from '../domain/auth.ports.js';

@Injectable()
export class ConsoleEmailSender implements EmailSender {
  private readonly logger = new Logger(ConsoleEmailSender.name);

  constructor(@Inject(APP_CONFIG) private readonly config: AppConfig) {}

  async sendVerificationCode(input: {
    readonly email: string;
    readonly displayName: string;
    readonly code: string;
    readonly expiresInMinutes: number;
  }): Promise<void> {
    this.logger.log(
      `[development email from ${this.config.email.fromAddress}] ` +
        `Verification code for ${input.email}: ${input.code} ` +
        `(expires in ${input.expiresInMinutes} minutes)`,
    );
  }
}
