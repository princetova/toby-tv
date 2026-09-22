export type UserStatus =
  | 'PENDING_VERIFICATION'
  | 'ACTIVE'
  | 'DISABLED'
  | 'DELETION_PENDING'
  | 'DELETED';

export interface FirebaseIdentity {
  readonly uid: string;
  readonly email: string;
  readonly emailVerified: boolean;
}

export interface AuthUser {
  readonly id: string;
  readonly firebaseUid: string | null;
  readonly displayName: string;
  readonly email: string;
  readonly status: UserStatus;
}

export interface ProfileSyncInput {
  readonly firebaseUid: string;
  readonly email: string;
  readonly emailVerified: boolean;
  readonly displayName: string;
  readonly marketingOptIn: boolean;
  readonly termsVersion: string;
  readonly termsAcceptedAt: Date;
}
