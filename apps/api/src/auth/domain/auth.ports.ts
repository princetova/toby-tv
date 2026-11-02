import type {
  AuthUser,
  FirebaseIdentity,
  ProfileSyncInput,
} from './auth.models.js';

export const AUTH_REPOSITORY = Symbol('AUTH_REPOSITORY');
export const FIREBASE_TOKEN_VERIFIER = Symbol('FIREBASE_TOKEN_VERIFIER');
export const FIREBASE_ACCOUNT_ADMIN = Symbol('FIREBASE_ACCOUNT_ADMIN');
export const ACCOUNT_DELETION_REPOSITORY = Symbol(
  'ACCOUNT_DELETION_REPOSITORY',
);

export interface AuthRepository {
  syncProfile(input: ProfileSyncInput): Promise<AuthUser>;
  findByFirebaseUid(firebaseUid: string): Promise<AuthUser | null>;
  refreshFirebaseIdentity(identity: FirebaseIdentity): Promise<AuthUser | null>;
}

export interface FirebaseTokenVerifier {
  verifyIdToken(token: string): Promise<FirebaseIdentity>;
}

export interface FirebaseAccountAdmin {
  deleteUser(firebaseUid: string): Promise<void>;
}

export interface AccountDeletionSnapshot {
  readonly userId: string | null;
  readonly profileId: string | null;
  readonly avatarReference: string | null;
  readonly storageKeys: readonly string[];
}

export interface AccountDeletionRepository {
  prepare(firebaseUid: string): Promise<AccountDeletionSnapshot>;
  removePreparedData(snapshot: AccountDeletionSnapshot): Promise<void>;
  finalize(userId: string, firebaseUid: string): Promise<void>;
}
