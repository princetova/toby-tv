import {
  Body,
  Controller,
  Get,
  Param,
  Post,
  Query,
  UseGuards,
  UseInterceptors,
} from "@nestjs/common";
import { Throttle, minutes } from "@nestjs/throttler";

import { AccessTokenGuard } from "../../auth/presentation/access-token.guard.js";
import { NoStoreInterceptor } from "../../common/http/no-store.interceptor.js";
import { SocialMediaService } from "../application/social-media.service.js";
import {
  GifSearchDto,
  ResolveSocialMediaDto,
  SocialMediaPageDto,
  StickerPackParamsDto,
} from "./social-media.dto.js";

@Controller("social")
@UseGuards(AccessTokenGuard)
@UseInterceptors(NoStoreInterceptor)
@Throttle({ default: { limit: 60, ttl: minutes(1) } })
export class SocialMediaController {
  constructor(private readonly socialMedia: SocialMediaService) {}

  @Get("gifs/trending")
  trending(@Query() query: SocialMediaPageDto) {
    return this.socialMedia.trending(query);
  }

  @Get("gifs/search")
  search(@Query() query: GifSearchDto) {
    return this.socialMedia.search(query.query, query);
  }

  @Get("sticker-packs")
  stickerPacks(@Query() query: SocialMediaPageDto) {
    return this.socialMedia.stickerPacks(query);
  }

  @Get("sticker-packs/:packId/stickers")
  stickers(
    @Param() params: StickerPackParamsDto,
    @Query() query: SocialMediaPageDto,
  ) {
    return this.socialMedia.stickers(params.packId, query);
  }

  @Post("media/resolve")
  resolve(@Body() input: ResolveSocialMediaDto) {
    return this.socialMedia.resolve(input);
  }
}
