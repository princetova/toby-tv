export interface AdminBootstrapEnvironment {
  readonly NODE_ENV?: string;
  readonly DATABASE_URL?: string;
  readonly DIRECT_URL?: string;
  readonly ADMIN_BOOTSTRAP_TARGET?: string;
  readonly ALLOW_DEVELOPMENT_ADMIN_BOOTSTRAP?: string;
  readonly ADMIN_BOOTSTRAP_FIREBASE_UID?: string;
  readonly ALLOW_TEST_DATABASE_RESET?: string;
}

export interface AdminBootstrapInput {
  readonly directDatabaseUrl: string;
  readonly firebaseUid: string;
}

export function requireDevelopmentAdminBootstrap(
  environment: AdminBootstrapEnvironment,
): AdminBootstrapInput {
  const directDatabaseUrl = environment.DIRECT_URL?.trim();
  const firebaseUid = environment.ADMIN_BOOTSTRAP_FIREBASE_UID?.trim();
  if (
    environment.NODE_ENV !== 'development' ||
    environment.ADMIN_BOOTSTRAP_TARGET !== 'development' ||
    environment.ALLOW_DEVELOPMENT_ADMIN_BOOTSTRAP !== 'true' ||
    environment.ALLOW_TEST_DATABASE_RESET !== 'false' ||
    !directDatabaseUrl ||
    !firebaseUid ||
    /placeholder|replace|your[-_ ]/i.test(directDatabaseUrl) ||
    /placeholder|replace|your[-_ ]/i.test(firebaseUid)
  ) {
    throw new Error('Development administrator bootstrap is not authorized.');
  }
  let parsed: URL;
  try {
    parsed = new URL(directDatabaseUrl);
  } catch {
    throw new Error(
      'Development administrator bootstrap requires a valid dedicated PostgreSQL connection.',
    );
  }
  const poolMode = parsed.searchParams.get('pool_mode')?.toLowerCase();
  const pgbouncer = parsed.searchParams.get('pgbouncer')?.toLowerCase();
  if (
    !['postgres:', 'postgresql:'].includes(parsed.protocol) ||
    !parsed.hostname ||
    parsed.port === '6543' ||
    poolMode === 'transaction' ||
    pgbouncer === 'true'
  ) {
    throw new Error(
      'Development administrator bootstrap requires a dedicated PostgreSQL session or direct connection.',
    );
  }
  return { directDatabaseUrl, firebaseUid };
}
