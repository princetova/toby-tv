import { Controller, Get } from '@nestjs/common';
import { SkipThrottle } from '@nestjs/throttler';

@Controller('health')
export class HealthController {
  @Get()
  @SkipThrottle()
  getHealth(): { status: 'ok' } {
    return { status: 'ok' };
  }
}
