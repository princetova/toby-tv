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

/**
 * The viewer-facing episode gate shared by playback and other episode-bound
 * features. A caller may additionally bind the episode to its known series.
 */
export function viewerEpisodeVisibility(
  now: Date,
  seriesId?: string,
): Prisma.CatalogueEpisodeWhereInput {
  const availableNow = [
    { OR: [{ availableFrom: null }, { availableFrom: { lte: now } }] },
    { OR: [{ availableUntil: null }, { availableUntil: { gt: now } }] },
  ];
  return {
    publicationState: 'PUBLISHED',
    AND: availableNow,
    season: {
      publicationState: 'PUBLISHED',
      AND: availableNow,
      ...(seriesId ? { seriesId } : {}),
      series: {
        kind: 'SERIES',
        AND: [viewerTitleVisibility(now)],
      },
    },
  };
}
