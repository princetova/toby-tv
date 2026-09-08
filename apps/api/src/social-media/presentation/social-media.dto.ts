import { Type } from "class-transformer";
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
} from "class-validator";

export class SocialMediaPageDto {
  @IsOptional() @Type(() => Number) @IsInt() @Min(1) @Max(50) limit = 20;
  @IsOptional() @IsString() @MaxLength(512) cursor?: string;
}

export class GifSearchDto extends SocialMediaPageDto {
  @IsString() @MinLength(1) @MaxLength(80) query!: string;
}

export class StickerPackParamsDto {
  @IsUUID() packId!: string;
}

export class ResolveSocialMediaDto {
  @IsIn(["GIF", "STICKER"]) type!: "GIF" | "STICKER";
  @IsIn(["TENOR", "TOBY_TV"]) provider!: "TENOR" | "TOBY_TV";
  @IsString() @MinLength(1) @MaxLength(128) mediaId!: string;
}
