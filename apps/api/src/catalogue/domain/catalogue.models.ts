export type CatalogueKind = 'MOVIE' | 'SERIES';

export interface CatalogueGenre {
  readonly name: string;
  readonly slug: string;
}

export interface CatalogueAvailability {
  readonly availableFrom: Date | null;
  readonly availableUntil: Date | null;
}

export function resolvePlaybackAvailability(
  provider: 'MUX' | null,
  protectedPlaybackId: string | null,
): boolean {
  return provider === 'MUX' && protectedPlaybackId !== null;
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
  readonly artworkExpiresAt?: Date | null;
  readonly posterArtworkExpiresAt: Date | null;
  readonly backdropArtworkExpiresAt: Date | null;
  readonly playbackAvailable: boolean;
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
  readonly artworkExpiresAt: Date | null;
  readonly isAvailable: true;
  readonly playbackAvailable?: boolean;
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

export interface ComingSoonTitle {
  readonly id: string;
  readonly kind: CatalogueKind;
  readonly title: string;
  readonly slug: string;
  readonly synopsis: string;
  readonly releaseAt: Date | null;
  readonly releaseMessage: string | null;
  readonly artworkRef: string | null;
  readonly artworkExpiresAt: Date | null;
  readonly reminded: boolean;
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
