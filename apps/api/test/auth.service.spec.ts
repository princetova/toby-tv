import { describe, expect, it } from 'vitest';

import {
  AuthService,
  type RegistrationInput,
} from '../src/auth/application/auth.service.js';
import type {
  AuthUser,
  NewSessionRecord,
  VerificationState,
} from '../src/auth/domain/auth.models.js';
import type {
  AuthRepository,
  Clock,
  EmailSender,
  PasswordHasher,
  RegistrationPersistence,
  TokenIssuer,
} from '../src/auth/domain/auth.ports.js';
import { ApiHttpException } from '../src/common/http/api-http.exception.js';
import type { AppConfig } from '../src/config/app-config.js';

const now = new Date('2026-08-03T12:00:00.000Z');

class FixedClock implements Clock {
  now(): Date {
    return new Date(now);
  }
}

class FakePasswordHasher implements PasswordHasher {
  hash(password: string): Promise<string> {
    return Promise.resolve(`hashed:${password}`);
  }

  verify(password: string, encodedHash?: string): Promise<boolean> {
    return Promise.resolve(encodedHash === `hashed:${password}`);
  }
}

class FakeTokenIssuer implements TokenIssuer {
  createAccessToken(userId: string): Promise<string> {
    return Promise.resolve(`access:${userId}`);
  }

  verifyAccessToken(token: string): Promise<string> {
    return Promise.resolve(token.replace('access:', ''));
  }
}

class CapturingEmailSender implements EmailSender {
  readonly deliveries: Array<{
    email: string;
    displayName: string;
    code: string;
    expiresInMinutes: number;
  }> = [];

  sendVerificationCode(input: {
    email: string;
    displayName: string;
    code: string;
    expiresInMinutes: number;
  }): Promise<void> {
    this.deliveries.push(input);
    return Promise.resolve();
  }
}

class MemoryAuthRepository implements AuthRepository {
  user: AuthUser | null = null;
  verification: VerificationState | null = null;
  sessions: NewSessionRecord[] = [];

  savePendingRegistration(input: RegistrationPersistence) {
    if (this.user?.status === 'ACTIVE') {
      return Promise.resolve({ user: this.user, verificationIssued: false });
    }
    this.user = {
      id: 'user-1',
      displayName: input.displayName,
      email: input.email,
      passwordHash: input.passwordHash,
      status: 'PENDING_VERIFICATION',
    };
    this.verification = {
      id: 'challenge-1',
      user: this.user,
      codeHash: input.verificationCodeHash,
      expiresAt: input.verificationExpiresAt,
      failedAttempts: 0,
      consumedAt: null,
    };
    return Promise.resolve({ user: this.user, verificationIssued: true });
  }

  replaceVerificationChallenge(
    email: string,
    codeHash: string,
    expiresAt: Date,
  ) {
    if (!this.user || this.user.email !== email) {
      return Promise.resolve(null);
    }
    this.verification = {
      id: 'challenge-2',
      user: this.user,
      codeHash,
      expiresAt,
      failedAttempts: 0,
      consumedAt: null,
    };
    return Promise.resolve(this.user);
  }

  findVerification(email: string) {
    return Promise.resolve(
      this.verification?.user.email === email ? this.verification : null,
    );
  }

  recordFailedVerification(): Promise<void> {
    if (this.verification) {
      this.verification = {
        ...this.verification,
        failedAttempts: this.verification.failedAttempts + 1,
      };
    }
    return Promise.resolve();
  }

  activateUserAndCreateSession(
    userId: string,
    _challengeId: string,
    session: NewSessionRecord,
  ) {
    if (!this.user || this.user.id !== userId) {
      return Promise.resolve(null);
    }
    this.user = { ...this.user, status: 'ACTIVE' };
    this.sessions.push(session);
    return Promise.resolve(this.user);
  }

  findUserByEmail(email: string) {
    return Promise.resolve(this.user?.email === email ? this.user : null);
  }

  findActiveUserById(userId: string) {
    return Promise.resolve(
      this.user?.id === userId && this.user.status === 'ACTIVE'
        ? this.user
        : null,
    );
  }

  createSession(session: NewSessionRecord): Promise<void> {
    this.sessions.push(session);
    return Promise.resolve();
  }

  rotateSession(
    currentRefreshTokenHash: string,
    replacement: NewSessionRecord,
  ) {
    const current = this.sessions.find(
      (session) => session.refreshTokenHash === currentRefreshTokenHash,
    );
    if (!current || !this.user) {
      return Promise.resolve(null);
    }
    this.sessions.push({
      ...replacement,
      userId: current.userId,
      familyId: current.familyId,
    });
    return Promise.resolve(this.user);
  }

