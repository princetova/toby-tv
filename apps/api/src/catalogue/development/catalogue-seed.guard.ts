export interface CatalogueSeedEnvironment {
  readonly DATABASE_URL?: string;
  readonly CATALOGUE_SEED_TARGET?: string;
  readonly ALLOW_DEVELOPMENT_CATALOGUE_SEED?: string;
}

export function requireDevelopmentCatalogueSeed(
  environment: CatalogueSeedEnvironment,
): string {
  if (environment.ALLOW_DEVELOPMENT_CATALOGUE_SEED !== 'true') {
    throw new Error('CATALOGUE_SEED_NOT_ALLOWED');
  }
  if (environment.CATALOGUE_SEED_TARGET !== 'development') {
    throw new Error('CATALOGUE_SEED_TARGET_NOT_CONFIRMED');
  }
  const value = environment.DATABASE_URL;
  if (!value) throw new Error('CATALOGUE_SEED_DATABASE_MISSING');
  try {
    const url = new URL(value);
    if (!['postgres:', 'postgresql:'].includes(url.protocol)) {
      throw new Error('INVALID_PROTOCOL');
    }
  } catch {
    throw new Error('CATALOGUE_SEED_DATABASE_INVALID');
  }
  return value;
}
