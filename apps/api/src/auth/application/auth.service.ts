import { Inject, Injectable } from '@nestjs/common';

import { ApiHttpException } from '../../common/http/api-http.exception.js';
import { APP_CONFIG, type AppConfig } from '../../config/app-config.js';
import type { AuthUser, FirebaseIdentity } from '../domain/auth.models.js';
import {
  AUTH_REPOSITORY,
  type AuthRepository,
} from '../domain/auth.ports.js';

export interface ProfileSyncRequest {
  readonly displayName: string;
  readonly marketingOptIn: boolean;
}

function publicUser(user: AuthUser) {
  return {
    id: user.id,
    displayName: user.displayName,
    email: user.email,
  };
}

@Injectable()
export class AuthService {
  constructor(
    @Inject(AUTH_REPOSITORY) private readonly repository: AuthRepository,
    @Inject(APP_CONFIG) private readonly config: AppConfig,
  ) {}

  async syncProfile(
    identity: FirebaseIdentity,
    input: ProfileSyncRequest,
  ) {
    try {
      const user = await this.repository.syncProfile({
        firebaseUid: identity.uid,
        email: identity.email.trim().toLowerCase(),
        emailVerified: identity.emailVerified,
        displayName: input.displayName.trim(),
        marketingOptIn: input.marketingOptIn,
        termsVersion: this.config.auth.termsVersion,
        termsAcceptedAt: new Date(),
      });
      this.assertAccountAvailable(user);
      return publicUser(user);
    } catch (error) {
      if (error instanceof ApiHttpException) {
        throw error;
      }
      if (error instanceof Error && error.message === 'FIREBASE_IDENTITY_CONFLICT') {
        throw new ApiHttpException(
          'IDENTITY_CONFLICT',
          'This email is already linked to another account.',
          409,
        );
      }
      throw error;
    }
  }

  async getCurrentUser(identity: FirebaseIdentity) {
    const user = await this.repository.refreshFirebaseIdentity(identity);
    if (!user) {
      throw new ApiHttpException(
        'PROFILE_NOT_FOUND',
        'Complete account setup before continuing.',
        404,
      );
    }
    this.assertUsable(user, identity);
    return publicUser(user);
  }

  private assertUsable(user: AuthUser, identity: FirebaseIdentity): void {
    this.assertAccountAvailable(user);
    if (!identity.emailVerified || user.status !== 'ACTIVE') {
      throw new ApiHttpException(
        'EMAIL_NOT_VERIFIED',
        'Verify your email before continuing.',
        403,
      );
    }
  }

  private assertAccountAvailable(user: AuthUser): void {
    if (user.status === 'DELETION_PENDING' || user.status === 'DELETED') {
      throw new ApiHttpException(
        'ACCOUNT_DELETION_IN_PROGRESS',
        'This account is being deleted.',
        403,
      );
    }
    if (user.status === 'DISABLED') {
      throw new ApiHttpException(
        'ACCOUNT_DISABLED',
        'This account is unavailable.',
        403,
      );
    }
  }
}