  revokeSession(refreshTokenHash: string): Promise<void> {
    this.sessions = this.sessions.filter(
      (session) => session.refreshTokenHash !== refreshTokenHash,
    );
    return Promise.resolve();
  }
}

const config: AppConfig = {
  environment: 'test',
  port: 3000,
  corsOrigins: [],
  databaseUrl: 'postgresql://example.invalid/test',
  auth: {
    accessTokenSecret: 'a'.repeat(32),
    accessTokenTtlSeconds: 900,
    refreshTokenTtlDays: 30,
    verificationCodeTtlMinutes: 15,
    verificationCodePepper: 'b'.repeat(32),
    issuer: 'test',
    audience: 'test',
    termsVersion: '2026-08-03',
  },
  email: { provider: 'console', fromAddress: 'test@example.invalid' },
};

const registration: RegistrationInput = {
  displayName: 'Toby Viewer',
  email: ' Viewer@Example.com ',
  password: 'a long memorable passphrase',
  marketingOptIn: false,
};

function createFixture() {
  const repository = new MemoryAuthRepository();
  const emailSender = new CapturingEmailSender();
  const service = new AuthService(
    repository,
    new FakePasswordHasher(),
    new FakeTokenIssuer(),
    emailSender,
    new FixedClock(),
    config,
  );
  return { service, repository, emailSender };
}

describe('AuthService', () => {
  it('normalizes registration data and sends a six-digit code', async () => {
    const { service, repository, emailSender } = createFixture();

    const response = await service.register(registration);

    expect(repository.user).toMatchObject({
      displayName: 'Toby Viewer',
      email: 'viewer@example.com',
      passwordHash: 'hashed:a long memorable passphrase',
      status: 'PENDING_VERIFICATION',
    });
    expect(emailSender.deliveries).toHaveLength(1);
    expect(emailSender.deliveries[0]?.code).toMatch(/^\d{6}$/);
    expect(response).toMatchObject({
      status: 'verification_required',
      email: 'viewer@example.com',
      expiresInSeconds: 900,
    });
  });

  it('activates a verified account and returns a persisted session', async () => {
    const { service, repository, emailSender } = createFixture();
    await service.register(registration);
    const code = emailSender.deliveries[0]?.code ?? '';

    const response = await service.verifyEmail(registration.email, code);

    expect(repository.user?.status).toBe('ACTIVE');
    expect(repository.sessions).toHaveLength(1);
    expect(response.user.email).toBe('viewer@example.com');
    expect(response.session.accessToken).toBe('access:user-1');
    expect(response.session.refreshToken).toHaveLength(43);
  });

  it('counts a wrong verification attempt and returns a generic failure', async () => {
    const { service, repository } = createFixture();
    await service.register(registration);

    await expect(
      service.verifyEmail(registration.email, '000000'),
    ).rejects.toMatchObject({
      code: 'INVALID_VERIFICATION_CODE',
    } satisfies Partial<ApiHttpException>);
    expect(repository.verification?.failedAttempts).toBe(1);
  });

  it('uses the same login failure for unknown and incorrect credentials', async () => {
    const { service } = createFixture();

    await expect(
      service.login('missing@example.com', 'not the password'),
    ).rejects.toMatchObject({ code: 'INVALID_CREDENTIALS' });

    await service.register(registration);
    await expect(
      service.login(registration.email, 'not the password'),
    ).rejects.toMatchObject({ code: 'INVALID_CREDENTIALS' });
  });

  it('logs in an active user and revokes the supplied session on logout', async () => {
    const { service, repository, emailSender } = createFixture();
    await service.register(registration);
    await service.verifyEmail(
      registration.email,
      emailSender.deliveries[0]?.code ?? '',
    );

    const response = await service.login(
      registration.email,
      registration.password,
    );
    expect(repository.sessions).toHaveLength(2);

    await service.logout(response.session.refreshToken);
    expect(repository.sessions).toHaveLength(1);
  });

  it('authenticates canonically equivalent Unicode passwords', async () => {
    const { service, repository, emailSender } = createFixture();
    const decomposedPassword = 'a memorable cafe\u0301 passphrase';
    const composedPassword = 'a memorable café passphrase';

    await service.register({
      ...registration,
      password: decomposedPassword,
    });
    expect(repository.user?.passwordHash).toBe(`hashed:${composedPassword}`);

    await service.verifyEmail(
      registration.email,
      emailSender.deliveries[0]?.code ?? '',
    );
    const response = await service.login(
      registration.email,
      composedPassword,
    );

    expect(response.user.email).toBe('viewer@example.com');
  });
});
