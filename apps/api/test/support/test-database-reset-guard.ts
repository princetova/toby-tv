export const requiredTestDatabaseName = 'toby_tv_auth_test';

export function assertTestDatabaseResetAllowed(input: {
  databaseUrl: string;
  allowReset: string | undefined;
}): string {
  if (input.allowReset !== 'true') {
    throw new Error(
      'ALLOW_TEST_DATABASE_RESET must equal exactly "true" before an integration-test database reset is permitted.',
    );
  }

  let parsed: URL;
  try {
    parsed = new URL(input.databaseUrl);
  } catch {
    throw new Error('TEST_DATABASE_URL must be a valid PostgreSQL URL.');
  }

  if (parsed.protocol !== 'postgresql:' && parsed.protocol !== 'postgres:') {
    throw new Error('TEST_DATABASE_URL must use the PostgreSQL URL scheme.');
  }

  let decodedPathname: string;
  try {
    decodedPathname = decodeURIComponent(parsed.pathname);
  } catch {
    throw new Error(
      `TEST_DATABASE_URL database name must decode to exactly "${requiredTestDatabaseName}".`,
    );
  }

  if (decodedPathname !== `/${requiredTestDatabaseName}`) {
    throw new Error(
      `TEST_DATABASE_URL database name must equal exactly "${requiredTestDatabaseName}" after URL decoding.`,
    );
  }

  return input.databaseUrl;
}
