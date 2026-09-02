import { Inject, Injectable } from '@nestjs/common';

import type { FirebaseIdentity } from '../../auth/domain/auth.models.js';
import { ApiHttpException } from '../../common/http/api-http.exception.js';
import {
  VIEWING_PROFILE_REPOSITORY,
  type ViewingProfileRepository,
} from '../domain/profile.ports.js';

export interface CreateProfileRequest {
  readonly name: string;
  readonly avatarKey?: string;
}

export interface UpdateProfileRequest {
  readonly name?: string;
  readonly avatarKey?: string | null;
  readonly bio?: string | null;
}

@Injectable()
export class ProfileService {
  constructor(
    @Inject(VIEWING_PROFILE_REPOSITORY)
    private readonly repository: ViewingProfileRepository,
  ) {}

  async get(identity: FirebaseIdentity) {
    this.assertVerified(identity);
    const profile = await this.repository.findByFirebaseUid(identity.uid);
    if (!profile) {
      throw new ApiHttpException(
        'VIEWING_PROFILE_NOT_FOUND',
        'Create your viewing profile to continue.',
        404,
      );
    }
    return profile;
  }

  async create(identity: FirebaseIdentity, input: CreateProfileRequest) {
    this.assertVerified(identity);
    try {
      return await this.repository.create({
        firebaseUid: identity.uid,
        name: input.name.trim(),
        avatarKey: input.avatarKey ?? null,
      });
    } catch (error) {
      if (error instanceof Error && error.message === 'PROFILE_ALREADY_EXISTS') {
        throw new ApiHttpException(
          'VIEWING_PROFILE_ALREADY_EXISTS',
          'This account already has its viewing profile.',
          409,
        );
      }
      if (error instanceof Error && error.message === 'ACCOUNT_NOT_FOUND') {
        throw new ApiHttpException(
          'PROFILE_OWNER_NOT_FOUND',
          'Complete account setup before creating a profile.',
          404,
        );
      }
      if (error instanceof Error && error.message === 'ACCOUNT_NOT_AVAILABLE') {
        throw new ApiHttpException(
          'ACCOUNT_DISABLED',
          'This account is unavailable.',
          403,
        );
      }
      throw error;
    }
  }

  async getPublic(identity: FirebaseIdentity, publicProfileId: string) {
    this.assertVerified(identity);
    const profile = await this.repository.findPublicById(publicProfileId);
    if (!profile) {
      throw new ApiHttpException(
        'PUBLIC_PROFILE_NOT_AVAILABLE',
        'This profile is unavailable.',
        404,
      );
    }
    return {
      publicProfileId: profile.publicProfileId,
      displayName: profile.displayName,
      avatarRef: profile.avatarRef,
      bio: profile.bio,
      isViewer: profile.ownerFirebaseUid === identity.uid,
    };
  }

  async update(identity: FirebaseIdentity, input: UpdateProfileRequest) {
    this.assertVerified(identity);
    const profile = await this.repository.update({
      firebaseUid: identity.uid,
      ...(input.name === undefined ? {} : { name: input.name.trim() }),
      ...(input.avatarKey === undefined ? {} : { avatarKey: input.avatarKey }),
      ...(input.bio === undefined
        ? {}
        : { bio: input.bio === null ? null : input.bio.trim() || null }),
    });
    if (!profile) {
      throw new ApiHttpException(
        'VIEWING_PROFILE_NOT_FOUND',
        'Create your viewing profile to continue.',
        404,
      );
    }
    return profile;
  }

  private assertVerified(identity: FirebaseIdentity): void {
    if (!identity.emailVerified) {
      throw new ApiHttpException(
        'EMAIL_NOT_VERIFIED',
        'Verify your email before continuing.',
        403,
      );
    }
  }
}
