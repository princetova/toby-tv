import {
  Body,
  Controller,
  Delete,
  Get,
  HttpCode,
  Param,
  Post,
  Query,
  UseGuards,
  UseInterceptors,
} from "@nestjs/common";
import { Throttle, minutes } from "@nestjs/throttler";
import { Type } from "class-transformer";
import {
  IsInt,
  IsIn,
  IsOptional,
  IsString,
  IsUUID,
  Max,
  MaxLength,
  Min,
  MinLength,
} from "class-validator";

import type { AdminIdentity } from "../admin/domain/admin.models.js";
import { AdminGuard } from "../admin/presentation/admin.guard.js";
import { CurrentAdmin } from "../admin/presentation/current-admin.decorator.js";
import type { FirebaseIdentity } from "../auth/domain/auth.models.js";
import { AccessTokenGuard } from "../auth/presentation/access-token.guard.js";
import { CurrentFirebaseUser } from "../auth/presentation/current-firebase-user.decorator.js";
import { NoStoreInterceptor } from "../common/http/no-store.interceptor.js";
import { NotificationService } from "./notification.service.js";

export class NotificationPageDto {
  @IsOptional() @Type(() => Number) @IsInt() @Min(1) @Max(50) limit = 20;
  @IsOptional() @IsString() @MaxLength(512) cursor?: string;
}
export class NotificationParamsDto {
  @IsUUID() notificationId!: string;
}
export class AnnouncementDto {
  @IsString() @MinLength(1) @MaxLength(120) title!: string;
  @IsString() @MinLength(1) @MaxLength(300) message!: string;
}
export class PushDeviceDto {
  @IsString() @MinLength(20) @MaxLength(512) token!: string;
  @IsIn(["ANDROID", "IOS", "WEB"])
  platform!: "ANDROID" | "IOS" | "WEB";
}

@Controller("notifications")
@UseGuards(AccessTokenGuard)
@UseInterceptors(NoStoreInterceptor)
export class NotificationController {
  constructor(private readonly notifications: NotificationService) {}

  @Get()
  list(
    @CurrentFirebaseUser() identity: FirebaseIdentity,
    @Query() query: NotificationPageDto,
  ) {
    return this.notifications.list(identity, query);
  }
  @Get("unread-count")
  unreadCount(@CurrentFirebaseUser() identity: FirebaseIdentity) {
    return this.notifications.unreadCount(identity);
  }
  @Post(":notificationId/read")
  markRead(
    @CurrentFirebaseUser() identity: FirebaseIdentity,
    @Param() params: NotificationParamsDto,
  ) {
    return this.notifications.markRead(identity, params.notificationId);
  }
  @Post("read-all")
  markAllRead(@CurrentFirebaseUser() identity: FirebaseIdentity) {
    return this.notifications.markAllRead(identity);
  }
  @Post("devices")
  registerDevice(
    @CurrentFirebaseUser() identity: FirebaseIdentity,
    @Body() body: PushDeviceDto,
  ) {
    return this.notifications.registerDevice(identity, body.token, body.platform);
  }
  @Delete("devices")
  @HttpCode(200)
  unregisterDevice(
    @CurrentFirebaseUser() identity: FirebaseIdentity,
    @Body() body: PushDeviceDto,
  ) {
    return this.notifications.unregisterDevice(identity, body.token);
  }
}

@Controller("admin/announcements")
@UseGuards(AccessTokenGuard, AdminGuard)
@UseInterceptors(NoStoreInterceptor)
@Throttle({ default: { limit: 5, ttl: minutes(1) } })
export class AnnouncementController {
  constructor(private readonly notifications: NotificationService) {}

  @Post()
  publish(@CurrentAdmin() actor: AdminIdentity, @Body() body: AnnouncementDto) {
    return this.notifications.announce(actor, body.title, body.message);
  }
}
