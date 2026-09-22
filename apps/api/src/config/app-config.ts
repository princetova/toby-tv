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
    readonly webApiKey: string;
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
    readonly downloadTokenTtlSeconds: number;
    readonly artworkTokenTtlSeconds: number;
  };
  readonly artworkStorage: {
    readonly enabled: boolean;
    readonly endpoint: string;
    readonly region: string;
    readonly bucket: string;
    readonly accessKeyId: string;
    readonly secretAccessKey: string;
    readonly publicBaseUrl: string;
    readonly forcePathStyle: boolean;
    readonly uploadTokenTtlSeconds: number;
    readonly maxFileSizeBytes: number;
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
  const downloadTokenTtlSeconds = positiveInteger(
    config,
    'MUX_DOWNLOAD_TOKEN_TTL_SECONDS',
    7_200,
  );
  if (downloadTokenTtlSeconds > 86_400) {
    throw new Error('MUX_DOWNLOAD_TOKEN_TTL_SECONDS must not exceed 86400');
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
    21_600,
  );
  if (directUploadTimeoutSeconds > 604_800) {
    throw new Error('MUX_DIRECT_UPLOAD_TIMEOUT_SECONDS must not exceed 604800');
  }
  const webhookToleranceSeconds = positiveInteger(
    config,
    'MUX_WEBHOOK_TOLERANCE_SECONDS',
    300,
  );
  if (webhookToleranceSeconds > 600) {
    throw new Error('MUX_WEBHOOK_TOLERANCE_SECONDS must not exceed 600');
  }

  const storageValues = {
    endpoint: config.get<string>('ARTWORK_STORAGE_ENDPOINT')?.trim() ?? '',
    region: config.get<string>('ARTWORK_STORAGE_REGION')?.trim() ?? '',
    bucket: config.get<string>('ARTWORK_STORAGE_BUCKET')?.trim() ?? '',
    accessKeyId:
      config.get<string>('ARTWORK_STORAGE_ACCESS_KEY_ID')?.trim() ?? '',
    secretAccessKey:
      config.get<string>('ARTWORK_STORAGE_SECRET_ACCESS_KEY')?.trim() ?? '',
    publicBaseUrl:
      config.get<string>('ARTWORK_STORAGE_PUBLIC_BASE_URL')?.trim() ?? '',
  };
  const storageConfigured = Object.values(storageValues).some(Boolean);
  if (storageConfigured && Object.values(storageValues).some((value) => !value)) {
    throw new Error('Artwork storage configuration is incomplete');
  }
  if (
    storageConfigured &&
    (!URL.canParse(storageValues.endpoint) ||
      !URL.canParse(storageValues.publicBaseUrl) ||
      new URL(storageValues.publicBaseUrl).protocol !== 'https:')
  ) {
    throw new Error('Artwork storage URLs must be valid and publicly served over HTTPS');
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
      // Firebase client API keys identify the registered Web client; they are
      // not Admin credentials. Render may override this when the Web app is
      // re-registered without changing the public deletion-page contract.
      webApiKey:
        config.get<string>('FIREBASE_WEB_API_KEY')?.trim() ??
        'AIzaSyASUjzgXvILFyGPManMs6rf9o4Am1CbqJs',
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
      downloadTokenTtlSeconds,
      artworkTokenTtlSeconds,
    },
    artworkStorage: {
      enabled: storageConfigured,
      ...storageValues,
      forcePathStyle:
        (config.get<string>('ARTWORK_STORAGE_FORCE_PATH_STYLE') ?? 'true') ===
        'true',
      uploadTokenTtlSeconds: positiveInteger(
        config,
        'ARTWORK_UPLOAD_TOKEN_TTL_SECONDS',
        300,
      ),
      maxFileSizeBytes: positiveInteger(
        config,
        'ARTWORK_MAX_FILE_SIZE_BYTES',
        10 * 1024 * 1024,
      ),
    },
  };
}

@Injectable()
export class AppConfigService {
  constructor(@Inject(APP_CONFIG) readonly value: AppConfig) {}
}
