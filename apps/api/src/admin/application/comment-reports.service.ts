import { Injectable } from '@nestjs/common';
import { ApiHttpException } from '../../common/http/api-http.exception.js';
import {
  Prisma,
  type CommentReportState,
} from '../../generated/prisma/client.js';
import { PrismaService } from '../../prisma/prisma.service.js';
import {
  hasAdminCapability,
  type AdminIdentity,
} from '../domain/admin.models.js';

type ReportGroup = {
  commentId: string;
  body: string;
  mediaType?: string | null;
  moderationState: string;
  isReply: boolean;
  parentBody: string | null;
  title: string;
  authorName: string;
  authorAvatar: string | null;
  reportCount: number;
  reasons: string[];
  latestReportedAt: Date;
};
type Position = { id: string; at: Date };
const uuid =
  /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;

@Injectable()
export class CommentReportsService {
  constructor(private readonly prisma: PrismaService) {}

  async list(
    actor: AdminIdentity,
    input: { state: CommentReportState; limit: number; cursor?: string },
  ) {
    this.authorize(actor);
    if (
      !['PENDING', 'REVIEWED', 'DISMISSED'].includes(input.state) ||
      !Number.isInteger(input.limit) ||
      input.limit < 1 ||
      input.limit > 50
    ) {
      throw new ApiHttpException('INVALID_PAGE', 'Invalid report page.', 400);
    }
    const position = input.cursor
      ? this.cursor(input.cursor, input.state)
      : null;
    // Group before LIMIT; a reported comment occupies one card regardless of reporter count.
    // All dynamic values are bound parameters, never concatenated into SQL.
    return this.prisma.$transaction(
      async (tx) => {
        const rows = await tx.$queryRaw<ReportGroup[]>(Prisma.sql`
        WITH grouped AS (
          SELECT comment_id, MAX(created_at) AS latest_at,
                 COUNT(*)::int AS report_count, array_agg(DISTINCT reason::text) AS reasons
          FROM comment_reports WHERE state = ${input.state}::"CommentReportState"
          GROUP BY comment_id
        ), page AS (
          SELECT * FROM grouped
          ${
            position
              ? Prisma.sql`WHERE latest_at < ${position.at}
            OR (latest_at = ${position.at} AND comment_id > ${position.id}::uuid)`
              : Prisma.empty
          }
          ORDER BY latest_at DESC, comment_id ASC LIMIT ${input.limit + 1}
        )
        SELECT c.id AS "commentId",
          CASE
            WHEN c.moderation_state = 'DELETED' THEN 'Comment deleted'
            WHEN c.body = '' AND c.media_type IS NOT NULL THEN 'Media comment'
            ELSE c.body
          END AS body,
          CASE WHEN c.moderation_state = 'VISIBLE' THEN c.media_type::text ELSE NULL END AS "mediaType",
          c.moderation_state::text AS "moderationState", (c.parent_comment_id IS NOT NULL) AS "isReply",
          CASE WHEN parent.moderation_state = 'DELETED' THEN 'Comment deleted' ELSE parent.body END AS "parentBody",
          t.title, p.name AS "authorName", p.avatar_key AS "authorAvatar",
          g.report_count AS "reportCount", g.reasons, g.latest_at AS "latestReportedAt"
        FROM page g JOIN comments c ON c.id = g.comment_id
        JOIN catalogue_titles t ON t.id = c.title_id
        JOIN viewing_profiles p ON p.id = c.profile_id
        LEFT JOIN comments parent ON parent.id = c.parent_comment_id
        ORDER BY g.latest_at DESC, c.id ASC
      `);
        const items = rows.slice(0, input.limit);
        const last = items.at(-1);
        return {
          items: items.map((row) => ({
            commentId: row.commentId,
            body: row.body,
            hasMedia: row.mediaType != null,
            mediaType: row.mediaType ?? null,
            moderationState: row.moderationState,
            isReply: row.isReply,
            parentBody: row.parentBody,
            title: row.title,
            author: {
              displayName: row.authorName,
              avatarRef: row.authorAvatar,
            },
            reportCount: row.reportCount,
            reasons: row.reasons,
            latestReportedAt: row.latestReportedAt,
          })),
          nextCursor:
            rows.length > input.limit && last
              ? Buffer.from(
                  JSON.stringify({
                    state: input.state,
                    id: last.commentId,
                    at: last.latestReportedAt.toISOString(),
                  }),
                ).toString('base64url')
              : null,
          ...(await this.pending(tx)),
        };
      },
      { isolationLevel: 'RepeatableRead' },
    );
  }

