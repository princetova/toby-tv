import { Inject, Injectable } from '@nestjs/common';

import type { FirebaseIdentity } from '../../auth/domain/auth.models.js';
import { ApiHttpException } from '../../common/http/api-http.exception.js';
import type { CatalogueKind } from '../../catalogue/domain/catalogue.models.js';
import type {
  ContinueWatchingItem,
  DiscoveryCursor,
  MyListItem,
  SearchCursor,
} from '../domain/discovery.models.js';
import {
  DISCOVERY_REPOSITORY,
  type DiscoveryRepository,
} from '../domain/discovery.ports.js';

export interface SearchRequest {
  readonly query: string;
  readonly type?: 'movie' | 'series';
  readonly genre?: string;
  readonly limit: number;
  readonly cursor?: string;
}

export interface PageRequest {
  readonly limit: number;
  readonly cursor?: string;
}

export interface RecordProgressRequest {
  readonly episodeId?: string;
  readonly positionSeconds: number;
  readonly durationSeconds: number;
}

const uuidPattern =
  /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;

@Injectable()
export class DiscoveryService {
  constructor(
    @Inject(DISCOVERY_REPOSITORY)
    private readonly repository: DiscoveryRepository,
  ) {}

  async home(identity: FirebaseIdentity) {
    this.assertVerified(identity);
    return this.repository.home(identity.uid, new Date());
  }

  async profileEntryMovies(identity: FirebaseIdentity) {
    this.assertVerified(identity);
    return { items: await this.repository.profileEntryMovies(new Date()) };
  }

  async search(identity: FirebaseIdentity, input: SearchRequest) {
    this.assertVerified(identity);
    const result = await this.repository.search({
      query: input.query,
      ...(input.type ? { kind: input.type.toUpperCase() as CatalogueKind } : {}),
      ...(input.genre ? { genre: input.genre } : {}),
      limit: input.limit,
      ...(input.cursor
        ? { after: this.decodeSearchCursor(input.cursor) }
        : {}),
      now: new Date(),
    });
    const last = result.items.at(-1);
    return {
      items: result.items,
      nextCursor:
        result.hasMore && last
          ? this.encode({ title: last.title, id: last.id })
          : null,
    };
  }

  async myList(identity: FirebaseIdentity, input: PageRequest) {
    this.assertVerified(identity);
    const result = await this.repository.listMyList({
      firebaseUid: identity.uid,
      limit: input.limit,
      ...(input.cursor
        ? { after: this.decodeDateCursor(input.cursor) }
        : {}),
      now: new Date(),
    });
    return this.pageResult(result.items, result.hasMore, (item) => ({
      timestamp: item.addedAt,
      id: item.id,
    }));
  }

  async addMyList(identity: FirebaseIdentity, titleId: string) {
    this.assertVerified(identity);
    const item = await this.repository.addMyList({
      firebaseUid: identity.uid,
      titleId,
      now: new Date(),
    });
    if (!item) this.contentUnavailable();
    return item;
  }

  async removeMyList(identity: FirebaseIdentity, titleId: string) {
    this.assertVerified(identity);
    await this.repository.removeMyList(identity.uid, titleId);
    return { removed: true };
  }

  async myListStatus(identity: FirebaseIdentity, titleId: string) {
    this.assertVerified(identity);
    return {
      isInMyList: await this.repository.isInMyList(
        identity.uid,
        titleId,
        new Date(),
      ),
    };
  }

  async continueWatching(identity: FirebaseIdentity, input: PageRequest) {
    this.assertVerified(identity);
    const result = await this.repository.listContinueWatching({
      firebaseUid: identity.uid,
      limit: input.limit,
      ...(input.cursor
        ? { after: this.decodeDateCursor(input.cursor) }
        : {}),
      now: new Date(),
    });
    return this.pageResult(result.items, result.hasMore, (item) => ({
      timestamp: item.lastWatchedAt,
      id: item.id,
    }));
  }

  async progress(
    identity: FirebaseIdentity,
    titleId: string,
    episodeId?: string,
  ) {
    this.assertVerified(identity);
    return {
      item: await this.repository.findProgress(
        identity.uid,
        titleId,
        episodeId ?? null,
        new Date(),
      ),
    };
  }

  async recordProgress(
    identity: FirebaseIdentity,
    titleId: string,
    input: RecordProgressRequest,
  ) {
    this.assertVerified(identity);
    const duration = Math.max(1, Math.trunc(input.durationSeconds));
    const position = Math.min(
      duration,
      Math.max(0, Math.trunc(input.positionSeconds)),
    );
    const completed = position / duration >= 0.9;
    const item = await this.repository.saveProgress({
      firebaseUid: identity.uid,
      titleId,
      episodeId: input.episodeId ?? null,
      positionSeconds: position,
      durationSeconds: duration,
      completed,
      watchedAt: new Date(),
    });
    if (!item) this.contentUnavailable();
    return item;
  }

  async removeProgress(identity: FirebaseIdentity, progressId: string) {
    this.assertVerified(identity);
    await this.repository.removeProgress(identity.uid, progressId);
    return { removed: true };
  }

  private pageResult<T>(
    items: readonly T[],
    hasMore: boolean,
    cursorFor: (item: T) => DiscoveryCursor,
  ) {
    const last = items.at(-1);
    return {
      items,
      nextCursor: hasMore && last ? this.encode(cursorFor(last)) : null,
    };
  }

  private encode(value: DiscoveryCursor | SearchCursor): string {
    return Buffer.from(JSON.stringify(value), 'utf8').toString('base64url');
  }

  private decodeDateCursor(value: string): DiscoveryCursor {
    try {
      const decoded = JSON.parse(
        Buffer.from(value, 'base64url').toString('utf8'),
      ) as { timestamp?: unknown; id?: unknown };
      const timestamp = new Date(String(decoded.timestamp));
      if (
        Number.isNaN(timestamp.valueOf()) ||
        typeof decoded.id !== 'string' ||
        !uuidPattern.test(decoded.id)
      ) {
        throw new Error('INVALID_CURSOR');
      }
      return { timestamp, id: decoded.id };
    } catch {
      throw this.invalidCursor();
    }
  }

  private decodeSearchCursor(value: string): SearchCursor {
    try {
      const decoded = JSON.parse(
        Buffer.from(value, 'base64url').toString('utf8'),
      ) as Partial<SearchCursor>;
      if (
        typeof decoded.title !== 'string' ||
        decoded.title.length === 0 ||
        decoded.title.length > 200 ||
        typeof decoded.id !== 'string' ||
        !uuidPattern.test(decoded.id)
      ) {
        throw new Error('INVALID_CURSOR');
      }
      return { title: decoded.title, id: decoded.id };
    } catch {
      throw this.invalidCursor();
    }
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

  private invalidCursor(): ApiHttpException {
    return new ApiHttpException(
      'INVALID_DISCOVERY_CURSOR',
      'The page cursor is invalid.',
      400,
    );
  }

  private contentUnavailable(): never {
    throw new ApiHttpException(
      'CONTENT_NOT_AVAILABLE',
      'This title is not available.',
      404,
    );
  }
}
