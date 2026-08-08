import { describe, expect, it } from 'vitest';

import { requireDevelopmentCatalogueSeed } from '../src/catalogue/development/catalogue-seed.guard.js';

describe('development catalogue seed guard', () => {
  const databaseUrl = 'postgresql://local:local@localhost:5432/toby_catalogue';

  it('requires both the exact development target and explicit opt-in', () => {
    expect(
      requireDevelopmentCatalogueSeed({
        DATABASE_URL: databaseUrl,
        CATALOGUE_SEED_TARGET: 'development',
        ALLOW_DEVELOPMENT_CATALOGUE_SEED: 'true',
      }),
    ).toBe(databaseUrl);
  });

  it.each([
    {},
    { CATALOGUE_SEED_TARGET: 'development' },
    { ALLOW_DEVELOPMENT_CATALOGUE_SEED: 'true' },
    {
      CATALOGUE_SEED_TARGET: 'production',
      ALLOW_DEVELOPMENT_CATALOGUE_SEED: 'true',
    },
    {
      DATABASE_URL: 'https://example.invalid/database',
      CATALOGUE_SEED_TARGET: 'development',
      ALLOW_DEVELOPMENT_CATALOGUE_SEED: 'true',
    },
  ])('rejects unsafe or incomplete configuration %#', (environment) => {
    expect(() => requireDevelopmentCatalogueSeed(environment)).toThrow();
  });
});
