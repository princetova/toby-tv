import { Inject, Injectable } from '@nestjs/common';
import { ConfigService } from '@nestjs/config';

export const APP_CONFIG = Symbol('APP_CONFIG');

export interface AppConfig {
  readonly environment: 'development' | 'test' | 'production';
  readonly port: number;
  readonly corsOrigins: readonly string[];
  readonly databaseUrl: string;
  readonly auth: {
    readonly accessTokenSecret: string;
    readonly accessTokenTtlSeconds: number;
    readonly refreshTokenTtlDays: number;
    readonly verificationCodeTtlMinutes: number;
    readonly verificationCodePepper: string;
    readonly issuer: string;
    readonly audience: string;
    readonly termsVersion: string;
  };
  readonly email: {
    readonly provider: 'console';
    readonly fromAddress: string;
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

  const accessTokenSecret = required(config, 'AUTH_ACCESS_TOKEN_SECRET');
  const verificationCodePepper = required(
    config,
    'AUTH_VERIFICATION_CODE_PEPPER',
  );
  if (Buffer.byteLength(accessTokenSecret) < 32) {
    throw new Error('AUTH_ACCESS_TOKEN_SECRET must contain at least 32 bytes');
  }
  if (Buffer.byteLength(verificationCodePepper) < 32) {
    throw new Error(
      'AUTH_VERIFICATION_CODE_PEPPER must contain at least 32 bytes',
    );
  }

  const emailProvider = config.get<string>('EMAIL_PROVIDER') ?? 'console';
  if (emailProvider !== 'console') {
    throw new Error('Only the development console email provider is available');
  }
  if (environment === 'production' && emailProvider === 'console') {
    throw new Error('The console email provider cannot run in production');
  }

  return {
    environment: environment as AppConfig['environment'],
    port: positiveInteger(config, 'PORT', 3000),
    corsOrigins: (config.get<string>('APP_CORS_ORIGINS') ?? '')
      .split(',')
      .map((origin) => origin.trim())
      .filter(Boolean),
    databaseUrl: required(config, 'DATABASE_URL'),
    auth: {
      accessTokenSecret,
      accessTokenTtlSeconds: positiveInteger(
        config,
        'AUTH_ACCESS_TOKEN_TTL_SECONDS',
        900,
      ),
      refreshTokenTtlDays: positiveInteger(
        config,
        'AUTH_REFRESH_TOKEN_TTL_DAYS',
        30,
      ),
      verificationCodeTtlMinutes: positiveInteger(
        config,
        'AUTH_VERIFICATION_CODE_TTL_MINUTES',
        15,
      ),
      verificationCodePepper,
      issuer: config.get<string>('AUTH_ISSUER') ?? 'toby-tv-api',
      audience: config.get<string>('AUTH_AUDIENCE') ?? 'toby-tv-mobile',
      termsVersion: required(config, 'AUTH_TERMS_VERSION'),
    },
    email: {
      provider: emailProvider,
      fromAddress: required(config, 'EMAIL_FROM_ADDRESS'),
    },
  };
}

@Injectable()
export class AppConfigService {
  constructor(@Inject(APP_CONFIG) readonly value: AppConfig) {}
}
