import { CanActivate, ExecutionContext, Injectable } from '@nestjs/common';
import type { Request } from 'express';

import { ApiHttpException } from '../../common/http/api-http.exception.js';
import { PrismaService } from '../../prisma/prisma.service.js';

@Injectable()
export class AdminGuard implements CanActivate {
  constructor(private readonly prisma: PrismaService) {}

  async canActivate(context: ExecutionContext): Promise<boolean> {
    const request = context.switchToHttp().getRequest<Request>();
    const identity = request.firebaseIdentity;
    if (!identity) {
      throw new ApiHttpException('UNAUTHORIZED', 'Authentication is required.', 401);
    }
    if (!identity.emailVerified) {
      throw new ApiHttpException(
        'FORBIDDEN',
        'You do not have permission to perform this action.',
        403,
      );
    }
    const administrator = await this.prisma.administrator.findFirst({
      where: {
        active: true,
        user: {
          firebaseUid: identity.uid,
          status: 'ACTIVE',
          emailVerifiedAt: { not: null },
        },
      },
      select: { id: true, userId: true, role: true },
    });
    if (!administrator) {
      throw new ApiHttpException(
        'FORBIDDEN',
        'You do not have permission to perform this action.',
        403,
      );
    }
    request.adminIdentity = administrator;
    return true;
  }
}
