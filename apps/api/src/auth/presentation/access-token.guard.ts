import {
  CanActivate,
  ExecutionContext,
  Inject,
  Injectable,
} from '@nestjs/common';
import type { Request } from 'express';

import { ApiHttpException } from '../../common/http/api-http.exception.js';
import {
  TOKEN_ISSUER,
  type TokenIssuer,
} from '../domain/auth.ports.js';

@Injectable()
export class AccessTokenGuard implements CanActivate {
  constructor(
    @Inject(TOKEN_ISSUER) private readonly tokenIssuer: TokenIssuer,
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
    request.authenticatedUserId = await this.tokenIssuer.verifyAccessToken(token);
    return true;
  }
}
