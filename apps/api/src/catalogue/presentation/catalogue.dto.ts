import { Transform, Type } from 'class-transformer';
import {
  IsIn,
  IsInt,
  IsOptional,
  IsString,
  Matches,
  Max,
  MaxLength,
  Min,
  IsUUID,
} from 'class-validator';

const lowerCase = ({ value }: { value: unknown }) =>
  typeof value === 'string' ? value.trim().toLowerCase() : value;
const slugPattern = /^[a-z0-9]+(?:-[a-z0-9]+)*$/;

export class BrowseCatalogueDto {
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

export class CatalogueTitleIdDto {
  @IsUUID()
  titleId!: string;
}

export class CatalogueSlugDto {
  @Transform(lowerCase)
  @Matches(slugPattern)
  @MaxLength(220)
  slug!: string;
}

export class CatalogueSeasonDto extends CatalogueSlugDto {
  @Type(() => Number)
  @IsInt()
  @Min(1)
  @Max(32767)
  seasonNumber!: number;
}

export class CatalogueEpisodeDto extends CatalogueSeasonDto {
  @Type(() => Number)
  @IsInt()
  @Min(1)
  @Max(32767)
  episodeNumber!: number;
}
