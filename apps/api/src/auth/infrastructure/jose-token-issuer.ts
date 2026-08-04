import { Inject, Injectable } from '@nestjs/common';
import { jwtVerify, SignJWT } from 'jose';

import { ApiHttpException } from '../../common/http/api-http.exception.js';
import { APP_CONFIG, type AppConfig } from '../../config/app-config.js';
import type { TokenIssuer } from '../domain/auth.ports.js';

@Injectable()
export class JoseTokenIssuer implements TokenIssuer {
  private readonly secret: Uint8Array;

  constructor(@Inject(APP_CONFIG) private readonly config: AppConfig) {
    this.secret = new TextEncoder().encode(config.auth.accessTokenSecret);
  }

  createAccessToken(userId: string): Promise<string> {
    return new SignJWT({})
      .setProtectedHeader({ alg: 'HS256', typ: 'JWT' })
      .setSubject(userId)
      .setIssuer(this.config.auth.issuer)
      .setAudience(this.config.auth.audience)
      .setIssuedAt()
      .setExpirationTime(
        `${this.config.auth.accessTokenTtlSeconds} seconds`,
      )
      .sign(this.secret);
  }

  async verifyAccessToken(token: string): Promise<string> {
    try {
      const result = await jwtVerify(token, this.secret, {
        algorithms: ['HS256'],
        issuer: this.config.auth.issuer,
        audience: this.config.auth.audience,
      });
      if (!result.payload.sub) {
        throw new Error('Missing token subject');
      }
      return result.payload.sub;
    } catch {
      throw new ApiHttpException(
        'UNAUTHORIZED',
        'Authentication is required.',
        401,
      );
    }
  }
}
