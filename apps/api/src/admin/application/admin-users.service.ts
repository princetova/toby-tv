import { Injectable } from '@nestjs/common';

import { ApiHttpException } from '../../common/http/api-http.exception.js';
import type { Prisma } from '../../generated/prisma/client.js';
import { PrismaService } from '../../prisma/prisma.service.js';
import {
  hasAdminCapability,
  type AdminIdentity,
} from '../domain/admin.models.js';
import type { AdminUsersQueryDto } from '../presentation/admin-users.dto.js';

interface AdminUserCursor {
  readonly createdAt: string;
  readonly profileId: string;
}

@Injectable()
export class AdminUsersService {
  constructor(private readonly prisma: PrismaService) {}

  async summary(actor: AdminIdentity) {
    this.requireViewAccess(actor);
    const [registeredAccounts, viewingProfiles] =
      await this.prisma.$transaction([
        this.prisma.user.count({ where: { status: { not: 'DELETED' } } }),
        this.prisma.viewingProfile.count({
          where: { user: { status: { not: 'DELETED' } } },
        }),
      ]);
    return { registeredAccounts, viewingProfiles };
  }

  async list(actor: AdminIdentity, query: AdminUsersQueryDto) {
    this.requireViewAccess(actor);
    const after = query.cursor ? this.decodeCursor(query.cursor) : null;
    const where: Prisma.ViewingProfileWhereInput = {
      user: { status: { not: 'DELETED' } },
      ...(query.query
        ? { name: { contains: query.query, mode: 'insensitive' } }
        : {}),
      ...(after
        ? {
            OR: [
              { createdAt: { lt: after.createdAt } },
              {
                createdAt: after.createdAt,
                publicId: { lt: after.profileId },
              },
            ],
          }
        : {}),
    };
    const rows = await this.prisma.viewingProfile.findMany({
      where,
      orderBy: [{ createdAt: 'desc' }, { publicId: 'desc' }],
      take: query.limit + 1,
      select: {
        publicId: true,
        name: true,
        avatarKey: true,
        createdAt: true,
        user: { select: { status: true } },
      },
    });
    const page = rows.slice(0, query.limit);
    const last = page.at(-1);
    return {
      items: page.map((row) => ({
        id: row.publicId,
        profileName: row.name,
        avatarUrl: row.avatarKey,
        createdAt: row.createdAt,
        status: row.user.status,
      })),
      nextCursor:
        rows.length > query.limit && last
          ? this.encodeCursor({
              createdAt: last.createdAt.toISOString(),
              profileId: last.publicId,
            })
          : null,
    };
  }

  private requireViewAccess(actor: AdminIdentity): void {
    if (!hasAdminCapability(actor.role, 'VIEW_ADMIN')) {
      throw new ApiHttpException(
        'FORBIDDEN',
        'You do not have permission to perform this action.',
        403,
      );
    }
  }

  private encodeCursor(cursor: AdminUserCursor): string {
    return Buffer.from(JSON.stringify(cursor), 'utf8').toString('base64url');
  }

  private decodeCursor(value: string): { createdAt: Date; profileId: string } {
    try {
      const parsed = JSON.parse(
        Buffer.from(value, 'base64url').toString('utf8'),
      ) as Partial<AdminUserCursor>;
      const createdAt = new Date(parsed.createdAt ?? '');
      if (
        Number.isNaN(createdAt.getTime()) ||
        typeof parsed.profileId !== 'string' ||
        !/^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(
          parsed.profileId,
        )
      ) {
        throw new Error('invalid cursor');
      }
      return { createdAt, profileId: parsed.profileId };
    } catch {
      throw new ApiHttpException(
        'INVALID_CURSOR',
        'The user page cursor is invalid.',
        400,
      );
    }
  }
}
