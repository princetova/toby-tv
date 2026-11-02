import type {
  CatalogueEpisodeSummary,
  CatalogueKind,
  CatalogueSummary,
} from '../../catalogue/domain/catalogue.models.js';

export interface DiscoveryCursor {
  readonly timestamp: Date;
  readonly id: string;
}

export interface SearchCursor {
  readonly title: string;
  readonly id: string;
}

export interface DiscoveryPage<T> {
  readonly items: readonly T[];
  readonly hasMore: boolean;
}

export interface MyListItem {
  readonly id: string;
  readonly addedAt: Date;
  readonly title: CatalogueSummary;
}

export interface ContinueWatchingItem {
  readonly id: string;
  readonly title: CatalogueSummary;
  readonly episode: CatalogueEpisodeSummary | null;
  readonly positionSeconds: number;
  readonly durationSeconds: number;
  readonly completed: boolean;
  readonly lastWatchedAt: Date;
}

export interface DiscoveryRail {
  readonly key:
    | 'my-list'
    | 'recently-added'
    | 'movies'
    | 'series'
    | 'animation';
  readonly title: string;
  readonly items: readonly CatalogueSummary[];
}

export interface HomeDiscovery {
  readonly featured: CatalogueSummary | null;
  readonly continueWatching: readonly ContinueWatchingItem[];
  readonly rails: readonly DiscoveryRail[];
}

/**
 * The deliberately narrow, viewer-safe source for Profile Entry artwork.
 * It is ordered by the catalogue publication event rather than by a Home rail
 * or client-side cache position.
 */
export interface ProfileEntryMovie extends CatalogueSummary {
  readonly publishedAt: Date;
}

export interface SearchInput {
  readonly query: string;
  readonly kind?: CatalogueKind;
  readonly genre?: string;
  readonly limit: number;
  readonly after?: SearchCursor;
  readonly now: Date;
}

export interface ListInput {
  readonly firebaseUid: string;
  readonly limit: number;
  readonly after?: DiscoveryCursor;
  readonly now: Date;
}

export interface AddMyListInput {
  readonly firebaseUid: string;
  readonly titleId: string;
  readonly now: Date;
}

export interface SaveProgressInput {
  readonly firebaseUid: string;
  readonly titleId: string;
  readonly episodeId: string | null;
  readonly positionSeconds: number;
  readonly durationSeconds: number;
  readonly completed: boolean;
  readonly watchedAt: Date;
}
