import { IsIn, IsOptional, IsUUID } from "class-validator";

export class CreatePlaybackSessionDto {
  @IsUUID()
  titleId!: string;

  @IsOptional()
  @IsUUID()
  episodeId?: string;

  @IsOptional()
  @IsIn(["AUTO", "DATA_SAVER", "480P", "720P", "1080P"])
  quality?: "AUTO" | "DATA_SAVER" | "480P" | "720P" | "1080P";

  @IsOptional()
  @IsUUID()
  subtitleTrackId?: string;
}
