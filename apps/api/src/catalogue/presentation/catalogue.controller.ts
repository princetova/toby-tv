import {
  Controller,
  Get,
  Param,
  Query,
  UseGuards,
  UseInterceptors,
} from '@nestjs/common';

import type { FirebaseIdentity } from '../../auth/domain/auth.models.js';
import { AccessTokenGuard } from '../../auth/presentation/access-token.guard.js';
import { CurrentFirebaseUser } from '../../auth/presentation/current-firebase-user.decorator.js';
import { NoStoreInterceptor } from '../../common/http/no-store.interceptor.js';
import { CatalogueService } from '../application/catalogue.service.js';
import {
  BrowseCatalogueDto,
  CatalogueEpisodeDto,
  CatalogueSeasonDto,
  CatalogueSlugDto,
} from './catalogue.dto.js';

@Controller('catalogue')
@UseGuards(AccessTokenGuard)
@UseInterceptors(NoStoreInterceptor)
export class CatalogueController {
  constructor(private readonly catalogueService: CatalogueService) {}

  @Get()
  browse(
    @CurrentFirebaseUser() identity: FirebaseIdentity,
    @Query() query: BrowseCatalogueDto,
  ) {
    return this.catalogueService.browse(identity, query);
  }

  @Get('movies/:slug')
  movie(
    @CurrentFirebaseUser() identity: FirebaseIdentity,
    @Param() params: CatalogueSlugDto,
  ) {
    return this.catalogueService.movie(identity, params.slug);
  }

  @Get('series/:slug')
  series(
    @CurrentFirebaseUser() identity: FirebaseIdentity,
    @Param() params: CatalogueSlugDto,
  ) {
    return this.catalogueService.series(identity, params.slug);
  }

  @Get('series/:slug/seasons')
  seasons(
    @CurrentFirebaseUser() identity: FirebaseIdentity,
    @Param() params: CatalogueSlugDto,
  ) {
    return this.catalogueService.seasons(identity, params.slug);
  }

  @Get('series/:slug/seasons/:seasonNumber/episodes')
  episodes(
    @CurrentFirebaseUser() identity: FirebaseIdentity,
    @Param() params: CatalogueSeasonDto,
  ) {
    return this.catalogueService.episodes(
      identity,
      params.slug,
      params.seasonNumber,
    );
  }

  @Get('series/:slug/seasons/:seasonNumber/episodes/:episodeNumber')
  episode(
    @CurrentFirebaseUser() identity: FirebaseIdentity,
    @Param() params: CatalogueEpisodeDto,
  ) {
    return this.catalogueService.episode(
      identity,
      params.slug,
      params.seasonNumber,
      params.episodeNumber,
    );
  }
}
