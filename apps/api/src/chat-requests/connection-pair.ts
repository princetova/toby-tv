import { Prisma } from '../generated/prisma/client.js';

export function connectionPair(a: string, b: string) {
  const [pairLow, pairHigh] = [a, b].sort();
  return { pairLow: pairLow!, pairHigh: pairHigh! };
}

export async function lockConnectionPair(
  transaction: Prisma.TransactionClient,
  a: string,
  b: string,
) {
  const { pairLow, pairHigh } = connectionPair(a, b);
  await transaction.$executeRaw(
    Prisma.sql`SELECT pg_advisory_xact_lock(hashtextextended(${`${pairLow}:${pairHigh}`}, 0))`,
  );
}
