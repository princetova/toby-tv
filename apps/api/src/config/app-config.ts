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
  readonly mux: {
    readonly tokenId: string;
    readonly tokenSecret: string;
    readonly webhookSigningSecret: string;
    readonly directUploadCorsOrigin: string;
    readonly directUploadTimeoutSeconds: number;
    readonly webhookToleranceSeconds: number;
    readonly signingKeyId: string;
    readonly signingPrivateKeyBase64: string;
    readonly playbackTokenTtlSeconds: number;
    readonly artworkTokenTtlSeconds: number;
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

  const playbackTokenTtlSeconds = positiveInteger(
    config,
    'MUX_PLAYBACK_TOKEN_TTL_SECONDS',
    300,
  );
  if (playbackTokenTtlSeconds > 600) {
    throw new Error('MUX_PLAYBACK_TOKEN_TTL_SECONDS must not exceed 600');
  }
  const artworkTokenTtlSeconds = positiveInteger(
    config,
    'MUX_ARTWORK_TOKEN_TTL_SECONDS',
    300,
  );
  if (artworkTokenTtlSeconds > 600) {
    throw new Error('MUX_ARTWORK_TOKEN_TTL_SECONDS must not exceed 600');
  }

  const directUploadTimeoutSeconds = positiveInteger(
    config,
    'MUX_DIRECT_UPLOAD_TIMEOUT_SECONDS',
    900,
  );
  if (directUploadTimeoutSeconds > 3600) {
    throw new Error('MUX_DIRECT_UPLOAD_TIMEOUT_SECONDS must not exceed 3600');
  }
  const webhookToleranceSeconds = positiveInteger(
    config,
    'MUX_WEBHOOK_TOLERANCE_SECONDS',
    300,
  );
  if (webhookToleranceSeconds > 600) {
    throw new Error('MUX_WEBHOOK_TOLERANCE_SECONDS must not exceed 600');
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
    mux: {
      tokenId: required(config, 'MUX_TOKEN_ID'),
      tokenSecret: required(config, 'MUX_TOKEN_SECRET'),
      webhookSigningSecret: required(config, 'MUX_WEBHOOK_SIGNING_SECRET'),
      directUploadCorsOrigin: required(config, 'MUX_DIRECT_UPLOAD_CORS_ORIGIN'),
      directUploadTimeoutSeconds,
      webhookToleranceSeconds,
      signingKeyId: required(config, 'MUX_SIGNING_KEY_ID'),
      signingPrivateKeyBase64: required(
        config,
        'MUX_SIGNING_PRIVATE_KEY_BASE64',
      ),
      playbackTokenTtlSeconds,
      artworkTokenTtlSeconds,
    },
  };
}

@Injectable()
export class AppConfigService {
  constructor(@Inject(APP_CONFIG) readonly value: AppConfig) {}
}
