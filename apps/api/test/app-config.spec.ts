import { ConfigService } from '@nestjs/config';
import { describe, expect, it } from 'vitest';

import { createAppConfig } from '../src/config/app-config.js';

describe('Mux token TTL configuration', () => {
  it('keeps playback short and defaults downloads to two hours', () => {
    const config = createAppConfig(configService());

    expect(config.mux.playbackTokenTtlSeconds).toBe(300);
    expect(config.mux.downloadTokenTtlSeconds).toBe(7_200);
  });

  it('accepts an independent bounded download TTL', () => {
    const config = createAppConfig(
      configService({ MUX_DOWNLOAD_TOKEN_TTL_SECONDS: '10800' }),
    );

    expect(config.mux.playbackTokenTtlSeconds).toBe(300);
    expect(config.mux.downloadTokenTtlSeconds).toBe(10_800);
  });

  it('rejects an excessive download TTL', () => {
    expect(() =>
      createAppConfig(
        configService({ MUX_DOWNLOAD_TOKEN_TTL_SECONDS: '86401' }),
      ),
    ).toThrow('MUX_DOWNLOAD_TOKEN_TTL_SECONDS must not exceed 86400');
  });
});

function configService(overrides: Record<string, string> = {}): ConfigService {
  const values: Record<string, string> = {
    APP_ENV: 'test',
    DATABASE_URL: 'postgresql://unit:unit@localhost:5432/unit',
    FIREBASE_PROJECT_ID: 'unit-project',
    AUTH_TERMS_VERSION: 'unit-terms',
    MUX_TOKEN_ID: 'unit-token-id',
    MUX_TOKEN_SECRET: 'unit-token-secret',
    MUX_WEBHOOK_SIGNING_SECRET: 'unit-webhook-secret',
    MUX_DIRECT_UPLOAD_CORS_ORIGIN: 'http://localhost:5000',
    MUX_SIGNING_KEY_ID: 'unit-key-id',
    MUX_SIGNING_PRIVATE_KEY_BASE64: 'unit-private-key',
    ...overrides,
  };
  return { get: (name: string) => values[name] } as ConfigService;
}
