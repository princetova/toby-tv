export type CatalogueKind = 'MOVIE' | 'SERIES';

export interface CatalogueGenre {
  readonly name: string;
  readonly slug: string;
}

export interface CatalogueAvailability {
  readonly availableFrom: Date | null;
  readonly availableUntil: Date | null;
}

export interface CataloguePlayback {
  readonly provider: 'MUX';
  readonly playbackId: string;
  readonly streamUrl: string;
}

export function resolveCataloguePlayback(
  provider: 'MUX' | null,
  playbackId: string | null,
): CataloguePlayback | null {
  if (provider !== 'MUX' || !playbackId) return null;
  return {
    provider,
    playbackId,
    streamUrl: `https://stream.mux.com/${encodeURIComponent(playbackId)}.m3u8`,
  };
}

export interface CatalogueSummary extends CatalogueAvailability {
  readonly id: string;
  readonly kind: CatalogueKind;
  readonly title: string;
  readonly slug: string;
  readonly synopsis: string;
  readonly releaseYear: number;
  readonly maturityRating: string;
  readonly runtimeMinutes: number | null;
  readonly posterRef: string | null;
  readonly backdropRef: string | null;
  readonly playback: CataloguePlayback | null;
  readonly licenceName: string | null;
  readonly attributionText: string | null;
  readonly rightsSourceUrl: string | null;
  readonly genres: readonly CatalogueGenre[];
}

export interface CatalogueSeasonSummary extends CatalogueAvailability {
  readonly id: string;
  readonly seasonNumber: number;
  readonly title: string;
  readonly synopsis: string | null;
  readonly posterRef: string | null;
  readonly episodeCount: number;
}

export interface CatalogueEpisodeSummary extends CatalogueAvailability {
  readonly id: string;
  readonly seasonNumber: number;
  readonly episodeNumber: number;
  readonly title: string;
  readonly synopsis: string;
  readonly runtimeMinutes: number;
  readonly artworkRef: string | null;
  readonly isAvailable: true;
}

export interface CatalogueCursor {
  readonly releaseYear: number;
  readonly id: string;
}

export interface CatalogueBrowseInput {
  readonly kind?: CatalogueKind;
  readonly genre?: string;
  readonly limit: number;
  readonly after?: CatalogueCursor;
  readonly now: Date;
}

export interface CatalogueBrowseResult {
  readonly items: readonly CatalogueSummary[];
  readonly genres: readonly CatalogueGenre[];
  readonly hasMore: boolean;
}

export interface PublicationWindow {
  readonly publicationState: 'DRAFT' | 'PUBLISHED' | 'ARCHIVED';
  readonly availableFrom: Date | null;
  readonly availableUntil: Date | null;
}

export function isVisibleAt(
  value: PublicationWindow,
  now: Date,
): boolean {
  return (
    value.publicationState === 'PUBLISHED' &&
    (value.availableFrom === null || value.availableFrom <= now) &&
    (value.availableUntil === null || value.availableUntil > now)
  );
}
