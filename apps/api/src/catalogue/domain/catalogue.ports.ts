import type {
  CatalogueBrowseInput,
  CatalogueBrowseResult,
  CatalogueEpisodeSummary,
  CatalogueSeasonSummary,
  CatalogueSummary,
} from './catalogue.models.js';

export const CATALOGUE_REPOSITORY = Symbol('CATALOGUE_REPOSITORY');

export interface CatalogueRepository {
  browse(input: CatalogueBrowseInput): Promise<CatalogueBrowseResult>;
  findMovie(slug: string, now: Date): Promise<CatalogueSummary | null>;
  findSeries(slug: string, now: Date): Promise<CatalogueSummary | null>;
  findSeasons(
    seriesSlug: string,
    now: Date,
  ): Promise<readonly CatalogueSeasonSummary[] | null>;
  findEpisodes(
    seriesSlug: string,
    seasonNumber: number,
    now: Date,
  ): Promise<readonly CatalogueEpisodeSummary[] | null>;
  findEpisode(
    seriesSlug: string,
    seasonNumber: number,
    episodeNumber: number,
    now: Date,
  ): Promise<CatalogueEpisodeSummary | null>;
}
