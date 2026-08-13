import { createParamDecorator, type ExecutionContext } from '@nestjs/common';
import type { Request } from 'express';

import type { AdminIdentity } from '../domain/admin.models.js';

export const CurrentAdmin = createParamDecorator(
  (_data: unknown, context: ExecutionContext): AdminIdentity => {
    const identity = context.switchToHttp().getRequest<Request>().adminIdentity;
    if (!identity) throw new Error('Administrator identity is missing');
    return identity;
  },
);
