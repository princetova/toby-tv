import type { CatalogueSummary } from '../../catalogue/domain/catalogue.models.js';
import type {
  AddMyListInput,
  ContinueWatchingItem,
  DiscoveryPage,
  HomeDiscovery,
  ListInput,
  MyListItem,
  ProfileEntryMovie,
  SaveProgressInput,
  SearchInput,
} from './discovery.models.js';

export const DISCOVERY_REPOSITORY = Symbol('DISCOVERY_REPOSITORY');

export interface DiscoveryRepository {
  home(firebaseUid: string, now: Date): Promise<HomeDiscovery>;
  profileEntryMovies(now: Date): Promise<readonly ProfileEntryMovie[]>;
  search(input: SearchInput): Promise<DiscoveryPage<CatalogueSummary>>;
  listMyList(input: ListInput): Promise<DiscoveryPage<MyListItem>>;
  addMyList(input: AddMyListInput): Promise<MyListItem | null>;
  removeMyList(firebaseUid: string, titleId: string): Promise<boolean>;
  isInMyList(firebaseUid: string, titleId: string, now: Date): Promise<boolean>;
  listContinueWatching(
    input: ListInput,
  ): Promise<DiscoveryPage<ContinueWatchingItem>>;
  findProgress(
    firebaseUid: string,
    titleId: string,
    episodeId: string | null,
    now: Date,
  ): Promise<ContinueWatchingItem | null>;
  saveProgress(input: SaveProgressInput): Promise<ContinueWatchingItem | null>;
  removeProgress(firebaseUid: string, progressId: string): Promise<boolean>;
}
