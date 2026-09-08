import { Module } from "@nestjs/common";

import { AuthModule } from "../auth/auth.module.js";
import { AdminGuard } from "../admin/presentation/admin.guard.js";
import {
  AnnouncementController,
  NotificationController,
} from "./notification.controller.js";
import { NotificationService } from "./notification.service.js";

@Module({
  imports: [AuthModule],
  controllers: [NotificationController, AnnouncementController],
  providers: [NotificationService, AdminGuard],
  exports: [NotificationService],
})
export class NotificationsModule {}
