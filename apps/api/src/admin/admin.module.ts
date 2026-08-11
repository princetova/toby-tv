import { Module } from '@nestjs/common';

import { AuthModule } from '../auth/auth.module.js';
import { AdminService } from './application/admin.service.js';
import { AdminController } from './presentation/admin.controller.js';
import { AdminGuard } from './presentation/admin.guard.js';

@Module({
  imports: [AuthModule],
  controllers: [AdminController],
  providers: [AdminService, AdminGuard],
})
export class AdminModule {}
