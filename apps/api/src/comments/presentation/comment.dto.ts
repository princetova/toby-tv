import { Transform, Type } from 'class-transformer';
import {
  IsIn,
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
const upperCase = ({ value }: { value: unknown }) =>
  typeof value === 'string' ? value.trim().toUpperCase() : value;

export class MovieCommentParamsDto {
  @IsUUID()
  titleId!: string;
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

export class CommentBodyDto {
  @Transform(trimmed)
  @IsString()
  @MinLength(1)
  @MaxLength(2000)
  body!: string;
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
