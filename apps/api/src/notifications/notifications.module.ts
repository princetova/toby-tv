import { Module } from "@nestjs/common";

import { AuthModule } from "../auth/auth.module.js";
import { AdminGuard } from "../admin/presentation/admin.guard.js";
import {
  AnnouncementController,
  NotificationController,
} from "./notification.controller.js";
import { NotificationService } from "./notification.service.js";
import { FirebasePushNotificationGateway } from "./firebase-push-notification.gateway.js";
import { PushNotificationDispatcher } from "./push-notification-dispatcher.js";
import { PUSH_NOTIFICATION_GATEWAY } from "./push-notification.gateway.js";

@Module({
  imports: [AuthModule],
  controllers: [NotificationController, AnnouncementController],
  providers: [
    NotificationService,
    PushNotificationDispatcher,
    FirebasePushNotificationGateway,
    {
      provide: PUSH_NOTIFICATION_GATEWAY,
      useExisting: FirebasePushNotificationGateway,
    },
    AdminGuard,
  ],
  exports: [NotificationService],
})
export class NotificationsModule {}
