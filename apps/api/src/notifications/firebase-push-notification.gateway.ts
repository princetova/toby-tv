import { Inject, Injectable, Logger } from '@nestjs/common';
import { getMessaging, type BatchResponse } from 'firebase-admin/messaging';

import { firebaseAdminApp } from '../auth/infrastructure/firebase-admin-app.js';
import { APP_CONFIG, type AppConfig } from '../config/app-config.js';
import type {
  PushNotificationGateway,
  PushNotificationMessage,
  PushNotificationResult,
} from './push-notification.gateway.js';

const invalidTokenCodes = new Set([
  'messaging/invalid-registration-token',
  'messaging/registration-token-not-registered',
]);
const batchSize = 500;

@Injectable()
export class FirebasePushNotificationGateway
  implements PushNotificationGateway
{
  private readonly logger = new Logger(FirebasePushNotificationGateway.name);
  private readonly messaging;

  constructor(@Inject(APP_CONFIG) config: AppConfig) {
    this.messaging = getMessaging(firebaseAdminApp(config));
  }

  async send(
    message: PushNotificationMessage,
  ): Promise<PushNotificationResult> {
    let deliveredCount = 0;
    let retryableFailure = false;
    let errorCode: string | undefined;
    const invalidTokens: string[] = [];

    for (let offset = 0; offset < message.tokens.length; offset += batchSize) {
      const tokens = message.tokens.slice(offset, offset + batchSize);
      let response: BatchResponse;
      try {
        response = await this.messaging.sendEachForMulticast({
          tokens: [...tokens],
          notification: { title: message.title, body: message.body },
          data: {
            notificationId: message.notificationId,
            type: message.type,
          },
          android: {
            priority: 'high',
            notification: {
              channelId: 'toby_tv_notifications',
              sound: 'default',
              color: '#0A84E8',
            },
          },
        });
      } catch (error) {
        retryableFailure = true;
        errorCode = this.safeCode(error, 'FCM_REQUEST_FAILED');
        this.logger.warn(
          `Push batch failed notification=${message.notificationId}; code=${errorCode}`,
        );
        continue;
      }

      deliveredCount += response.successCount;
      response.responses.forEach((result, index) => {
        if (result.success) return;
        const code = this.safeCode(result.error, 'FCM_DELIVERY_FAILED');
        if (invalidTokenCodes.has(code)) {
          const token = tokens[index];
          if (token) invalidTokens.push(token);
          return;
        }
        retryableFailure = true;
        errorCode ??= code;
      });
    }

    return {
      deliveredCount,
      invalidTokens,
      retryableFailure,
      errorCode,
    };
  }

  private safeCode(error: unknown, fallback: string): string {
    const code = (error as { code?: unknown } | undefined)?.code;
    return typeof code === 'string' && code.length <= 80 ? code : fallback;
  }
}
