import { randomUUID } from 'node:crypto';

import { PrismaPg } from '@prisma/adapter-pg';
import { afterAll, beforeAll, describe, expect, it } from 'vitest';

import { lockConnectionPair } from '../src/chat-requests/connection-pair.js';
import { PrismaClient } from '../src/generated/prisma/client.js';

const testDatabaseUrl = process.env.TEST_DATABASE_URL;
const describeWithPostgres = testDatabaseUrl ? describe : describe.skip;

describeWithPostgres('Chat Request PostgreSQL advisory lock', () => {
  let prisma: PrismaClient;

  beforeAll(() => {
    prisma = new PrismaClient({
      adapter: new PrismaPg({ connectionString: testDatabaseUrl! }),
      transactionOptions: { maxWait: 15_000, timeout: 15_000 },
    });
  });

  afterAll(async () => {
    await prisma?.$disconnect();
  });

  it('acquires the pair lock without deserializing PostgreSQL void', async () => {
    await expect(
      prisma.$transaction((transaction) =>
        lockConnectionPair(transaction, randomUUID(), randomUUID()),
      ),
    ).resolves.toBeUndefined();
  });
});
