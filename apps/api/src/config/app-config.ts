import { Inject, Injectable } from '@nestjs/common';
import { ConfigService } from '@nestjs/config';

export const APP_CONFIG = Symbol('APP_CONFIG');

export interface AppConfig {
  readonly environment: 'development' | 'test' | 'production';
  readonly port: number;
  readonly corsOrigins: readonly string[];
  readonly databaseUrl: string;
  readonly firebase: {
    readonly projectId: string;
  };
  readonly auth: {
    readonly termsVersion: string;
  };
}

function required(config: ConfigService, name: string): string {
  const value = config.get<string>(name)?.trim();
  if (!value) {
    throw new Error(`Missing required environment variable: ${name}`);
  }
  return value;
}

function positiveInteger(
  config: ConfigService,
  name: string,
  fallback: number,
): number {
  const value = Number(config.get<string>(name) ?? fallback);
  if (!Number.isSafeInteger(value) || value <= 0) {
    throw new Error(`${name} must be a positive integer`);
  }
  return value;
}

export function createAppConfig(config: ConfigService): AppConfig {
  const environment = config.get<string>('APP_ENV') ?? 'development';
  if (!['development', 'test', 'production'].includes(environment)) {
    throw new Error('APP_ENV must be development, test, or production');
  }

  return {
    environment: environment as AppConfig['environment'],
    port: positiveInteger(config, 'PORT', 3000),
    corsOrigins: (config.get<string>('APP_CORS_ORIGINS') ?? '')
      .split(',')
      .map((origin) => origin.trim())
      .filter(Boolean),
    databaseUrl: required(config, 'DATABASE_URL'),
    firebase: {
      projectId: required(config, 'FIREBASE_PROJECT_ID'),
    },
    auth: {
      termsVersion: required(config, 'AUTH_TERMS_VERSION'),
    },
  };
}

@Injectable()
export class AppConfigService {
  constructor(@Inject(APP_CONFIG) readonly value: AppConfig) {}
}
