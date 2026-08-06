import { createParamDecorator, type ExecutionContext } from '@nestjs/common';
import type { Request } from 'express';

import type { FirebaseIdentity } from '../domain/auth.models.js';

export const CurrentFirebaseUser = createParamDecorator(
  (_data: unknown, context: ExecutionContext): FirebaseIdentity => {
    const request = context.switchToHttp().getRequest<Request>();
    if (!request.firebaseIdentity) {
      throw new Error('Firebase identity is missing after authentication');
    }
    return request.firebaseIdentity;
  },
);
