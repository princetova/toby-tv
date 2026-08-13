import { createHmac, timingSafeEqual } from 'node:crypto';

import { Inject, Injectable } from '@nestjs/common';

import { ApiHttpException } from '../../common/http/api-http.exception.js';
import { APP_CONFIG, type AppConfig } from '../../config/app-config.js';

@Injectable()
export class MuxWebhookVerifier {
  private readonly secret: string;
  private readonly toleranceSeconds: number;

  constructor(@Inject(APP_CONFIG) config: AppConfig) {
    this.secret = config.mux.webhookSigningSecret;
    this.toleranceSeconds = config.mux.webhookToleranceSeconds;
  }

  verify(rawBody: Buffer, signatureHeader: string | undefined, now = Date.now()): void {
    if (!signatureHeader || rawBody.length === 0) this.invalid();

    const values = signatureHeader.split(',').map((part) => part.trim());
    const timestampPart = values.find((part) => part.startsWith('t='));
    const signatures = values
      .filter((part) => part.startsWith('v1='))
      .map((part) => part.slice(3))
      .filter((value) => /^[a-f0-9]{64}$/i.test(value));

    const timestamp = Number(timestampPart?.slice(2));
    if (!Number.isSafeInteger(timestamp) || signatures.length === 0) this.invalid();

    const ageMilliseconds = Math.abs(now - timestamp * 1000);
    if (ageMilliseconds > this.toleranceSeconds * 1000) this.invalid();

    const expected = createHmac('sha256', this.secret)
      .update(`${timestamp}.`)
      .update(rawBody)
      .digest();

    const valid = signatures.some((candidate) => {
      try {
        const received = Buffer.from(candidate, 'hex');
        return received.length === expected.length && timingSafeEqual(received, expected);
      } catch {
        return false;
      }
    });

    if (!valid) this.invalid();
  }

  private invalid(): never {
    throw new ApiHttpException(
      'INVALID_WEBHOOK_SIGNATURE',
      'The webhook request could not be verified.',
      401,
    );
  }
}
