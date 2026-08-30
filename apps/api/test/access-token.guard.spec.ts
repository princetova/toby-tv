import { Logger, type ExecutionContext } from '@nestjs/common';
import { describe, expect, it, vi } from 'vitest';

import type { FirebaseTokenVerifier } from '../src/auth/domain/auth.ports.js';
import {
  AccessTokenGuard,
  tokenShape,
} from '../src/auth/presentation/access-token.guard.js';
import type { AppConfig } from '../src/config/app-config.js';

const config = {
  firebase: { projectId: 'firebase-project' },
} as AppConfig;

function context(authorization?: string) {
  const request = {
    header: vi.fn(() => authorization),
    originalUrl: '/api/v1/auth/me',
  } as {
    header: (name: string) => string | undefined;
    originalUrl: string;
    firebaseIdentity?: unknown;
  };
  return {
    request,
    context: {
      switchToHttp: () => ({ getRequest: () => request }),
    } as ExecutionContext,
  };
}

describe('AccessTokenGuard', () => {
  it('attaches the verified Firebase identity', async () => {
    const identity = { uid: 'uid', email: 'viewer@example.com', emailVerified: true };
    const verifier: FirebaseTokenVerifier = { verifyIdToken: vi.fn().mockResolvedValue(identity) };
    const guard = new AccessTokenGuard(verifier, config);
    const test = context('Bearer firebase-id-token');

    await expect(guard.canActivate(test.context)).resolves.toBe(true);
    expect(verifier.verifyIdToken).toHaveBeenCalledWith('firebase-id-token');
    expect(test.request.firebaseIdentity).toEqual(identity);
  });

  it('distinguishes missing and malformed bearer tokens safely', async () => {
    const verifier: FirebaseTokenVerifier = { verifyIdToken: vi.fn() };
    const guard = new AccessTokenGuard(verifier, config);

    await expect(guard.canActivate(context().context)).rejects.toMatchObject({
      status: 401,
      code: 'AUTH_TOKEN_MISSING',
    });
    await expect(
      guard.canActivate(context('Basic credential').context),
    ).rejects.toMatchObject({
      status: 401,
      code: 'AUTH_TOKEN_MALFORMED',
    });
    await expect(
      guard.canActivate(context('Bearer token extra').context),
    ).rejects.toMatchObject({
      status: 401,
      code: 'AUTH_TOKEN_MALFORMED',
    });
    expect(verifier.verifyIdToken).not.toHaveBeenCalled();
  });

  it.each([
    ['auth/id-token-expired', 'AUTH_TOKEN_EXPIRED'],
    ['auth/id-token-revoked', 'AUTH_TOKEN_REVOKED'],
    ['auth/invalid-id-token', 'AUTH_TOKEN_INVALID'],
  ])('maps %s to a safe rejection code', async (providerCode, expectedCode) => {
    const verifier: FirebaseTokenVerifier = {
      verifyIdToken: vi.fn().mockRejectedValue({
        code: providerCode,
        message: 'sensitive provider detail firebase-id-token',
      }),
    };
    const guard = new AccessTokenGuard(verifier, config);

    await expect(
      guard.canActivate(context('Bearer firebase-id-token').context),
    ).rejects.toMatchObject({ status: 401, code: expectedCode });
  });

  it.each([
    [
      'Firebase ID token has incorrect "aud" claim. Sensitive project detail.',
      'AUTH_TOKEN_PROJECT_MISMATCH',
      'project_mismatch',
    ],
    [
      'Firebase ID token was issued in the future. Sensitive timestamp.',
      'AUTH_TOKEN_NOT_YET_VALID',
      'clock_skew',
    ],
    [
      'Firebase ID token has no matching kid and signature failed.',
      'AUTH_TOKEN_SIGNATURE_INVALID',
      'signature_invalid',
    ],
  ])(
    'classifies provider message without exposing it',
    async (providerMessage, expectedCode, expectedCategory) => {
      const warn = vi
        .spyOn(Logger.prototype, 'warn')
        .mockImplementation(() => {});
      const verifier: FirebaseTokenVerifier = {
        verifyIdToken: vi.fn().mockRejectedValue({
          code: 'auth/argument-error',
          message: providerMessage,
        }),
      };
      const guard = new AccessTokenGuard(verifier, config);

      await expect(
        guard.canActivate(context('Bearer secret-token-value').context),
      ).rejects.toMatchObject({ status: 401, code: expectedCode });

      const output = warn.mock.calls.flat().join(' ');
      expect(output).toContain(expectedCategory);
      expect(output).not.toContain(providerMessage);
      expect(output).not.toContain('secret-token-value');
      warn.mockRestore();
    },
  );

  it('logs only route and sanitized category, never token or provider detail', async () => {
    const warn = vi.spyOn(Logger.prototype, 'warn').mockImplementation(() => {});
    const verifier: FirebaseTokenVerifier = {
      verifyIdToken: vi.fn().mockRejectedValue({
        code: 'auth/invalid-id-token',
        message: 'sensitive provider detail',
      }),
    };
    const guard = new AccessTokenGuard(verifier, config);

    await expect(
      guard.canActivate(context('Bearer secret-token-value').context),
    ).rejects.toMatchObject({ status: 401 });

    const output = warn.mock.calls.flat().join(' ');
    expect(output).toContain('/api/v1/auth/me');
    expect(output).toContain('verification_failed');
    expect(output).not.toContain('secret-token-value');
    expect(output).not.toContain('sensitive provider detail');
    warn.mockRestore();
  });

  it('reports only safe token-shape metadata', () => {
    const encode = (value: object) =>
      Buffer.from(JSON.stringify(value)).toString('base64url');
    const token = `${encode({ alg: 'RS256', kid: 'key-id' })}.${encode({
      aud: 'firebase-project',
      iss: 'https://securetoken.google.com/firebase-project',
      sub: 'firebase-user',
      iat: Math.floor(Date.now() / 1000),
      exp: Math.floor(Date.now() / 1000) + 3600,
    })}.signature`;

    expect(tokenShape(token, 'firebase-project')).toEqual({
      characterLength: token.length,
      segmentCount: 3,
      headerDecodable: true,
      payloadDecodable: true,
      algorithmIsRs256: true,
      keyIdPresent: true,
      audienceMatches: true,
      issuerMatches: true,
      subjectPresent: true,
      expiredByClaims: false,
      issuedInFuture: false,
    });
  });
});
