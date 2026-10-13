import { describe, expect, it, vi } from 'vitest';

import { AdminService } from '../src/admin/application/admin.service.js';
import type { AdminIdentity } from '../src/admin/domain/admin.models.js';
import type { PrismaService } from '../src/prisma/prisma.service.js';

const titleId = '10000000-0000-4000-8000-000000000001';
const remindedA = '20000000-0000-4000-8000-000000000001';
const remindedB = '30000000-0000-4000-8000-000000000001';
const notRemindedC = '40000000-0000-4000-8000-000000000001';
const actor: AdminIdentity = {
  id: '50000000-0000-4000-8000-000000000001',
  userId: '60000000-0000-4000-8000-000000000001',
  role: 'CONTENT_ADMIN',
};

function publishFixture(kind: 'MOVIE' | 'SERIES') {
  const notifications = vi.fn().mockResolvedValue({ count: 2 });
  const reminders = vi
    .fn()
    .mockResolvedValue([{ profileId: remindedA }, { profileId: remindedB }]);
  const consume = vi.fn().mockResolvedValue({ count: 2 });
  const transaction = {
    catalogueTitle: {
      findUnique: vi.fn().mockResolvedValue({
        kind,
        title: 'The Crown',
        synopsis: 'A royal drama.',
        releaseYear: 2016,
        maturityRating: 'PG-13',
        runtimeMinutes: kind === 'MOVIE' ? 60 : null,
        publicationState: 'APPROVED',
        comingSoonEnabled: true,
        availableFrom: new Date('2026-01-01T00:00:00.000Z'),
        availableUntil: null,
        playbackProvider: kind === 'MOVIE' ? 'MUX' : null,
        protectedPlaybackRef: kind === 'MOVIE' ? 'protected-movie' : null,
      }),
      update: vi.fn().mockResolvedValue({
        id: titleId,
        publicationState: 'PUBLISHED',
      }),
    },
    rightsEvidence: { count: vi.fn().mockResolvedValue(1) },
    catalogueEpisode: { findFirst: vi.fn().mockResolvedValue({ id: 'episode-1' }) },
    comingSoonReminder: { findMany: reminders, deleteMany: consume },
    notification: { createMany: notifications },
    adminAuditEvent: { create: vi.fn().mockResolvedValue({ id: 'audit-1' }) },
  };
  const prisma = {
    $transaction: <T>(callback: (tx: typeof transaction) => Promise<T>) =>
      callback(transaction),
  };
  return {
    service: new AdminService(prisma as unknown as PrismaService),
    transaction,
    notifications,
    reminders,
    consume,
  };
}

describe('Coming Soon release notifications', () => {
  it.each(['MOVIE', 'SERIES'] as const)(
    'notifies every reminded viewer once when an approved %s is published',
    async (kind) => {
      const { service, notifications, consume } = publishFixture(kind);

      await service.publish(actor, titleId);

      expect(notifications).toHaveBeenCalledWith({
        data: expect.arrayContaining([
          expect.objectContaining({
            recipientProfileId: remindedA,
            type: 'TITLE_RELEASED',
            titleId,
            deduplicationKey: `title-released:${titleId}:${remindedA}`,
          }),
          expect.objectContaining({
            recipientProfileId: remindedB,
            type: 'TITLE_RELEASED',
            titleId,
            deduplicationKey: `title-released:${titleId}:${remindedB}`,
          }),
        ]),
        skipDuplicates: true,
      });
      expect(notifications.mock.calls[0]![0].data).toHaveLength(2);
      expect(JSON.stringify(notifications.mock.calls)).not.toContain(notRemindedC);
      expect(consume).toHaveBeenCalledWith({ where: { titleId } });
    },
  );

  it('does not create a notification when a reminder was removed before publish', async () => {
    const { service, notifications, reminders } = publishFixture('MOVIE');
    reminders.mockResolvedValueOnce([{ profileId: remindedA }]);

    await service.publish(actor, titleId);

    expect(notifications).toHaveBeenCalledWith(
      expect.objectContaining({
        data: [expect.objectContaining({ recipientProfileId: remindedA })],
        skipDuplicates: true,
      }),
    );
    expect(JSON.stringify(notifications.mock.calls)).not.toContain(remindedB);
  });

  it('uses stable deduplication keys if the publish operation is retried', async () => {
    const { service, notifications } = publishFixture('MOVIE');

    await service.publish(actor, titleId);
    await service.publish(actor, titleId);

    expect(notifications).toHaveBeenCalledTimes(2);
    for (const call of notifications.mock.calls) {
      expect(call[0]).toEqual(
        expect.objectContaining({
          skipDuplicates: true,
          data: expect.arrayContaining([
            expect.objectContaining({
              deduplicationKey: `title-released:${titleId}:${remindedA}`,
            }),
          ]),
        }),
      );
    }
  });

  it('does not create release notifications when publication fails', async () => {
    const fixture = publishFixture('MOVIE');
    // Publication stops at the authoritative rights gate before reminders are read.
    fixture.transaction.rightsEvidence.count.mockResolvedValueOnce(0);

    await expect(fixture.service.publish(actor, titleId)).rejects.toMatchObject({
      status: 409,
    });
    expect(fixture.reminders).not.toHaveBeenCalled();
    expect(fixture.notifications).not.toHaveBeenCalled();
  });
});
