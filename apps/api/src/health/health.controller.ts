import {
  Controller,
  Get,
  Header,
  HttpCode,
  ServiceUnavailableException,
} from '@nestjs/common';
import { SkipThrottle } from '@nestjs/throttler';

import { PrismaService } from '../prisma/prisma.service.js';

@Controller('health')
export class HealthController {
  constructor(private readonly prisma: PrismaService) {}

  @Get()
  @SkipThrottle()
  @Header('Cache-Control', 'no-store')
  getHealth(): { status: 'ok' } {
    return { status: 'ok' };
  }

  @Get('ready')
  @SkipThrottle()
  @HttpCode(200)
  @Header('Cache-Control', 'no-store')
  async getReadiness(): Promise<{ status: 'ok' }> {
    let timer: ReturnType<typeof setTimeout> | undefined;
    try {
      await Promise.race([
        this.prisma.$queryRaw`SELECT 1`,
        new Promise<never>((_, reject) => {
          timer = setTimeout(() => reject(new Error('readiness timeout')), 3_000);
        }),
      ]);
      return { status: 'ok' };
    } catch {
      throw new ServiceUnavailableException({
        code: 'SERVICE_UNAVAILABLE',
        message: 'TOBY TV is temporarily unavailable. Try again shortly.',
      });
    } finally {
      if (timer) clearTimeout(timer);
    }
  }
}
