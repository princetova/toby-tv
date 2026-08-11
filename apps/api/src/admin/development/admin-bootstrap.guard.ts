export interface AdminBootstrapEnvironment {
  readonly NODE_ENV?: string;
  readonly DATABASE_URL?: string;
  readonly ADMIN_BOOTSTRAP_TARGET?: string;
  readonly ALLOW_DEVELOPMENT_ADMIN_BOOTSTRAP?: string;
  readonly ADMIN_BOOTSTRAP_FIREBASE_UID?: string;
  readonly ALLOW_TEST_DATABASE_RESET?: string;
}

export interface AdminBootstrapInput {
  readonly databaseUrl: string;
  readonly firebaseUid: string;
}

export function requireDevelopmentAdminBootstrap(
  environment: AdminBootstrapEnvironment,
): AdminBootstrapInput {
  const databaseUrl = environment.DATABASE_URL?.trim();
  const firebaseUid = environment.ADMIN_BOOTSTRAP_FIREBASE_UID?.trim();
  if (
    environment.NODE_ENV !== 'development' ||
    environment.ADMIN_BOOTSTRAP_TARGET !== 'development' ||
    environment.ALLOW_DEVELOPMENT_ADMIN_BOOTSTRAP !== 'true' ||
    environment.ALLOW_TEST_DATABASE_RESET !== 'false' ||
    !databaseUrl ||
    !firebaseUid ||
    /placeholder|replace|your[-_ ]/i.test(databaseUrl) ||
    /placeholder|replace|your[-_ ]/i.test(firebaseUid)
  ) {
    throw new Error('Development administrator bootstrap is not authorized.');
  }
  const parsed = new URL(databaseUrl);
  if (!['postgres:', 'postgresql:'].includes(parsed.protocol)) {
    throw new Error('Development administrator bootstrap requires PostgreSQL.');
  }
  return { databaseUrl, firebaseUid };
}
