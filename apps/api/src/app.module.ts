import { MiddlewareConsumer, Module, type NestModule } from "@nestjs/common";
import { APP_GUARD } from "@nestjs/core";
import { minutes, ThrottlerGuard, ThrottlerModule } from "@nestjs/throttler";

import { AuthModule } from "./auth/auth.module.js";
import { AdminModule } from "./admin/admin.module.js";
import { CatalogueModule } from "./catalogue/catalogue.module.js";
import { CommentsModule } from "./comments/comments.module.js";
import { ChatRequestsModule } from "./chat-requests/chat-requests.module.js";
import { RequestIdMiddleware } from "./common/http/request-id.middleware.js";
import { AppConfigModule } from "./config/app-config.module.js";
import { HealthModule } from "./health/health.module.js";
import { DiscoveryModule } from "./discovery/discovery.module.js";
import { DownloadsModule } from "./downloads/downloads.module.js";
import { PrismaModule } from "./prisma/prisma.module.js";
import { ProfileModule } from "./profile/profile.module.js";
import { PlaybackModule } from "./playback/playback.module.js";
import { NotificationsModule } from "./notifications/notifications.module.js";
import { SocialMediaModule } from "./social-media/social-media.module.js";
import { ProfileBlocksModule } from "./profile-blocks/profile-blocks.module.js";
import { MessagingModule } from "./messaging/messaging.module.js";
import { MicroReviewsModule } from "./micro-reviews/micro-reviews.module.js";
import { BlindBoxModule } from "./blind-box/blind-box.module.js";
import { MoodVibesModule } from "./mood-vibes/mood-vibes.module.js";
import { LegalModule } from "./legal/legal.module.js";

@Module({
  imports: [
    AppConfigModule,
    ThrottlerModule.forRoot({
      throttlers: [{ limit: 60, ttl: minutes(1) }],
    }),
    PrismaModule,
    AuthModule,
    AdminModule,
    CatalogueModule,
    CommentsModule,
    ChatRequestsModule,
    DiscoveryModule,
    DownloadsModule,
    ProfileModule,
    PlaybackModule,
    NotificationsModule,
    SocialMediaModule,
    ProfileBlocksModule,
    MessagingModule,
    MicroReviewsModule,
    BlindBoxModule,
    MoodVibesModule,
    LegalModule,
    HealthModule,
  ],
  providers: [{ provide: APP_GUARD, useClass: ThrottlerGuard }],
})
export class AppModule implements NestModule {
  configure(consumer: MiddlewareConsumer): void {
    consumer.apply(RequestIdMiddleware).forRoutes("*");
  }
}
