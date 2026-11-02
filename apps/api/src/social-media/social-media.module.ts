import { Module } from "@nestjs/common";
import { ConfigService } from "@nestjs/config";

import { AuthModule } from "../auth/auth.module.js";
import { GIF_PROVIDER } from "./domain/gif-provider.port.js";
import {
  TenorGifProvider,
  UnavailableGifProvider,
} from "./infrastructure/tenor-gif.provider.js";
import { SocialMediaService } from "./application/social-media.service.js";
import { SocialMediaController } from "./presentation/social-media.controller.js";

@Module({
  imports: [AuthModule],
  controllers: [SocialMediaController],
  providers: [
    SocialMediaService,
    {
      provide: GIF_PROVIDER,
      inject: [ConfigService],
      useFactory: (config: ConfigService) => {
        const key = config.get<string>("SOCIAL_GIF_TENOR_API_KEY")?.trim();
        return key ? new TenorGifProvider(key) : new UnavailableGifProvider();
      },
    },
  ],
  exports: [SocialMediaService],
})
export class SocialMediaModule {}
