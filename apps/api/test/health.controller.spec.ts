import { describe, expect, it, vi } from 'vitest';

import { HealthController } from '../src/health/health.controller.js';
import type { PrismaService } from '../src/prisma/prisma.service.js';

describe('HealthController', () => {
  it('returns a liveness response without touching the database', () => {
    const prisma = { $queryRaw: vi.fn() } as unknown as PrismaService;
    const controller = new HealthController(prisma);

    expect(controller.getHealth()).toEqual({ status: 'ok' });
    expect(prisma.$queryRaw).not.toHaveBeenCalled();
  });

  it('reports readiness only after a database probe succeeds', async () => {
    const prisma = { $queryRaw: vi.fn().mockResolvedValue([{ '?column?': 1 }]) } as unknown as PrismaService;
    const controller = new HealthController(prisma);

    await expect(controller.getReadiness()).resolves.toEqual({ status: 'ok' });
    expect(prisma.$queryRaw).toHaveBeenCalledTimes(1);
  });

  it('returns a generic unavailable error when the database probe fails', async () => {
    const prisma = { $queryRaw: vi.fn().mockRejectedValue(new Error('private database details')) } as unknown as PrismaService;
    const controller = new HealthController(prisma);

    await expect(controller.getReadiness()).rejects.toMatchObject({
      status: 503,
      response: {
        code: 'SERVICE_UNAVAILABLE',
        message: 'TOBY TV is temporarily unavailable. Try again shortly.',
      },
    });
  });
});
