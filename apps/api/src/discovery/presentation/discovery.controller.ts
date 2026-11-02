import {
  Body,
  Controller,
  Delete,
  Get,
  Param,
  Patch,
  Post,
  Query,
  UseGuards,
  UseInterceptors,
} from '@nestjs/common';

import type { FirebaseIdentity } from '../../auth/domain/auth.models.js';
import { AccessTokenGuard } from '../../auth/presentation/access-token.guard.js';
import { CurrentFirebaseUser } from '../../auth/presentation/current-firebase-user.decorator.js';
import { NoStoreInterceptor } from '../../common/http/no-store.interceptor.js';
import { DiscoveryService } from '../application/discovery.service.js';
import {
  CatalogueTitleIdDto,
  DiscoveryPageDto,
  ProgressIdDto,
  ProgressStatusDto,
  RecordProgressDto,
  SearchCatalogueDto,
} from './discovery.dto.js';

@Controller()
@UseGuards(AccessTokenGuard)
@UseInterceptors(NoStoreInterceptor)
export class DiscoveryController {
  constructor(private readonly discoveryService: DiscoveryService) {}

  @Get('discovery/home')
  home(@CurrentFirebaseUser() identity: FirebaseIdentity) {
    return this.discoveryService.home(identity);
  }

  @Get('catalogue/profile-entry/movies')
  profileEntryMovies(@CurrentFirebaseUser() identity: FirebaseIdentity) {
    return this.discoveryService.profileEntryMovies(identity);
  }

  @Get('catalogue/search')
  search(
    @CurrentFirebaseUser() identity: FirebaseIdentity,
    @Query() query: SearchCatalogueDto,
  ) {
    return this.discoveryService.search(identity, {
      query: query.q,
      type: query.type,
      genre: query.genre,
      limit: query.limit,
      cursor: query.cursor,
    });
  }

  @Get('my-list')
  myList(
    @CurrentFirebaseUser() identity: FirebaseIdentity,
    @Query() query: DiscoveryPageDto,
  ) {
    return this.discoveryService.myList(identity, query);
  }

  @Post('my-list/:titleId')
  addMyList(
    @CurrentFirebaseUser() identity: FirebaseIdentity,
    @Param() params: CatalogueTitleIdDto,
  ) {
    return this.discoveryService.addMyList(identity, params.titleId);
  }

  @Delete('my-list/:titleId')
  removeMyList(
    @CurrentFirebaseUser() identity: FirebaseIdentity,
    @Param() params: CatalogueTitleIdDto,
  ) {
    return this.discoveryService.removeMyList(identity, params.titleId);
  }

  @Get('my-list/:titleId/status')
  myListStatus(
    @CurrentFirebaseUser() identity: FirebaseIdentity,
    @Param() params: CatalogueTitleIdDto,
  ) {
    return this.discoveryService.myListStatus(identity, params.titleId);
  }

  @Get('watch-progress')
  continueWatching(
    @CurrentFirebaseUser() identity: FirebaseIdentity,
    @Query() query: DiscoveryPageDto,
  ) {
    return this.discoveryService.continueWatching(identity, query);
  }

  @Get('watch-progress/titles/:titleId')
  progress(
    @CurrentFirebaseUser() identity: FirebaseIdentity,
    @Param() params: CatalogueTitleIdDto,
    @Query() query: ProgressStatusDto,
  ) {
    return this.discoveryService.progress(
      identity,
      params.titleId,
      query.episodeId,
    );
  }

  @Patch('watch-progress/titles/:titleId')
  recordProgress(
    @CurrentFirebaseUser() identity: FirebaseIdentity,
    @Param() params: CatalogueTitleIdDto,
    @Body() body: RecordProgressDto,
  ) {
    return this.discoveryService.recordProgress(identity, params.titleId, body);
  }

  @Delete('watch-progress/:progressId')
  removeProgress(
    @CurrentFirebaseUser() identity: FirebaseIdentity,
    @Param() params: ProgressIdDto,
  ) {
    return this.discoveryService.removeProgress(identity, params.progressId);
  }
}
