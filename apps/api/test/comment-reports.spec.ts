import 'reflect-metadata';
import { describe, expect, it, vi } from 'vitest';
import { validate } from 'class-validator';
import { CommentReportsService } from '../src/admin/application/comment-reports.service.js';
import {
  CommentReportsController,
  CommentReportsQuery,
} from '../src/admin/presentation/comment-reports.controller.js';
import { AdminGuard } from '../src/admin/presentation/admin.guard.js';
import { AccessTokenGuard } from '../src/auth/presentation/access-token.guard.js';
import { NoStoreInterceptor } from '../src/common/http/no-store.interceptor.js';
import type { AdminIdentity } from '../src/admin/domain/admin.models.js';
import type { PrismaService } from '../src/prisma/prisma.service.js';
import { PrismaCommentRepository } from '../src/comments/infrastructure/prisma-comment.repository.js';

const id = '10000000-0000-4000-8000-000000000001';
const other = '10000000-0000-4000-8000-000000000002';
const actor: AdminIdentity = { id, userId: other, role: 'SUPER_ADMIN' };
const group = (commentId = id) => ({
  commentId,
  body: 'Reported text',
  moderationState: 'VISIBLE',
  isReply: true,
  parentBody: 'Parent context',
  title: 'Demo movie',
  authorName: 'Viewer',
  authorAvatar: null,
  reportCount: 3,
  reasons: ['SPAM', 'HARASSMENT'],
  latestReportedAt: new Date('2026-09-01T12:00:00Z'),
});

function setup() {
  const record = { moderationState: 'VISIBLE', body: 'Reported text' };
  let reportState = 'PENDING';
  let rows = [group()];
  let count = 3;
  const tx = {
    $queryRaw: vi.fn(async (query: { sql: string }) => {
      if (query.sql.includes('WITH grouped')) return rows;
      if (query.sql.includes('FOR UPDATE')) return [{ id }];
      return [{ count }];
    }),
    comment: {
      findUnique: vi.fn(async () => ({ ...record })),
      update: vi.fn(async ({ data }: { data: { moderationState: string } }) =>
        Object.assign(record, data),
      ),
    },
    commentReport: {
      count: vi.fn(async () => 3),
      updateMany: vi.fn(async ({ data }: { data: { state: string } }) => {
        const changed = reportState === 'PENDING' ? count : 0;
        reportState = data.state;
        count = 0;
        return { count: changed };
      }),
    },
    adminAuditEvent: { create: vi.fn(async (_args: unknown) => ({})) },
  };
  let queue = Promise.resolve();
  const transaction = vi.fn(
    (operation: (value: typeof tx) => Promise<unknown>) => {
      const result = queue.then(() => operation(tx));
      queue = result.then(
        () => undefined,
        () => undefined,
      );
      return result;
    },
  );
  return {
    service: new CommentReportsService({
      $transaction: transaction,
    } as unknown as PrismaService),
    tx,
    record,
    transaction,
    setRows: (value: typeof rows) => {
      rows = value;
    },
    setCount: (value: number) => {
      count = value;
    },
    reportState: () => reportState,
  };
}

