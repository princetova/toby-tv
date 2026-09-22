import { randomUUID } from 'node:crypto';

import { afterAll, beforeAll, beforeEach, describe, expect, it } from 'vitest';

import type { AppConfig } from '../src/config/app-config.js';
import { PrismaAuthRepository } from '../src/auth/infrastructure/prisma-auth.repository.js';
import { PrismaService } from '../src/prisma/prisma.service.js';
import { assertTestDatabaseResetAllowed } from './support/test-database-reset-guard.js';

const testDatabaseUrl = process.env.TEST_DATABASE_URL;
const approvedTestDatabaseUrl = testDatabaseUrl
  ? assertTestDatabaseResetAllowed({
      databaseUrl: testDatabaseUrl,
      allowReset: process.env.ALLOW_TEST_DATABASE_RESET,
    })
  : undefined;
const describeWithPostgres = approvedTestDatabaseUrl ? describe : describe.skip;

function testConfig(databaseUrl: string): AppConfig {
  return {
    environment: 'test',
    port: 3000,
    corsOrigins: [],
    databaseUrl,
    firebase: {
      projectId: 'toby-tv-development',
      webApiKey: 'firebase-web-client-key',
    },
    auth: { termsVersion: '2026-08-06' },
  mux: {
      tokenId: 'test-token-id',
      tokenSecret: 'test-token-secret',
      webhookSigningSecret: 'test-webhook-secret',
      directUploadCorsOrigin: 'http://localhost:5000',
      directUploadTimeoutSeconds: 900,
      webhookToleranceSeconds: 300,
      signingKeyId: 'test-signing-key',
      signingPrivateKeyBase64: 'test-private-key',
      playbackTokenTtlSeconds: 300,
      downloadTokenTtlSeconds: 7_200,
      artworkTokenTtlSeconds: 300,
  },
  artworkStorage: {
    enabled: false,
    endpoint: '',
    region: '',
    bucket: '',
    accessKeyId: '',
    secretAccessKey: '',
    publicBaseUrl: '',
    forcePathStyle: true,
    uploadTokenTtlSeconds: 300,
    maxFileSizeBytes: 10 * 1024 * 1024,
  },
};
}

describeWithPostgres('PrismaAuthRepository Firebase profile synchronization', () => {
  let prisma: PrismaService;
  let repository: PrismaAuthRepository;

  beforeAll(() => {
    prisma = new PrismaService(testConfig(approvedTestDatabaseUrl!));
    repository = new PrismaAuthRepository(prisma);
  });

  beforeEach(async () => {
    await prisma.user.deleteMany();
  });

  afterAll(async () => {
    await prisma?.$disconnect();
  });

  it('creates and activates a Firebase-linked profile', async () => {
    const firebaseUid = randomUUID();
    const email = `${randomUUID()}@example.com`;
    const pending = await repository.syncProfile({
      firebaseUid,
      email,
      emailVerified: false,
      displayName: 'Toby Viewer',
      marketingOptIn: true,
      termsVersion: '2026-08-06',
      termsAcceptedAt: new Date(),
    });
    expect(pending).toMatchObject({ firebaseUid, status: 'PENDING_VERIFICATION' });

    const active = await repository.refreshFirebaseIdentity({
      uid: firebaseUid,
      email,
      emailVerified: true,
    });
    expect(active).toMatchObject({ firebaseUid, status: 'ACTIVE' });
  });
});
