export type UserStatus = 'PENDING_VERIFICATION' | 'ACTIVE' | 'DISABLED';

export interface AuthUser {
  readonly id: string;
  readonly displayName: string;
  readonly email: string;
  readonly passwordHash: string;
  readonly status: UserStatus;
}

export interface VerificationState {
  readonly id: string;
  readonly user: AuthUser;
  readonly codeHash: string;
  readonly expiresAt: Date;
  readonly failedAttempts: number;
  readonly consumedAt: Date | null;
}

export interface NewSessionRecord {
  readonly id: string;
  readonly familyId: string;
  readonly userId: string;
  readonly refreshTokenHash: string;
  readonly expiresAt: Date;
}

export interface PublicUser {
  readonly id: string;
  readonly displayName: string;
  readonly email: string;
}

export function toPublicUser(user: AuthUser): PublicUser {
  return {
    id: user.id,
    displayName: user.displayName,
    email: user.email,
  };
}
