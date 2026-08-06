import { describe, expect, it } from 'vitest';

import {
  assertTestDatabaseResetAllowed,
  requiredTestDatabaseName,
} from './support/test-database-reset-guard.js';

const exactTestDatabaseUrl =
  'postgresql://toby:local-only@localhost:5432/toby_tv_auth_test?schema=public';

describe('integration-test database reset guard', () => {
  it('accepts only the dedicated database URL with explicit reset approval', () => {
    expect(
      assertTestDatabaseResetAllowed({
        databaseUrl: exactTestDatabaseUrl,
        allowReset: 'true',
      }),
    ).toBe(exactTestDatabaseUrl);
  });

  it('compares the database name after URL decoding', () => {
    const encodedUrl =
      'postgresql://toby:local-only@localhost:5432/%74oby_tv_auth_test';

    expect(
      assertTestDatabaseResetAllowed({
        databaseUrl: encodedUrl,
        allowReset: 'true',
      }),
    ).toBe(encodedUrl);
  });

  it.each([
    'contest_production',
    'test',
    'toby_tv_auth_test_backup',
    'toby_tv_auth_testing',
    'TOBY_TV_AUTH_TEST',
    'toby_tv_auth_test/',
  ])('rejects the database name %s', (databaseName) => {
    expect(() =>
      assertTestDatabaseResetAllowed({
        databaseUrl: `postgresql://localhost:5432/${databaseName}`,
        allowReset: 'true',
      }),
    ).toThrow(
      `TEST_DATABASE_URL database name must equal exactly "${requiredTestDatabaseName}" after URL decoding.`,
    );
  });

  it.each([undefined, '', 'false', 'TRUE', 'yes', '1', ' true '])(
    'rejects reset flag value %s',
    (allowReset) => {
      expect(() =>
        assertTestDatabaseResetAllowed({
          databaseUrl: exactTestDatabaseUrl,
          allowReset,
        }),
      ).toThrow(
        'ALLOW_TEST_DATABASE_RESET must equal exactly "true" before an integration-test database reset is permitted.',
      );
    },
  );

  it.each([
    'not-a-url',
    'https://localhost:5432/toby_tv_auth_test',
    'postgresql://localhost:5432/toby_tv_auth_test%ZZ',
  ])('rejects an invalid PostgreSQL test URL: %s', (databaseUrl) => {
    expect(() =>
      assertTestDatabaseResetAllowed({ databaseUrl, allowReset: 'true' }),
    ).toThrow();
  });
});
