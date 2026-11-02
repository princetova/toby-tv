import { Transform, Type } from 'class-transformer';
import {
  ArrayMaxSize,
  ArrayUnique,
  IsArray,
  IsBoolean,
  IsInt,
  IsOptional,
  IsString,
  IsUUID,
  Max,
  MaxLength,
  Min,
  MinLength,
} from 'class-validator';

const trimmed = ({ value }: { value: unknown }) =>
  typeof value === 'string' ? value.trim() : value;

export class MovieMicroReviewParamsDto {
  @IsUUID()
  titleId!: string;
}

export class EpisodeMicroReviewParamsDto {
  @IsUUID()
  episodeId!: string;
}

export class MicroReviewTagParamsDto {
  @IsUUID()
  tagId!: string;
}

export class ReplaceMicroReviewSelectionsDto {
  @IsArray()
  @ArrayMaxSize(3)
  @ArrayUnique()
  @IsUUID('4', { each: true })
  tagIds!: string[];
}

export class CreateMicroReviewTagDto {
  @Transform(trimmed)
  @IsString()
  @MinLength(1)
  @MaxLength(16)
  emoji!: string;

  @Transform(trimmed)
  @IsString()
  @MinLength(1)
  @MaxLength(80)
  label!: string;

  @IsOptional()
  @IsBoolean()
  enabled?: boolean;

  @IsOptional()
  @Type(() => Number)
  @IsInt()
  @Min(0)
  @Max(10000)
  displayOrder?: number;
}

export class UpdateMicroReviewTagDto {
  @IsOptional()
  @Transform(trimmed)
  @IsString()
  @MinLength(1)
  @MaxLength(16)
  emoji?: string;

  @IsOptional()
  @Transform(trimmed)
  @IsString()
  @MinLength(1)
  @MaxLength(80)
  label?: string;

  @IsOptional()
  @IsBoolean()
  enabled?: boolean;

  @IsOptional()
  @Type(() => Number)
  @IsInt()
  @Min(0)
  @Max(10000)
  displayOrder?: number;
}