  async act(
    actor: AdminIdentity,
    commentId: string,
    action: 'dismiss' | 'hide' | 'restore',
  ) {
    this.authorize(actor);
    if (!uuid.test(commentId)) this.notFound();
    return this.prisma.$transaction(async (tx) => {
      // Serializes moderation on one comment, including audit creation and repeated actions.
      await tx.$queryRaw(
        Prisma.sql`SELECT id FROM comments WHERE id = ${commentId}::uuid FOR UPDATE`,
      );
      const comment = await tx.comment.findUnique({
        where: { id: commentId },
        select: { moderationState: true, body: true },
      });
      const reported = await tx.commentReport.count({ where: { commentId } });
      if (!comment || !reported) this.notFound();
      let moderationState = comment.moderationState;
      let changed = false;
      if (action === 'hide' && moderationState === 'VISIBLE') {
        moderationState = 'MODERATED';
        changed = true;
      }
      if (action === 'restore') {
        if (moderationState === 'DELETED') {
          throw new ApiHttpException(
            'INVALID_STATE',
            'Deleted comments cannot be restored.',
            409,
          );
        }
        if (moderationState === 'MODERATED') {
          moderationState = 'VISIBLE';
          changed = true;
        }
      }
      if (changed)
        await tx.comment.update({
          where: { id: commentId },
          data: { moderationState },
        });
      const resolved =
        action === 'restore'
          ? 0
          : (
              await tx.commentReport.updateMany({
                where: { commentId, state: 'PENDING' },
                data: {
                  state: action === 'dismiss' ? 'DISMISSED' : 'REVIEWED',
                  reviewedAt: new Date(),
                },
              })
            ).count;
      if (changed || resolved > 0) {
        await tx.adminAuditEvent.create({
          data: {
            actorAdminId: actor.id,
            entityType: 'COMMENT',
            entityId: commentId,
            action: {
              dismiss: 'COMMENT_REPORTS_DISMISSED',
              hide: 'COMMENT_HIDDEN',
              restore: 'COMMENT_RESTORED',
            }[action],
            details: {
              previousState: comment.moderationState,
              moderationState,
              reportsReviewed: resolved,
            },
          },
        });
      }
      return {
        commentId,
        moderationState,
        resolvedCount: resolved,
        ...(await this.pending(tx)),
      };
    });
  }

  private async pending(tx: Prisma.TransactionClient) {
    const [row] = await tx.$queryRaw<{ count: number }[]>(Prisma.sql`
      SELECT COUNT(*)::int AS count FROM
        (SELECT 1 FROM comment_reports WHERE state = 'PENDING' LIMIT 1001) bounded
    `);
    return {
      pendingCount: Math.min(row!.count, 1000),
      pendingCountCapped: row!.count > 1000,
    };
  }
  private authorize(actor: AdminIdentity) {
    if (!actor || !hasAdminCapability(actor.role, 'MODERATE_COMMENTS')) {
      throw new ApiHttpException('FORBIDDEN', 'Access is forbidden.', 403);
    }
  }
  private notFound(): never {
    throw new ApiHttpException(
      'NOT_FOUND',
      'The requested resource was not found.',
      404,
    );
  }
  private cursor(value: string, state: CommentReportState): Position {
    try {
      if (value.length > 512) throw new Error();
      const data = JSON.parse(Buffer.from(value, 'base64url').toString('utf8'));
      if (
        data.state !== state ||
        typeof data.id !== 'string' ||
        !uuid.test(data.id) ||
        typeof data.at !== 'string'
      )
        throw new Error();
      const at = new Date(data.at);
      if (!Number.isFinite(at.getTime())) throw new Error();
      return { id: data.id, at };
    } catch {
      throw new ApiHttpException('INVALID_CURSOR', 'Invalid report page.', 400);
    }
  }
}
