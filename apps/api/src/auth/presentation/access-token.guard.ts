import {
  CanActivate,
  ExecutionContext,
  Inject,
  Injectable,
  Logger,
} from '@nestjs/common';
import type { Request } from 'express';

import { ApiHttpException } from '../../common/http/api-http.exception.js';
import { APP_CONFIG, type AppConfig } from '../../config/app-config.js';
import {
  FIREBASE_TOKEN_VERIFIER,
  type FirebaseTokenVerifier,
} from '../domain/auth.ports.js';

@Injectable()
export class AccessTokenGuard implements CanActivate {
  private readonly logger = new Logger(AccessTokenGuard.name);

  constructor(
    @Inject(FIREBASE_TOKEN_VERIFIER)
    private readonly tokenVerifier: FirebaseTokenVerifier,
    @Inject(APP_CONFIG) private readonly config: AppConfig,
  ) {}

  async canActivate(context: ExecutionContext): Promise<boolean> {
    const request = context.switchToHttp().getRequest<Request>();
    const authorization = request.header('authorization');
    if (!authorization) {
      this.logRejection(request, 'missing');
      throw new ApiHttpException(
        'AUTH_TOKEN_MISSING',
        'Authentication is required.',
        401,
      );
    }

    const parts = authorization.trim().split(/\s+/);
    const [scheme, token] = parts;
    if (
      parts.length !== 2 ||
      scheme?.toLowerCase() !== 'bearer' ||
      !token
    ) {
      this.logRejection(request, 'malformed');
      throw new ApiHttpException(
        'AUTH_TOKEN_MALFORMED',
        'Authentication is required.',
        401,
      );
    }

    try {
      request.firebaseIdentity = await this.tokenVerifier.verifyIdToken(token);
      return true;
    } catch (error) {
      const failure = firebaseFailure(error);
      this.logRejection(
        request,
        failure.category,
        tokenShape(token, this.config.firebase.projectId),
      );
      throw new ApiHttpException(
        failure.code,
        'Authentication is required.',
        401,
      );
    }
  }

  private logRejection(
    request: Request,
    category: string,
    shape?: FirebaseTokenShape,
  ): void {
    this.logger.warn(
      JSON.stringify({
        event: 'firebase_auth_rejected',
        route: request.originalUrl ?? request.url ?? 'unknown',
        category,
        ...(shape ? { tokenShape: shape } : {}),
      }),
    );
  }
}

interface FirebaseTokenShape {
  readonly characterLength: number;
  readonly segmentCount: number;
  readonly headerDecodable: boolean;
  readonly payloadDecodable: boolean;
  readonly algorithmIsRs256: boolean;
  readonly keyIdPresent: boolean;
  readonly audienceMatches: boolean;
  readonly issuerMatches: boolean;
  readonly subjectPresent: boolean;
  readonly expiredByClaims: boolean;
  readonly issuedInFuture: boolean;
}

export function tokenShape(
  token: string,
  expectedProjectId: string,
): FirebaseTokenShape {
  const segments = token.split('.');
  const header = decodeJwtSegment(segments[0]);
  const payload = decodeJwtSegment(segments[1]);
  const nowSeconds = Math.floor(Date.now() / 1000);
  const expiration = numberClaim(payload, 'exp');
  const issuedAt = numberClaim(payload, 'iat');

  return {
    characterLength: token.length,
    segmentCount: segments.length,
    headerDecodable: header !== null,
    payloadDecodable: payload !== null,
    algorithmIsRs256: header?.alg === 'RS256',
    keyIdPresent:
      typeof header?.kid === 'string' && header.kid.trim().length > 0,
    audienceMatches: payload?.aud === expectedProjectId,
    issuerMatches:
      payload?.iss === `https://securetoken.google.com/${expectedProjectId}`,
    subjectPresent:
      typeof payload?.sub === 'string' && payload.sub.trim().length > 0,
    expiredByClaims: expiration !== null && expiration <= nowSeconds,
    issuedInFuture: issuedAt !== null && issuedAt > nowSeconds + 300,
  };
}

function decodeJwtSegment(
  segment: string | undefined,
): Record<string, unknown> | null {
  if (!segment) return null;
  try {
    const decoded = JSON.parse(
      Buffer.from(segment, 'base64url').toString('utf8'),
    ) as unknown;
    return typeof decoded === 'object' && decoded !== null
      ? (decoded as Record<string, unknown>)
      : null;
  } catch {
    return null;
  }
}

function numberClaim(
  payload: Record<string, unknown> | null,
  name: string,
): number | null {
  const value = payload?.[name];
  return typeof value === 'number' && Number.isFinite(value) ? value : null;
}

export function firebaseFailure(error: unknown): {
  readonly code: string;
  readonly category: string;
} {
  const providerCode =
    typeof error === 'object' &&
    error !== null &&
    'code' in error &&
    typeof error.code === 'string'
      ? error.code
      : '';
  const providerMessage =
    typeof error === 'object' &&
    error !== null &&
    'message' in error &&
    typeof error.message === 'string'
      ? error.message.toLowerCase()
      : '';

  if (providerCode === 'auth/id-token-expired') {
    return { code: 'AUTH_TOKEN_EXPIRED', category: 'expired' };
  }
  if (providerCode === 'auth/id-token-revoked') {
    return { code: 'AUTH_TOKEN_REVOKED', category: 'revoked' };
  }
  if (
    providerMessage.includes('incorrect "aud"') ||
    providerMessage.includes('incorrect aud') ||
    providerMessage.includes('incorrect issuer') ||
    providerMessage.includes('incorrect "iss"')
  ) {
    return {
      code: 'AUTH_TOKEN_PROJECT_MISMATCH',
      category: 'project_mismatch',
    };
  }
  if (
    providerMessage.includes('issued in the future') ||
    providerMessage.includes('not yet valid')
  ) {
    return { code: 'AUTH_TOKEN_NOT_YET_VALID', category: 'clock_skew' };
  }
  if (
    providerMessage.includes('no matching kid') ||
    providerMessage.includes('signature')
  ) {
    return {
      code: 'AUTH_TOKEN_SIGNATURE_INVALID',
      category: 'signature_invalid',
    };
  }
  if (
    providerCode === 'app/invalid-credential' ||
    providerCode === 'auth/invalid-credential' ||
    providerCode === 'auth/insufficient-permission'
  ) {
    return {
      code: 'AUTH_ADMIN_CONFIGURATION_ERROR',
      category: 'admin_configuration',
    };
  }
  if (providerCode === 'auth/argument-error') {
    if (providerMessage.includes('decoding firebase id token failed')) {
      return { code: 'AUTH_TOKEN_INVALID', category: 'decoding_failed' };
    }
    if (providerMessage.includes('no "kid" claim')) {
      return { code: 'AUTH_TOKEN_INVALID', category: 'missing_key_id' };
    }
    if (providerMessage.includes('no "alg" claim')) {
      return { code: 'AUTH_TOKEN_INVALID', category: 'missing_algorithm' };
    }
    if (providerMessage.includes('incorrect algorithm')) {
      return { code: 'AUTH_TOKEN_INVALID', category: 'invalid_algorithm' };
    }
    if (providerMessage.includes('no "sub" claim')) {
      return { code: 'AUTH_TOKEN_INVALID', category: 'missing_subject' };
    }
    return { code: 'AUTH_TOKEN_INVALID', category: 'malformed_or_invalid' };
  }
  return { code: 'AUTH_TOKEN_INVALID', category: 'verification_failed' };
}
