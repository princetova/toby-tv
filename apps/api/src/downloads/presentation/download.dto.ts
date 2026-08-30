import { IsIn, IsUUID } from 'class-validator';

import type { DownloadQuality } from '../domain/download.models.js';

export class CreateDownloadSessionDto {
  @IsUUID()
  titleId!: string;

  @IsIn(['DATA_SAVER', '480P', '720P'])
  quality!: DownloadQuality;
}
