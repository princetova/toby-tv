import { Transform } from 'class-transformer';
import {
  Equals,
  IsBoolean,
  IsEmail,
  IsOptional,
  IsString,
  Matches,
  MaxLength,
  MinLength,
  ValidateBy,
} from 'class-validator';

const trim = ({ value }: { value: unknown }) =>
  typeof value === 'string' ? value.trim() : value;

const normalizePassword = ({ value }: { value: unknown }) =>
  typeof value === 'string' ? value.normalize('NFC') : value;

const passwordLength = ValidateBy({
  name: 'passwordCodePointLength',
  validator: {
    validate(value: unknown) {
      if (typeof value !== 'string') {
        return false;
      }
      const length = Array.from(value).length;
      return length >= 15 && length <= 128;
    },
    defaultMessage() {
      return 'password must be between 15 and 128 characters';
    },
  },
});

export class RegisterDto {
  @IsString()
  @Transform(trim)
  @MinLength(1)
  @MaxLength(80)
  displayName!: string;

  @IsEmail()
  @Transform(trim)
  @MaxLength(254)
  email!: string;

  @Transform(normalizePassword)
  @IsString()
  @passwordLength
  password!: string;

  @Equals(true)
  acceptsTerms!: true;

  @IsOptional()
  @IsBoolean()
  marketingOptIn = false;
}

export class EmailDto {
  @IsEmail()
  @Transform(trim)
  @MaxLength(254)
  email!: string;
}

export class VerifyEmailDto extends EmailDto {
  @IsString()
  @Matches(/^\d{6}$/)
  code!: string;
}

export class LoginDto extends EmailDto {
  @Transform(normalizePassword)
  @IsString()
  @passwordLength
  password!: string;
}

export class RefreshTokenDto {
  @IsString()
  @MinLength(32)
  @MaxLength(512)
  refreshToken!: string;
}
