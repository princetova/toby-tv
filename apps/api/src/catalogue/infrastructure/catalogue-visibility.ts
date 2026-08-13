import type { Prisma } from '../../generated/prisma/client.js';

export function approvedRightsWindow(
  now: Date,
): Prisma.RightsEvidenceWhereInput {
  return {
    reviewStatus: 'APPROVED',
    validFrom: { lte: now },
    OR: [{ validUntil: null }, { validUntil: { gt: now } }],
  };
}

export function viewerTitleVisibility(
  now: Date,
): Prisma.CatalogueTitleWhereInput {
  return {
    publicationState: 'PUBLISHED',
    AND: [
      { OR: [{ availableFrom: null }, { availableFrom: { lte: now } }] },
      { OR: [{ availableUntil: null }, { availableUntil: { gt: now } }] },
    ],
    rightsEvidence: { some: approvedRightsWindow(now) },
  };
}
