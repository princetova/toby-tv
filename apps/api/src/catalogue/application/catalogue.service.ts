import { Inject, Injectable } from '@nestjs/common';

import type { FirebaseIdentity } from '../../auth/domain/auth.models.js';
import { ApiHttpException } from '../../common/http/api-http.exception.js';
import type {
  CatalogueCursor,
  CatalogueKind,
  CatalogueSummary,
} from '../domain/catalogue.models.js';
import {
  CATALOGUE_REPOSITORY,
  type CatalogueRepository,
} from '../domain/catalogue.ports.js';

export interface BrowseCatalogueRequest {
  readonly type?: 'movie' | 'series';
  readonly genre?: string;
  readonly limit: number;
  readonly cursor?: string;
}

const uuidPattern =
  /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;

@Injectable()
export class CatalogueService {
  constructor(
    @Inject(CATALOGUE_REPOSITORY)
    private readonly repository: CatalogueRepository,
  ) {}

  async browse(identity: FirebaseIdentity, input: BrowseCatalogueRequest) {
    this.assertVerified(identity);
    const result = await this.repository.browse({
      ...(input.type ? { kind: input.type.toUpperCase() as CatalogueKind } : {}),
      ...(input.genre ? { genre: input.genre.toLowerCase() } : {}),
      limit: input.limit,
      ...(input.cursor ? { after: this.decodeCursor(input.cursor) } : {}),
      now: new Date(),
    });
    const last = result.items.at(-1);
    return {
      items: result.items,
      genres: result.genres,
      nextCursor:
        result.hasMore && last ? this.encodeCursor(this.cursorFor(last)) : null,
    };
  }

  async comingSoon(identity: FirebaseIdentity) {
    this.assertVerified(identity);
    return {
      items: await this.repository.comingSoon(identity.uid, new Date()),
    };
  }

  async setComingSoonReminder(
    identity: FirebaseIdentity,
    titleId: string,
    enabled: boolean,
  ) {
    this.assertVerified(identity);
    const saved = await this.repository.setComingSoonReminder(
      identity.uid,
      titleId,
      enabled,
    );
    if (!saved) {
      throw new ApiHttpException(
        'COMING_SOON_NOT_AVAILABLE',
        'This upcoming title is not available.',
        404,
      );
    }
    return { reminded: enabled };
  }

  async movie(identity: FirebaseIdentity, slug: string) {
    this.assertVerified(identity);
    const movie = await this.repository.findMovie(slug, new Date());
    if (!movie) {
      throw new ApiHttpException(
        'MOVIE_NOT_FOUND',
        'This movie is not available.',
        404,
      );
    }
    return movie;
  }

  async series(identity: FirebaseIdentity, slug: string) {
    this.assertVerified(identity);
    const series = await this.repository.findSeries(slug, new Date());
    if (!series) {
      throw new ApiHttpException(
        'SERIES_NOT_FOUND',
        'This series is not available.',
        404,
      );
    }
    return series;
  }

  async seasons(identity: FirebaseIdentity, slug: string) {
    this.assertVerified(identity);
    const seasons = await this.repository.findSeasons(slug, new Date());
    if (!seasons) {
      throw new ApiHttpException(
        'SERIES_NOT_FOUND',
        'This series is not available.',
        404,
      );
    }
    return { items: seasons };
  }

  async episodes(
    identity: FirebaseIdentity,
    slug: string,
    seasonNumber: number,
  ) {
    this.assertVerified(identity);
    const episodes = await this.repository.findEpisodes(
      slug,
      seasonNumber,
      new Date(),
    );
    if (!episodes) {
      throw new ApiHttpException(
        'SEASON_NOT_FOUND',
        'This season is not available.',
        404,
      );
    }
    return { items: episodes };
  }

  async episode(
    identity: FirebaseIdentity,
    slug: string,
    seasonNumber: number,
    episodeNumber: number,
  ) {
    this.assertVerified(identity);
    const episode = await this.repository.findEpisode(
      slug,
      seasonNumber,
      episodeNumber,
      new Date(),
    );
    if (!episode) {
      throw new ApiHttpException(
        'EPISODE_NOT_FOUND',
        'This episode is not available.',
        404,
      );
    }
    return episode;
  }

  private assertVerified(identity: FirebaseIdentity): void {
    if (!identity.emailVerified) {
      throw new ApiHttpException(
        'EMAIL_NOT_VERIFIED',
        'Verify your email before continuing.',
        403,
      );
    }
  }

  private cursorFor(item: CatalogueSummary): CatalogueCursor {
    return { releaseYear: item.releaseYear, id: item.id };
  }

  private encodeCursor(cursor: CatalogueCursor): string {
    return Buffer.from(JSON.stringify(cursor), 'utf8').toString('base64url');
  }

  private decodeCursor(value: string): CatalogueCursor {
    try {
      const decoded = JSON.parse(
        Buffer.from(value, 'base64url').toString('utf8'),
      ) as Partial<CatalogueCursor>;
      if (
        !Number.isInteger(decoded.releaseYear) ||
        decoded.releaseYear! < 1888 ||
        decoded.releaseYear! > 2200 ||
        typeof decoded.id !== 'string' ||
        !uuidPattern.test(decoded.id)
      ) {
        throw new Error('INVALID_CURSOR');
      }
      return { releaseYear: decoded.releaseYear!, id: decoded.id };
    } catch {
      throw new ApiHttpException(
        'INVALID_CATALOGUE_CURSOR',
        'The catalogue page cursor is invalid.',
        400,
      );
    }
  }
}
