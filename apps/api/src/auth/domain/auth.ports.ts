import type {
  AuthUser,
  NewSessionRecord,
  VerificationState,
} from './auth.models.js';

export const AUTH_REPOSITORY = Symbol('AUTH_REPOSITORY');
export const PASSWORD_HASHER = Symbol('PASSWORD_HASHER');
export const TOKEN_ISSUER = Symbol('TOKEN_ISSUER');
export const EMAIL_SENDER = Symbol('EMAIL_SENDER');
export const CLOCK = Symbol('CLOCK');

export interface RegistrationPersistence {
  readonly email: string;
  readonly displayName: string;
  readonly passwordHash: string;
  readonly marketingOptIn: boolean;
  readonly termsVersion: string;
  readonly termsAcceptedAt: Date;
  readonly verificationCodeHash: string;
  readonly verificationExpiresAt: Date;
}

export interface AuthRepository {
  savePendingRegistration(
    input: RegistrationPersistence,
  ): Promise<{ user: AuthUser; verificationIssued: boolean }>;
  replaceVerificationChallenge(
    email: string,
    codeHash: string,
    expiresAt: Date,
  ): Promise<AuthUser | null>;
  findVerification(email: string): Promise<VerificationState | null>;
  recordFailedVerification(id: string): Promise<void>;
  activateUserAndCreateSession(
    userId: string,
    challengeId: string,
    session: NewSessionRecord,
    now: Date,
  ): Promise<AuthUser | null>;
  findUserByEmail(email: string): Promise<AuthUser | null>;
  findActiveUserById(userId: string): Promise<AuthUser | null>;
  createSession(session: NewSessionRecord): Promise<void>;
  rotateSession(
    currentRefreshTokenHash: string,
    replacement: NewSessionRecord,
    now: Date,
  ): Promise<AuthUser | null>;
  revokeSession(refreshTokenHash: string, now: Date): Promise<void>;
}

export interface PasswordHasher {
  hash(password: string): Promise<string>;
  verify(password: string, encodedHash?: string): Promise<boolean>;
}

export interface TokenIssuer {
  createAccessToken(userId: string): Promise<string>;
  verifyAccessToken(token: string): Promise<string>;
}

export interface EmailSender {
  sendVerificationCode(input: {
    readonly email: string;
    readonly displayName: string;
    readonly code: string;
    readonly expiresInMinutes: number;
  }): Promise<void>;
}

export interface Clock {
  now(): Date;
}
