import { IsOptional, IsUUID } from 'class-validator';

export class CreatePlaybackSessionDto {
  @IsUUID()
  titleId!: string;

  @IsOptional()
  @IsUUID()
  episodeId?: string;
}
