import { Controller, Get, Query, UseGuards, UseInterceptors } from '@nestjs/common';
import { seconds, Throttle } from '@nestjs/throttler';

import { AccessTokenGuard } from '../../auth/presentation/access-token.guard.js';
import { NoStoreInterceptor } from '../../common/http/no-store.interceptor.js';
import { AdminUsersService } from '../application/admin-users.service.js';
import type { AdminIdentity } from '../domain/admin.models.js';
import { AdminGuard } from './admin.guard.js';
import { AdminUsersQueryDto } from './admin-users.dto.js';
import { CurrentAdmin } from './current-admin.decorator.js';

@Controller('admin/users')
@UseGuards(AccessTokenGuard, AdminGuard)
@UseInterceptors(NoStoreInterceptor)
@Throttle({ default: { limit: 30, ttl: seconds(60) } })
export class AdminUsersController {
  constructor(private readonly users: AdminUsersService) {}

  @Get('summary')
  summary(@CurrentAdmin() actor: AdminIdentity) {
    return this.users.summary(actor);
  }

  @Get()
  list(
    @CurrentAdmin() actor: AdminIdentity,
    @Query() query: AdminUsersQueryDto,
  ) {
    return this.users.list(actor, query);
  }
}