describe('Admin comment reports', () => {
  it('requires Firebase + live database AdminGuard, no-store and throttling on all routes', () => {
    expect(Reflect.getMetadata('__guards__', CommentReportsController)).toEqual(
      [AccessTokenGuard, AdminGuard],
    );
    expect(
      Reflect.getMetadata('__interceptors__', CommentReportsController),
    ).toContain(NoStoreInterceptor);
    expect(
      Reflect.getMetadata('THROTTLER:LIMITdefault', CommentReportsController),
    ).toBe(30);
  });
  it('normal viewer cannot resolve an admin identity', async () => {
    const lookup = vi.fn(async () => null);
    const guard = new AdminGuard({
      administrator: { findFirst: lookup },
    } as unknown as PrismaService);
    await expect(
      guard.canActivate({
        switchToHttp: () => ({
          getRequest: () => ({
            firebaseIdentity: { uid: 'fixture', emailVerified: true },
          }),
        }),
      } as never),
    ).rejects.toMatchObject({ status: 403 });
  });
  it.each(['CONTENT_ADMIN', 'RIGHTS_REVIEWER'] as const)(
    'does not grant moderation to %s',
    async (role) => {
      const { service, transaction } = setup();
      await expect(
        service.list({ ...actor, role }, { state: 'PENDING', limit: 20 }),
      ).rejects.toMatchObject({ status: 403 });
      for (const action of ['dismiss', 'hide', 'restore'] as const) {
        await expect(
          service.act({ ...actor, role }, id, action),
        ).rejects.toMatchObject({ status: 403 });
      }
      expect(transaction).not.toHaveBeenCalled();
    },
  );
  it('lists one grouped card with bounded joined context and no private author fields', async () => {
    const { service, tx, transaction } = setup();
    const result = await service.list(actor, { state: 'PENDING', limit: 20 });
    expect(result.items).toHaveLength(1);
    expect(result.items[0]).toMatchObject({
      reportCount: 3,
      reasons: ['SPAM', 'HARASSMENT'],
      parentBody: 'Parent context',
    });
    expect(result.items[0]!.author).toEqual({
      displayName: 'Viewer',
      avatarRef: null,
    });
    expect(result.pendingCount).toBe(3);
    expect(tx.$queryRaw).toHaveBeenCalledTimes(2);
    expect(tx.comment.findUnique).not.toHaveBeenCalled();
    const query = tx.$queryRaw.mock.calls[0]![0] as {
      sql: string;
      values: unknown[];
    };
    expect(query.sql).toContain('GROUP BY comment_id');
    expect(query.sql).toContain('JOIN viewing_profiles');
    expect(query.sql).toContain('COUNT(*)::int');
    expect(query.sql).not.toMatch(
      /firebase_uid|email|user_id|reporting_profile_id/i,
    );
    expect(query.values).toContain(21);
    expect(transaction.mock.calls[0]).toHaveLength(2);
  });
  it('cursor binds state and stable date/id order, independent of removed report rows', async () => {
    const fixture = setup();
    fixture.setRows([group(), group(other)]);
    const first = await fixture.service.list(actor, {
      state: 'PENDING',
      limit: 1,
    });
    expect(first.items).toHaveLength(1);
    expect(first.nextCursor).not.toBeNull();
    fixture.setRows([group(other)]);
    const second = await fixture.service.list(actor, {
      state: 'PENDING',
      limit: 1,
      cursor: first.nextCursor!,
    });
    expect(second.items[0]!.commentId).toBe(other);
    expect(second.nextCursor).toBeNull();
    const query = fixture.tx.$queryRaw.mock.calls[2]![0] as {
      sql: string;
      values: unknown[];
    };
    expect(query.sql).toContain('comment_id >');
    expect(query.values).toContain(id);
    await expect(
      fixture.service.list(actor, {
        state: 'DISMISSED',
        limit: 1,
        cursor: first.nextCursor!,
      }),
    ).rejects.toMatchObject({ status: 400 });
  });
  it.each([0, 51, 1.5])('rejects invalid page size %s', async (limit) => {
    await expect(
      setup().service.list(actor, { state: 'PENDING', limit }),
    ).rejects.toMatchObject({ status: 400 });
  });
  it('DTO rejects unsupported filters and overlong cursors', async () => {
    expect(
      await validate(
        Object.assign(new CommentReportsQuery(), {
          state: 'UNKNOWN',
          cursor: 'x'.repeat(513),
        }),
      ),
    ).toHaveLength(2);
  });
  it('pending count is capped without counting unlimited history', async () => {
    const f = setup();
    f.setCount(1001);
    expect(
      await f.service.list(actor, { state: 'REVIEWED', limit: 20 }),
    ).toMatchObject({ pendingCount: 1000, pendingCountCapped: true });
    expect(f.tx.$queryRaw.mock.calls[1]![0].sql).toContain('LIMIT 1001');
  });
  it('dismiss marks all related pending reports and leaves the comment visible, idempotently', async () => {
    const f = setup();
    expect(await f.service.act(actor, id, 'dismiss')).toMatchObject({
      resolvedCount: 3,
      pendingCount: 0,
      moderationState: 'VISIBLE',
    });
    await f.service.act(actor, id, 'dismiss');
    expect(f.reportState()).toBe('DISMISSED');
    expect(f.tx.comment.update).not.toHaveBeenCalled();
    expect(f.tx.adminAuditEvent.create).toHaveBeenCalledTimes(1);
    expect(f.tx.commentReport.updateMany.mock.calls[0]![0]).toMatchObject({
      where: { commentId: id, state: 'PENDING' },
    });
  });
  it('concurrent hide actions preserve original for admin restore, resolve reports and audit once', async () => {
    const f = setup();
    await Promise.all([
      f.service.act(actor, id, 'hide'),
      f.service.act(actor, id, 'hide'),
    ]);
    expect(f.record).toEqual({
      moderationState: 'MODERATED',
      body: 'Reported text',
    });
    expect(f.reportState()).toBe('REVIEWED');
    expect(f.tx.adminAuditEvent.create).toHaveBeenCalledTimes(1);
    expect(f.tx.$queryRaw.mock.calls[0]![0].sql).toContain('FOR UPDATE');
    const audit = f.tx.adminAuditEvent.create.mock.calls[0]![0] as any;
    expect(audit.data).toMatchObject({
      actorAdminId: actor.id,
      entityType: 'COMMENT',
      entityId: id,
      action: 'COMMENT_HIDDEN',
    });
    expect(JSON.stringify(audit)).not.toContain('Reported text');
  });
  it('restore is audited once and does not reopen reports or recreate deleted content', async () => {
    const f = setup();
    await f.service.act(actor, id, 'hide');
    await f.service.act(actor, id, 'restore');
    await f.service.act(actor, id, 'restore');
    expect(f.record.moderationState).toBe('VISIBLE');
    expect(f.reportState()).toBe('REVIEWED');
    expect(f.tx.adminAuditEvent.create).toHaveBeenCalledTimes(2);
    f.record.moderationState = 'DELETED';
    await expect(f.service.act(actor, id, 'restore')).rejects.toMatchObject({
      status: 409,
    });
  });
  it('does not moderate an unreported or missing comment', async () => {
    const f = setup();
    f.tx.commentReport.count.mockResolvedValue(0);
    await expect(f.service.act(actor, id, 'hide')).rejects.toMatchObject({
      status: 404,
    });
    expect(f.tx.comment.update).not.toHaveBeenCalled();
  });
  it('audit failure rejects the transaction rather than reporting success', async () => {
    const f = setup();
    f.tx.adminAuditEvent.create.mockRejectedValue(
      new Error('Fixture transaction failure'),
    );
    await expect(f.service.act(actor, id, 'hide')).rejects.toThrow(
      'Fixture transaction failure',
    );
  });
  it('viewer queries exclude moderated text and racing mutation responses also redact it', async () => {
    const findMany = vi.fn(async (_args: unknown) => []);
    const findUnique = vi.fn(async () => ({
      id,
      titleId: other,
      parentCommentId: null,
      body: 'Hidden original',
      moderationState: 'MODERATED',
      editedAt: null,
      createdAt: new Date(),
      updatedAt: new Date(),
      profileId: 'fixture',
      profile: { name: 'Author', avatarKey: null, publicId: id },
      likes: [],
      _count: { likes: 0, replies: 0 },
    }));
    const tx = { commentLike: { deleteMany: vi.fn(async () => ({})) } };
    const repository = new PrismaCommentRepository({
      comment: { findMany, findUnique, count: async () => 0 },
      $transaction: (op: any) =>
        typeof op === 'function' ? op(tx) : Promise.all(op),
    } as unknown as PrismaService);
    await repository.listTopLevel({
      target: { kind: 'MOVIE', titleId: other },
      viewerProfileId: 'fixture',
      sort: 'NEWEST',
      limit: 20,
    });
    expect(findMany.mock.calls[0]![0]).toMatchObject({
      where: { moderationState: { in: ['VISIBLE', 'DELETED'] } },
    });
    const result = await repository.setLike({
      commentId: id,
      viewerProfileId: 'fixture',
      liked: false,
    });
    expect(result?.body).toBe('Comment unavailable');
    expect(result?.author.publicProfileId).toBeNull();
    expect(JSON.stringify(result)).not.toContain('Hidden original');
  });
});
