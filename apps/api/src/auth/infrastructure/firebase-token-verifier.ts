import { Inject, Injectable } from '@nestjs/common';
import { getAuth, type Auth, type FirebaseAuthError } from 'firebase-admin/auth';

import { APP_CONFIG, type AppConfig } from '../../config/app-config.js';
import type { FirebaseIdentity } from '../domain/auth.models.js';
import type { FirebaseTokenVerifier } from '../domain/auth.ports.js';
import type { FirebaseAccountAdmin } from '../domain/auth.ports.js';
import { firebaseAdminApp } from './firebase-admin-app.js';

@Injectable()
export class FirebaseAdminTokenVerifier
  implements FirebaseTokenVerifier, FirebaseAccountAdmin
{
  private readonly auth: Auth;

  constructor(@Inject(APP_CONFIG) config: AppConfig) {
    this.auth = getAuth(firebaseAdminApp(config));
  }

  async verifyIdToken(token: string): Promise<FirebaseIdentity> {
    const decoded = await this.auth.verifyIdToken(token, true);
    if (!decoded.email) {
      throw new Error('Firebase token does not contain an email');
    }
    return {
      uid: decoded.uid,
      email: decoded.email,
      emailVerified: decoded.email_verified === true,
    };
  }

  async deleteUser(firebaseUid: string): Promise<void> {
    try {
      await this.auth.deleteUser(firebaseUid);
    } catch (error) {
      if ((error as FirebaseAuthError | undefined)?.code === 'auth/user-not-found') {
        return;
      }
      throw error;
    }
  }
}
