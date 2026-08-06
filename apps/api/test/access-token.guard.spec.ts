import type { ExecutionContext } from '@nestjs/common';
import { describe, expect, it, vi } from 'vitest';

import type { FirebaseTokenVerifier } from '../src/auth/domain/auth.ports.js';
import { AccessTokenGuard } from '../src/auth/presentation/access-token.guard.js';

function context(authorization?: string) {
  const request = {
    header: vi.fn(() => authorization),
  } as { header: (name: string) => string | undefined; firebaseIdentity?: unknown };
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
    const guard = new AccessTokenGuard(verifier);
    const test = context('Bearer firebase-id-token');

    await expect(guard.canActivate(test.context)).resolves.toBe(true);
    expect(verifier.verifyIdToken).toHaveBeenCalledWith('firebase-id-token');
    expect(test.request.firebaseIdentity).toEqual(identity);
  });

  it('rejects missing or invalid Firebase tokens without leaking verifier errors', async () => {
    const verifier: FirebaseTokenVerifier = {
      verifyIdToken: vi.fn().mockRejectedValue(new Error('sensitive provider detail')),
    };
    const guard = new AccessTokenGuard(verifier);

    await expect(guard.canActivate(context().context)).rejects.toMatchObject({ status: 401 });
    await expect(guard.canActivate(context('Bearer invalid').context)).rejects.toMatchObject({ status: 401 });
  });
});
