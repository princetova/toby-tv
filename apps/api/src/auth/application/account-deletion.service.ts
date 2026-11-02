import { Inject, Injectable } from '@nestjs/common';

import { S3ArtworkStorage } from '../../admin/infrastructure/s3-artwork.storage.js';
import { ApiHttpException } from '../../common/http/api-http.exception.js';
import type { FirebaseIdentity } from '../domain/auth.models.js';
import {
  ACCOUNT_DELETION_REPOSITORY,
  FIREBASE_ACCOUNT_ADMIN,
  type AccountDeletionRepository,
  type FirebaseAccountAdmin,
} from '../domain/auth.ports.js';

@Injectable()
export class AccountDeletionService {
  constructor(
    @Inject(ACCOUNT_DELETION_REPOSITORY)
    private readonly repository: AccountDeletionRepository,
    @Inject(FIREBASE_ACCOUNT_ADMIN)
    private readonly firebase: FirebaseAccountAdmin,
    private readonly storage: S3ArtworkStorage,
  ) {}

  async delete(identity: FirebaseIdentity) {
    if (!identity.emailVerified) {
      throw new ApiHttpException(
        'EMAIL_NOT_VERIFIED',
        'Verify your email before deleting your account.',
        403,
      );
    }

    const snapshot = await this.repository.prepare(identity.uid);
    const avatarKey = this.storage.storageKeyFromPublicReference(
      snapshot.avatarReference,
    );
    await this.storage.deleteOwnedObjects([
      ...snapshot.storageKeys,
      ...(avatarKey ? [avatarKey] : []),
    ]);
    await this.repository.removePreparedData(snapshot);
    if (snapshot.userId) {
      await this.repository.finalize(snapshot.userId, identity.uid);
    }
    try {
      await this.firebase.deleteUser(identity.uid);
    } catch {
      throw new ApiHttpException(
        'ACCOUNT_DELETION_RETRY_REQUIRED',
        'Account deletion could not be completed. Try again.',
        503,
      );
    }
    return { deleted: true };
  }
}
