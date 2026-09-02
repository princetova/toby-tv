import { Transform } from 'class-transformer';
import {
  IsOptional,
  IsString,
  IsUUID,
  MaxLength,
  MinLength,
} from 'class-validator';

const trim = ({ value }: { value: unknown }) =>
  typeof value === 'string' ? value.trim() : value;

export class CreateViewingProfileDto {
  @IsString()
  @Transform(trim)
  @MinLength(1)
  @MaxLength(80)
  name!: string;

  @IsOptional()
  @IsString()
  @MaxLength(64)
  avatarKey?: string;
}

export class UpdateViewingProfileDto {
  @IsOptional()
  @IsString()
  @Transform(trim)
  @MinLength(1)
  @MaxLength(80)
  name?: string;

  @IsOptional()
  @IsString()
  @MaxLength(64)
  avatarKey?: string | null;

  @IsOptional()
  @IsString()
  @Transform(trim)
  @MaxLength(200)
  bio?: string | null;
}

export class PublicProfileParamsDto {
  @IsUUID()
  publicProfileId!: string;
}
