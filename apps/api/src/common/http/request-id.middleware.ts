import { randomUUID } from 'node:crypto';

import { Injectable, type NestMiddleware } from '@nestjs/common';
import type { NextFunction, Request, Response } from 'express';

import type { FirebaseIdentity } from '../../auth/domain/auth.models.js';
import type { AdminIdentity } from '../../admin/domain/admin.models.js';

declare global {
  namespace Express {
    interface Request {
      id: string;
      firebaseIdentity?: FirebaseIdentity;
      adminIdentity?: AdminIdentity;
    }
  }
}

@Injectable()
export class RequestIdMiddleware implements NestMiddleware {
  use(request: Request, response: Response, next: NextFunction): void {
    const supplied = request.header('x-request-id')?.trim();
    request.id = supplied && supplied.length <= 128 ? supplied : randomUUID();
    response.setHeader('x-request-id', request.id);
    next();
  }
}
