import { describe, expect, it, vi } from 'vitest';

import { AdminService } from '../src/admin/application/admin.service.js';
import type { AdminIdentity } from '../src/admin/domain/admin.models.js';
import type { PrismaService } from '../src/prisma/prisma.service.js';

const actor: AdminIdentity = {
  id: '10000000-0000-4000-8000-000000000001',
  userId: '20000000-0000-4000-8000-000000000002',
  role: 'CONTENT_ADMIN',
};

function serviceFixture(kind: 'MOVIE' | 'SERIES', state = 'DRAFT') {
  const update = vi.fn().mockResolvedValue({
    id: '30000000-0000-4000-8000-000000000003',
    comingSoonEnabled: true,
    comingSoonReleaseAt: new Date('2026-10-28T00:00:00.000Z'),
    comingSoonMessage: 'Coming October 28',
  });
  const transaction = {
    catalogueTitle: {
      findUnique: vi.fn().mockResolvedValue({ kind, publicationState: state }),
      update,
    },
    adminAuditEvent: { create: vi.fn().mockResolvedValue({ id: 'audit-1' }) },
  };
  const prisma = {
    $transaction: <T>(callback: (tx: typeof transaction) => Promise<T>) =>
      callback(transaction),
  };
  return {
    service: new AdminService(prisma as unknown as PrismaService),
    transaction,
    update,
  };
}

describe('AdminService coming soon configuration', () => {
  it.each(['MOVIE', 'SERIES'] as const)(
    'enables an unpublished %s title without changing its lifecycle',
    async (kind) => {
      const { service, update, transaction } = serviceFixture(kind);

      await service.updateComingSoon(
        actor,
        '30000000-0000-4000-8000-000000000003',
        {
          enabled: true,
          expectedReleaseAt: '2026-10-28T00:00:00.000Z',
          message: '  Coming October 28  ',
        },
      );

      expect(update).toHaveBeenCalledWith({
        where: { id: '30000000-0000-4000-8000-000000000003' },
        data: {
          comingSoonEnabled: true,
          comingSoonReleaseAt: new Date('2026-10-28T00:00:00.000Z'),
          comingSoonMessage: 'Coming October 28',
        },
        select: expect.any(Object),
      });
      expect(transaction.adminAuditEvent.create).toHaveBeenCalledWith(
        expect.objectContaining({
          data: expect.objectContaining({ action: 'COMING_SOON_ENABLED' }),
        }),
      );
    },
  );

  it('rejects an archived title and does not update it', async () => {
    const { service, update } = serviceFixture('MOVIE', 'ARCHIVED');

    await expect(
      service.updateComingSoon(
        actor,
        '30000000-0000-4000-8000-000000000003',
        { enabled: true },
      ),
    ).rejects.toMatchObject({ status: 409 });
    expect(update).not.toHaveBeenCalled();
  });
});
