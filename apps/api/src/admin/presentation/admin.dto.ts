import { Transform, Type } from 'class-transformer';
import {
  ArrayMaxSize,
  ArrayMinSize,
  IsArray,
  IsIn,
  IsInt,
  IsBoolean,
  IsISO8601,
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

export class AdminCatalogueQueryDto {
  @IsOptional()
  @Transform(({ value }) => typeof value === 'string' ? value.trim() : value)
  @IsString()
  @MaxLength(120)
  query?: string;

  @IsOptional()
  @IsIn(['MOVIE', 'SERIES'])
  kind?: 'MOVIE' | 'SERIES';

  @IsOptional()
  @IsIn(['DRAFT', 'IN_REVIEW', 'APPROVED', 'PUBLISHED', 'UNPUBLISHED', 'ARCHIVED'])
  state?: 'DRAFT' | 'IN_REVIEW' | 'APPROVED' | 'PUBLISHED' | 'UNPUBLISHED' | 'ARCHIVED';
}

export class AdminTitleIdDto {
  @IsUUID()
  titleId!: string;
}

export class AdminEvidenceIdDto {
  @IsUUID()
  evidenceId!: string;
}

export class AdminSeasonParamsDto extends AdminTitleIdDto {
  @IsUUID()
  seasonId!: string;
}

export class AdminEpisodeParamsDto extends AdminSeasonParamsDto {
  @IsUUID()
  episodeId!: string;
}

export class AdminSeasonActionParamsDto extends AdminSeasonParamsDto {
  @IsIn(['publish', 'unpublish', 'archive'])
  action!: 'publish' | 'unpublish' | 'archive';
}

export class AdminEpisodeActionParamsDto extends AdminEpisodeParamsDto {
  @IsIn(['publish', 'unpublish', 'archive'])
  action!: 'publish' | 'unpublish' | 'archive';
}

export class CreateSeasonDto {
  @Type(() => Number) @IsInt() @Min(1) @Max(32767)
  seasonNumber!: number;

  @Transform(trimmed) @IsString() @MinLength(1) @MaxLength(200)
  title!: string;

  @IsOptional() @Transform(trimmed) @IsString() @MaxLength(5000)
  synopsis?: string;

  @IsOptional() @IsISO8601({ strict: true }) availableFrom?: string;
  @IsOptional() @IsISO8601({ strict: true }) availableUntil?: string;
}

export class UpdateSeasonDto {
  @IsOptional() @Type(() => Number) @IsInt() @Min(1) @Max(32767)
  seasonNumber?: number;
  @IsOptional() @Transform(trimmed) @IsString() @MinLength(1) @MaxLength(200)
  title?: string;
  @IsOptional() @Transform(trimmed) @IsString() @MaxLength(5000)
  synopsis?: string;
  @IsOptional() @IsISO8601({ strict: true }) availableFrom?: string;
  @IsOptional() @IsISO8601({ strict: true }) availableUntil?: string;
}

export class CreateEpisodeDto {
  @Type(() => Number) @IsInt() @Min(1) @Max(32767)
  episodeNumber!: number;
  @Transform(trimmed) @IsString() @MinLength(1) @MaxLength(200)
  title!: string;
  @Transform(trimmed) @IsString() @MinLength(1) @MaxLength(5000)
  synopsis!: string;
  @Type(() => Number) @IsInt() @Min(1) @Max(32767)
  runtimeMinutes!: number;
  @IsOptional() @IsISO8601({ strict: true }) availableFrom?: string;
  @IsOptional() @IsISO8601({ strict: true }) availableUntil?: string;
}

export class UpdateEpisodeDto {
  @IsOptional() @Type(() => Number) @IsInt() @Min(1) @Max(32767)
  episodeNumber?: number;
  @IsOptional() @Transform(trimmed) @IsString() @MinLength(1) @MaxLength(200)
  title?: string;
  @IsOptional() @Transform(trimmed) @IsString() @MinLength(1) @MaxLength(5000)
  synopsis?: string;
  @IsOptional() @Type(() => Number) @IsInt() @Min(1) @Max(32767)
  runtimeMinutes?: number;
  @IsOptional() @IsISO8601({ strict: true }) availableFrom?: string;
  @IsOptional() @IsISO8601({ strict: true }) availableUntil?: string;
}

export class AdminArtworkParamsDto extends AdminTitleIdDto {
  @Transform(({ value }) =>
    typeof value === 'string' ? value.toUpperCase() : value,
  )
  @IsIn(['POSTER', 'BACKDROP'])
  type!: 'POSTER' | 'BACKDROP';
}

export class CreateArtworkUploadSessionDto {
  @IsIn(['image/jpeg', 'image/png', 'image/webp'])
  mimeType!: 'image/jpeg' | 'image/png' | 'image/webp';

  @Type(() => Number)
  @IsInt()
  @Min(1)
  @Max(10 * 1024 * 1024)
  fileSizeBytes!: number;
}

export class CompleteArtworkUploadDto {
  @Transform(trimmed)
  @IsString()
  @MinLength(1)
  @MaxLength(500)
  storageKey!: string;
}

export class CreateCatalogueTitleDto {
  @IsIn(['MOVIE', 'SERIES'])
  kind!: 'MOVIE' | 'SERIES';

  @Transform(trimmed) @IsString() @MinLength(1) @MaxLength(200)
  title!: string;

  @Transform(trimmed) @IsString() @MinLength(1) @MaxLength(5000)
  synopsis!: string;

  @Type(() => Number) @IsInt() @Min(1888) @Max(2200)
  releaseYear!: number;

  @Transform(trimmed) @IsString() @MinLength(1) @MaxLength(16)
  maturityRating!: string;

  @IsOptional() @Type(() => Number) @IsInt() @Min(1) @Max(32767)
  runtimeMinutes?: number;

  @IsOptional() @IsArray() @ArrayMaxSize(12)
  @Transform(({ value }) => Array.isArray(value) ? value.map((item) => String(item).trim()).filter(Boolean) : value)
  @IsString({ each: true }) @MaxLength(80, { each: true })
  genres?: string[];
}

export class UpdateCatalogueMetadataDto {
  @IsOptional() @Transform(trimmed) @IsString() @MaxLength(200) title?: string;
  @IsOptional() @Transform(trimmed) @IsString() @MaxLength(5000) synopsis?: string;
  @IsOptional() @Type(() => Number) @IsInt() @Min(1888) @Max(2200) releaseYear?: number;
  @IsOptional() @Transform(trimmed) @IsString() @MaxLength(16) maturityRating?: string;
  @IsOptional() @Type(() => Number) @IsInt() @Min(1) @Max(32767) runtimeMinutes?: number;
  @IsOptional() @IsArray() @ArrayMaxSize(12)
  @Transform(({ value }) => Array.isArray(value) ? value.map((item) => String(item).trim()).filter(Boolean) : value)
  @IsString({ each: true }) @MaxLength(80, { each: true }) genres?: string[];
  @IsOptional() @IsISO8601({ strict: true }) availableFrom?: string;
  @IsOptional() @IsISO8601({ strict: true }) availableUntil?: string;
}

export class UpdateComingSoonDto {
  @IsBoolean()
  enabled!: boolean;

  @IsOptional()
  @IsISO8601({ strict: true })
  expectedReleaseAt?: string | null;

  @IsOptional()
  @Transform(trimmed)
  @IsString()
  @MaxLength(200)
  message?: string | null;
}

export class UpsertRightsEvidenceDto {
  @Transform(trimmed) @IsString() @MaxLength(200) licensor!: string;
  @Transform(trimmed) @IsString() @MaxLength(160) licenceType!: string;
  @IsArray() @ArrayMinSize(1) @ArrayMaxSize(250)
  @Transform(({ value }) => Array.isArray(value) ? value.map((item) => String(item).trim().toUpperCase()) : value)
  @IsString({ each: true }) @MaxLength(32, { each: true })
  permittedTerritories!: string[];
  @IsISO8601({ strict: true }) validFrom!: string;
  @IsOptional() @IsISO8601({ strict: true }) validUntil?: string;
  @Transform(trimmed) @IsString() @MaxLength(500) evidenceRef!: string;
  @IsOptional() @Transform(trimmed) @IsString() @MaxLength(5000) notes?: string;
}

export class ReviewDecisionDto {
  @IsUUID() evidenceId!: string;
  @IsOptional() @Transform(trimmed) @IsString() @MaxLength(1000) reason?: string;
}

export class AdminIngestionIdDto {
  @IsUUID()
  ingestionId!: string;
}

export class AdminCaptionTrackParamsDto extends AdminTitleIdDto {
  @IsUUID()
  captionTrackId!: string;
}

export class AdminEpisodeCaptionTrackParamsDto extends AdminEpisodeParamsDto {
  @IsUUID()
  captionTrackId!: string;
}

export class CreateCaptionUploadSessionDto {
  @Transform(trimmed)
  @IsString()
  @MaxLength(255)
  fileName!: string;

  @Transform(({ value }) =>
    typeof value === 'string' ? value.trim().toLowerCase() : value,
  )
  @IsIn(['en', 'fr', 'es', 'pt', 'ar', 'de'])
  languageCode!: 'en' | 'fr' | 'es' | 'pt' | 'ar' | 'de';

  @IsIn(['text/vtt', 'application/x-subrip'])
  mimeType!: 'text/vtt' | 'application/x-subrip';

  @Type(() => Number)
  @IsInt()
  @Min(1)
  @Max(2 * 1024 * 1024)
  fileSizeBytes!: number;
}
