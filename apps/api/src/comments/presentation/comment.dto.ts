import { Transform, Type } from 'class-transformer';
import {
  IsBoolean,
  IsIn,
  IsInt,
  IsOptional,
  IsString,
  IsUUID,
  Max,
  MaxLength,
  Min,
  MinLength,
  ValidateNested,
} from 'class-validator';

const trimmed = ({ value }: { value: unknown }) =>
  typeof value === 'string' ? value.trim() : value;
const upperCase = ({ value }: { value: unknown }) =>
  typeof value === 'string' ? value.trim().toUpperCase() : value;

export class MovieCommentParamsDto {
  @IsUUID()
  titleId!: string;
}

export class EpisodeCommentParamsDto {
  @IsUUID()
  episodeId!: string;
}

export class CommentParamsDto {
  @IsUUID()
  commentId!: string;
}

export class CommentPageDto {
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

export class TopLevelCommentPageDto extends CommentPageDto {
  @IsOptional()
  @Transform(upperCase)
  @IsIn(['NEWEST', 'TOP'])
  sort: 'NEWEST' | 'TOP' = 'NEWEST';
}

export class ReplyPageDto extends CommentPageDto {
  override limit = 10;
}

export class CommentMediaDto {
  @Transform(upperCase)
  @IsIn(['GIF', 'STICKER'])
  type!: 'GIF' | 'STICKER';

  @Transform(upperCase)
  @IsIn(['TENOR', 'TOBY_TV'])
  provider!: 'TENOR' | 'TOBY_TV';

  @Transform(trimmed)
  @IsString()
  @MinLength(1)
  @MaxLength(128)
  mediaId!: string;
}

export class CommentContentDto {
  @IsOptional()
  @Transform(trimmed)
  @IsString()
  @MaxLength(2000)
  body?: string;

  @IsOptional()
  @ValidateNested()
  @Type(() => CommentMediaDto)
  media?: CommentMediaDto;
}

export class CommentEditDto {
  @IsOptional()
  @Transform(trimmed)
  @IsString()
  @MaxLength(2000)
  body?: string;

  @IsOptional()
  @IsBoolean()
  removeMedia = false;
}

export class CommentReportDto {
  @Transform(upperCase)
  @IsIn([
    'SPAM',
    'HARASSMENT',
    'HATE_ABUSE',
    'SEXUAL_INAPPROPRIATE',
    'OTHER',
  ])
  reason!:
    | 'SPAM'
    | 'HARASSMENT'
    | 'HATE_ABUSE'
    | 'SEXUAL_INAPPROPRIATE'
    | 'OTHER';
}
