import {
  Body,
  Controller,
  Get,
  HttpCode,
  HttpStatus,
  Post,
  UseGuards,
} from '@nestjs/common';
import { minutes, Throttle } from '@nestjs/throttler';

import { AuthService } from '../application/auth.service.js';
import { AccessTokenGuard } from './access-token.guard.js';
import {
  EmailDto,
  LoginDto,
  RefreshTokenDto,
  RegisterDto,
  VerifyEmailDto,
} from './auth.dto.js';
import { CurrentUserId } from './current-user-id.decorator.js';

@Controller('auth')
export class AuthController {
  constructor(private readonly authService: AuthService) {}

  @Post('register')
  @HttpCode(HttpStatus.ACCEPTED)
  @Throttle({ default: { limit: 5, ttl: minutes(1) } })
  register(@Body() input: RegisterDto) {
    return this.authService.register({
      displayName: input.displayName,
      email: input.email,
      password: input.password,
      marketingOptIn: input.marketingOptIn,
    });
  }

  @Post('resend-verification')
  @HttpCode(HttpStatus.ACCEPTED)
  @Throttle({ default: { limit: 3, ttl: minutes(60) } })
  resendVerification(@Body() input: EmailDto) {
    return this.authService.resendVerification(input.email);
  }

  @Post('verify-email')
  @HttpCode(HttpStatus.OK)
  @Throttle({ default: { limit: 10, ttl: minutes(1) } })
  verifyEmail(@Body() input: VerifyEmailDto) {
    return this.authService.verifyEmail(input.email, input.code);
  }

  @Post('login')
  @HttpCode(HttpStatus.OK)
  @Throttle({ default: { limit: 5, ttl: minutes(1) } })
  login(@Body() input: LoginDto) {
    return this.authService.login(input.email, input.password);
  }

  @Post('refresh')
  @HttpCode(HttpStatus.OK)
  @Throttle({ default: { limit: 20, ttl: minutes(1) } })
  refresh(@Body() input: RefreshTokenDto) {
    return this.authService.refresh(input.refreshToken);
  }

  @Post('logout')
  @HttpCode(HttpStatus.NO_CONTENT)
  logout(@Body() input: RefreshTokenDto): Promise<void> {
    return this.authService.logout(input.refreshToken);
  }

  @Get('me')
  @UseGuards(AccessTokenGuard)
  getCurrentUser(@CurrentUserId() userId: string) {
    return this.authService.getCurrentUser(userId);
  }
}
