import { Prisma } from '../generated/prisma/client.js';

import { connectionPair } from '../chat-requests/connection-pair.js';

export async function canProfilesMessageInTransaction(
  transaction: Prisma.TransactionClient,
  profileA: string,
  profileB: string,
) {
  const { pairLow, pairHigh } = connectionPair(profileA, profileB);
  const connections = await transaction.$queryRaw<{ id: string }[]>(
    Prisma.sql`
      SELECT "id"
      FROM "chat_requests"
      WHERE "pair_low" = ${pairLow}
        AND "pair_high" = ${pairHigh}
        AND "status" = 'ACCEPTED'::"ChatRequestStatus"
      FOR SHARE
    `,
  );
  if (connections.length !== 1) return false;

  const blocks = await transaction.profileBlock.count({
    where: {
      OR: [
        { blockerProfileId: profileA, blockedProfileId: profileB },
        { blockerProfileId: profileB, blockedProfileId: profileA },
      ],
    },
  });
  return blocks === 0;
}
