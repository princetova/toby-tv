import {
  createHash,
  randomBytes,
  randomInt,
  randomUUID,
  timingSafeEqual,
} from 'node:crypto';

import { Inject, Injectable } from '@nestjs/common';

import { ApiHttpException } from '../../common/http/api-http.exception.js';
import { APP_CONFIG, type AppConfig } from '../../config/app-config.js';
import { toPublicUser, type AuthUser } from '../domain/auth.models.js';
import {
  AUTH_REPOSITORY,
  CLOCK,
  EMAIL_SENDER,
  PASSWORD_HASHER,
  TOKEN_ISSUER,
  type AuthRepository,
  type Clock,
  type EmailSender,
  type PasswordHasher,
  type TokenIssuer,
} from '../domain/auth.ports.js';

export interface RegistrationInput {
  readonly displayName: string;
  readonly email: string;
  readonly password: string;
  readonly marketingOptIn: boolean;
}

export interface VerificationDeliveryResponse {
  readonly status: 'verification_required';
  readonly email: string;
  readonly delivery: {
    readonly channel: 'email';
    readonly destination: string;
  };
  readonly expiresInSeconds: number;
}

export interface AuthenticatedSessionResponse {
  readonly user: {
    readonly id: string;
    readonly displayName: string;
    readonly email: string;
  };
  readonly session: {
    readonly accessToken: string;
    readonly refreshToken: string;
    readonly accessTokenExpiresInSeconds: number;
    readonly refreshTokenExpiresAt: string;
  };
}

@Injectable()
export class AuthService {
  constructor(
    @Inject(AUTH_REPOSITORY)
    private readonly repository: AuthRepository,
    @Inject(PASSWORD_HASHER)
    private readonly passwordHasher: PasswordHasher,
    @Inject(TOKEN_ISSUER)
    private readonly tokenIssuer: TokenIssuer,
    @Inject(EMAIL_SENDER)
    private readonly emailSender: EmailSender,
    @Inject(CLOCK)
    private readonly clock: Clock,
    @Inject(APP_CONFIG)
    private readonly config: AppConfig,
  ) {}

  async register(input: RegistrationInput): Promise<VerificationDeliveryResponse> {
    const now = this.clock.now();
    const email = this.normalizeEmail(input.email);
    const code = this.createVerificationCode();
    const passwordHash = await this.passwordHasher.hash(
      this.normalizePassword(input.password),
    );
    const expiresAt = this.addMinutes(
      now,
      this.config.auth.verificationCodeTtlMinutes,
    );
    const result = await this.repository.savePendingRegistration({
      email,
      displayName: input.displayName.trim(),
      passwordHash,
      marketingOptIn: input.marketingOptIn,
      termsVersion: this.config.auth.termsVersion,
      termsAcceptedAt: now,
      verificationCodeHash: this.hashVerificationCode(code),
      verificationExpiresAt: expiresAt,
    });

    if (result.verificationIssued) {
      await this.emailSender.sendVerificationCode({
        email,
        displayName: result.user.displayName,
        code,
        expiresInMinutes: this.config.auth.verificationCodeTtlMinutes,
      });
    }
    return this.verificationDelivery(email);
  }

  async resendVerification(
    emailInput: string,
  ): Promise<VerificationDeliveryResponse> {
    const email = this.normalizeEmail(emailInput);
    const code = this.createVerificationCode();
    const user = await this.repository.replaceVerificationChallenge(
      email,
      this.hashVerificationCode(code),
      this.addMinutes(
        this.clock.now(),
        this.config.auth.verificationCodeTtlMinutes,
      ),
    );
    if (user) {
      await this.emailSender.sendVerificationCode({
        email,
        displayName: user.displayName,
        code,
        expiresInMinutes: this.config.auth.verificationCodeTtlMinutes,
      });
    }
    return this.verificationDelivery(email);
  }

  async verifyEmail(
    emailInput: string,
    code: string,
  ): Promise<AuthenticatedSessionResponse> {
    const email = this.normalizeEmail(emailInput);
    const state = await this.repository.findVerification(email);
    const now = this.clock.now();
    const isUsable =
      state?.user.status === 'PENDING_VERIFICATION' &&
      state.consumedAt === null &&
      state.expiresAt > now &&
      state.failedAttempts < 5;
    const matches =
      isUsable && this.safeHashEquals(this.hashVerificationCode(code), state.codeHash);
    if (!state || !matches) {
      if (state && isUsable) {
        await this.repository.recordFailedVerification(state.id);
      }
      throw new ApiHttpException(
        'INVALID_VERIFICATION_CODE',
        'The verification code is invalid or has expired.',
        401,
      );
    }

    const created = this.createRefreshSession(state.user.id);
    const activatedUser = await this.repository.activateUserAndCreateSession(
      state.user.id,
      state.id,
      created.record,
      now,
    );
    if (!activatedUser) {
      throw new ApiHttpException(
        'INVALID_VERIFICATION_CODE',
        'The verification code is invalid or has expired.',
        401,
      );
    }
    return this.sessionResponse(activatedUser, created);
  }

