import type {
  AuthUser,
  FirebaseIdentity,
  ProfileSyncInput,
} from './auth.models.js';

export const AUTH_REPOSITORY = Symbol('AUTH_REPOSITORY');
export const FIREBASE_TOKEN_VERIFIER = Symbol('FIREBASE_TOKEN_VERIFIER');

export interface AuthRepository {
  syncProfile(input: ProfileSyncInput): Promise<AuthUser>;
  findByFirebaseUid(firebaseUid: string): Promise<AuthUser | null>;
  refreshFirebaseIdentity(identity: FirebaseIdentity): Promise<AuthUser | null>;
}

export interface FirebaseTokenVerifier {
  verifyIdToken(token: string): Promise<FirebaseIdentity>;
}
