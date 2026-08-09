import { Transform, Type } from 'class-transformer';
import {
  IsIn,
  IsInt,
  IsOptional,
  IsString,
  IsUUID,
  Matches,
  Max,
  MaxLength,
  Min,
  MinLength,
} from 'class-validator';

const trimmed = ({ value }: { value: unknown }) =>
  typeof value === 'string' ? value.trim() : value;
const lowerCase = ({ value }: { value: unknown }) =>
  typeof value === 'string' ? value.trim().toLowerCase() : value;
const slugPattern = /^[a-z0-9]+(?:-[a-z0-9]+)*$/;

export class SearchCatalogueDto {
  @Transform(trimmed)
  @IsString()
  @MinLength(1)
  @MaxLength(100)
  q!: string;

  @IsOptional()
  @Transform(lowerCase)
  @IsIn(['movie', 'series'])
  type?: 'movie' | 'series';

  @IsOptional()
  @Transform(lowerCase)
  @Matches(slugPattern)
  @MaxLength(80)
  genre?: string;

  @IsOptional()
  @Type(() => Number)
  @IsInt()
  @Min(1)
  @Max(50)
  limit = 20;

  @IsOptional()
  @IsString()
  @MaxLength(512)
  cursor?: string;
}

export class DiscoveryPageDto {
  @IsOptional()
  @Type(() => Number)
  @IsInt()
  @Min(1)
  @Max(50)
  limit = 20;

  @IsOptional()
  @IsString()
  @MaxLength(512)
  cursor?: string;
}

export class CatalogueTitleIdDto {
  @IsUUID()
  titleId!: string;
}

export class ProgressIdDto {
  @IsUUID()
  progressId!: string;
}

export class ProgressStatusDto {
  @IsOptional()
  @IsUUID()
  episodeId?: string;
}

export class RecordProgressDto {
  @IsOptional()
  @IsUUID()
  episodeId?: string;

  @Type(() => Number)
  @IsInt()
  @Min(-2147483648)
  @Max(2147483647)
  positionSeconds!: number;

  @Type(() => Number)
  @IsInt()
  @Min(1)
  @Max(2147483647)
  durationSeconds!: number;
}