  async login(
    emailInput: string,
    password: string,
  ): Promise<AuthenticatedSessionResponse> {
    const email = this.normalizeEmail(emailInput);
    const user = await this.repository.findUserByEmail(email);
    const passwordMatches = await this.passwordHasher.verify(
      this.normalizePassword(password),
      user?.passwordHash,
    );
    if (!user || user.status !== 'ACTIVE' || !passwordMatches) {
      throw new ApiHttpException(
        'INVALID_CREDENTIALS',
        'The email or password is incorrect.',
        401,
      );
    }
    const created = this.createRefreshSession(user.id);
    await this.repository.createSession(created.record);
    return this.sessionResponse(user, created);
  }

  async refresh(refreshToken: string): Promise<AuthenticatedSessionResponse> {
    const now = this.clock.now();
    const placeholderUserId = randomUUID();
    const created = this.createRefreshSession(placeholderUserId);
    const user = await this.repository.rotateSession(
      this.hashRefreshToken(refreshToken),
      created.record,
      now,
    );
    if (!user) {
      throw new ApiHttpException(
        'INVALID_SESSION',
        'The session is invalid or has expired.',
        401,
      );
    }
    return this.sessionResponse(user, created);
  }

  async logout(refreshToken: string): Promise<void> {
    await this.repository.revokeSession(
      this.hashRefreshToken(refreshToken),
      this.clock.now(),
    );
  }

  async getCurrentUser(userId: string) {
    const user = await this.repository.findActiveUserById(userId);
    if (!user) {
      throw new ApiHttpException(
        'UNAUTHORIZED',
        'Authentication is required.',
        401,
      );
    }
    return toPublicUser(user);
  }

  private async sessionResponse(
    user: AuthUser,
    created: ReturnType<AuthService['createRefreshSession']>,
  ): Promise<AuthenticatedSessionResponse> {
    return {
      user: toPublicUser(user),
      session: {
        accessToken: await this.tokenIssuer.createAccessToken(user.id),
        refreshToken: created.refreshToken,
        accessTokenExpiresInSeconds: this.config.auth.accessTokenTtlSeconds,
        refreshTokenExpiresAt: created.record.expiresAt.toISOString(),
      },
    };
  }

  private createRefreshSession(userId: string) {
    const refreshToken = randomBytes(32).toString('base64url');
    const expiresAt = new Date(this.clock.now());
    expiresAt.setUTCDate(
      expiresAt.getUTCDate() + this.config.auth.refreshTokenTtlDays,
    );
    return {
      refreshToken,
      record: {
        id: randomUUID(),
        familyId: randomUUID(),
        userId,
        refreshTokenHash: this.hashRefreshToken(refreshToken),
        expiresAt,
      },
    };
  }

  private verificationDelivery(email: string): VerificationDeliveryResponse {
    return {
      status: 'verification_required',
      email,
      delivery: {
        channel: 'email',
        destination: this.maskEmail(email),
      },
      expiresInSeconds: this.config.auth.verificationCodeTtlMinutes * 60,
    };
  }

  private createVerificationCode(): string {
    return randomInt(0, 1_000_000).toString().padStart(6, '0');
  }

  private hashVerificationCode(code: string): string {
    return createHash('sha256')
      .update(`${this.config.auth.verificationCodePepper}:${code}`)
      .digest('hex');
  }

  private hashRefreshToken(token: string): string {
    return createHash('sha256').update(token).digest('hex');
  }

  private safeHashEquals(left: string, right: string): boolean {
    const leftBytes = Buffer.from(left, 'hex');
    const rightBytes = Buffer.from(right, 'hex');
    return (
      leftBytes.length === rightBytes.length &&
      timingSafeEqual(leftBytes, rightBytes)
    );
  }

  private normalizeEmail(email: string): string {
    return email.trim().toLowerCase();
  }

  private normalizePassword(password: string): string {
    return password.normalize('NFC');
  }

  private maskEmail(email: string): string {
    const [local = '', domain = ''] = email.split('@');
    const visible = local.slice(0, Math.min(2, local.length));
    return `${visible}${'•'.repeat(Math.max(4, local.length - visible.length))}@${domain}`;
  }

  private addMinutes(value: Date, minutes: number): Date {
    return new Date(value.getTime() + minutes * 60_000);
  }
}
