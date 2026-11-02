import {
  Inject,
  Injectable,
  Logger,
  type OnApplicationBootstrap,
  type OnModuleDestroy,
} from '@nestjs/common';

import { PrismaService } from '../prisma/prisma.service.js';
import {
  PUSH_NOTIFICATION_GATEWAY,
  type PushNotificationGateway,
} from './push-notification.gateway.js';

const pollIntervalMs = 5_000;
const leaseDurationMs = 30_000;
const initialLookbackMs = 60_000;
const maximumAttempts = 5;
const retryDelaysMs = [15_000, 60_000, 300_000, 900_000] as const;

@Injectable()
export class PushNotificationDispatcher
  implements OnApplicationBootstrap, OnModuleDestroy
{
  private readonly logger = new Logger(PushNotificationDispatcher.name);
  private readonly acceptsCreatedAfter = new Date(
    Date.now() - initialLookbackMs,
  );
  private timer?: NodeJS.Timeout;
  private running = false;

  constructor(
    private readonly prisma: PrismaService,
    @Inject(PUSH_NOTIFICATION_GATEWAY)
    private readonly gateway: PushNotificationGateway,
  ) {}

  onApplicationBootstrap(): void {
    void this.dispatchOnce();
    this.timer = setInterval(() => void this.dispatchOnce(), pollIntervalMs);
    this.timer.unref();
  }

  onModuleDestroy(): void {
    if (this.timer) clearInterval(this.timer);
  }

  async dispatchOnce(): Promise<void> {
    if (this.running) return;
    this.running = true;
    try {
      const now = new Date();
      const candidates = await this.prisma.notification.findMany({
        where: {
          pushDeliveredAt: null,
          pushSkippedAt: null,
          pushNextAttemptAt: { lte: now },
          OR: [{ pushLeaseUntil: null }, { pushLeaseUntil: { lt: now } }],
          AND: [
            {
              OR: [
                { createdAt: { gte: this.acceptsCreatedAfter } },
                { pushAttempts: { gt: 0 } },
              ],
            },
          ],
        },
        orderBy: [{ createdAt: 'asc' }, { id: 'asc' }],
        take: 20,
        select: {
          id: true,
          recipientProfileId: true,
          type: true,
          title: true,
          body: true,
          pushAttempts: true,
        },
      });
      for (const candidate of candidates) await this.dispatch(candidate, now);
    } catch (error) {
      this.logger.warn(
        `Push polling failed; code=${this.safeCode(error, 'PUSH_POLL_FAILED')}`,
      );
    } finally {
      this.running = false;
    }
  }

  private async dispatch(
    notification: {
      id: string;
      recipientProfileId: string;
      type: string;
      title: string;
      body: string;
      pushAttempts: number;
    },
    now: Date,
  ): Promise<void> {
    const leaseUntil = new Date(now.getTime() + leaseDurationMs);
    const claimed = await this.prisma.notification.updateMany({
      where: {
        id: notification.id,
        pushDeliveredAt: null,
        pushSkippedAt: null,
        pushNextAttemptAt: { lte: now },
        OR: [{ pushLeaseUntil: null }, { pushLeaseUntil: { lt: now } }],
      },
      data: { pushLeaseUntil: leaseUntil, pushAttempts: { increment: 1 } },
    });
    if (claimed.count !== 1) return;

    try {
      const devices = await this.prisma.pushNotificationDevice.findMany({
        where: {
          user: {
            status: 'ACTIVE',
            deletedAt: null,
            emailVerifiedAt: { not: null },
            firebaseUid: { not: null },
            viewingProfile: { id: notification.recipientProfileId },
          },
        },
        select: { token: true },
      });
      if (devices.length === 0) {
        await this.skip(notification.id, 'NO_REGISTERED_DEVICE');
        return;
      }

      const result = await this.gateway.send({
        notificationId: notification.id,
        type: notification.type,
        title: notification.title,
        body: notification.body,
        tokens: devices.map((device) => device.token),
      });
      if (result.invalidTokens.length > 0) {
        await this.prisma.pushNotificationDevice.deleteMany({
          where: { token: { in: [...result.invalidTokens] } },
        });
      }
      if (result.deliveredCount > 0) {
        await this.prisma.notification.update({
          where: { id: notification.id },
          data: {
            pushDeliveredAt: new Date(),
            pushLeaseUntil: null,
            pushLastErrorCode: null,
          },
        });
        return;
      }
      if (!result.retryableFailure) {
        await this.skip(notification.id, result.errorCode ?? 'NO_VALID_DEVICE');
        return;
      }
      await this.retry(
        notification.id,
        notification.pushAttempts + 1,
        result.errorCode ?? 'FCM_DELIVERY_FAILED',
      );
    } catch (error) {
      await this.retry(
        notification.id,
        notification.pushAttempts + 1,
        this.safeCode(error, 'PUSH_DISPATCH_FAILED'),
      );
    }
  }

  private async skip(notificationId: string, code: string): Promise<void> {
    await this.prisma.notification.update({
      where: { id: notificationId },
      data: {
        pushSkippedAt: new Date(),
        pushLeaseUntil: null,
        pushLastErrorCode: code,
      },
    });
  }

  private async retry(
    notificationId: string,
    attempt: number,
    code: string,
  ): Promise<void> {
    if (attempt >= maximumAttempts) {
      await this.skip(notificationId, 'DELIVERY_EXHAUSTED');
      return;
    }
    const delay =
      retryDelaysMs[Math.min(attempt - 1, retryDelaysMs.length - 1)] ??
      900_000;
    await this.prisma.notification.update({
      where: { id: notificationId },
      data: {
        pushNextAttemptAt: new Date(Date.now() + delay),
        pushLeaseUntil: null,
        pushLastErrorCode: code,
      },
    });
  }

  private safeCode(error: unknown, fallback: string): string {
    const code = (error as { code?: unknown } | undefined)?.code;
    return typeof code === 'string' && code.length <= 80 ? code : fallback;
  }
}
