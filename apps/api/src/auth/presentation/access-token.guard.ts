import {
  CanActivate,
  ExecutionContext,
  Inject,
  Injectable,
} from '@nestjs/common';
import type { Request } from 'express';

import { ApiHttpException } from '../../common/http/api-http.exception.js';
import {
  FIREBASE_TOKEN_VERIFIER,
  type FirebaseTokenVerifier,
} from '../domain/auth.ports.js';

@Injectable()
export class AccessTokenGuard implements CanActivate {
  constructor(
    @Inject(FIREBASE_TOKEN_VERIFIER)
    private readonly tokenVerifier: FirebaseTokenVerifier,
  ) {}

  async canActivate(context: ExecutionContext): Promise<boolean> {
    const request = context.switchToHttp().getRequest<Request>();
    const authorization = request.header('authorization');
    const [scheme, token] = authorization?.split(' ') ?? [];
    if (scheme?.toLowerCase() !== 'bearer' || !token) {
      throw new ApiHttpException(
        'UNAUTHORIZED',
        'Authentication is required.',
        401,
      );
    }
    try {
      request.firebaseIdentity = await this.tokenVerifier.verifyIdToken(token);
      return true;
    } catch {
      throw new ApiHttpException(
        'UNAUTHORIZED',
        'Authentication is required.',
        401,
      );
    }
  }
}
