import { IsIn, IsOptional, IsUUID } from 'class-validator';

import type { DownloadQuality } from '../domain/download.models.js';

export class CreateDownloadSessionDto {
  @IsOptional()
  @IsUUID()
  titleId?: string;

  @IsOptional()
  @IsUUID()
  episodeId?: string;

  @IsIn(['DATA_SAVER', '480P', '720P'])
  quality!: DownloadQuality;
}
