import { Controller, Headers, Post, Req } from '@nestjs/common';
import type { RawBodyRequest } from '@nestjs/common';
import type { Request } from 'express';

import { MediaIngestionService } from '../application/media-ingestion.service.js';

@Controller('mux/webhooks')
export class MuxWebhookController {
  constructor(private readonly ingestion: MediaIngestionService) {}

  @Post()
  accept(
    @Req() request: RawBodyRequest<Request>,
    @Headers('mux-signature') signature: string | undefined,
  ) {
    return this.ingestion.acceptWebhook(request.rawBody ?? Buffer.alloc(0), signature);
  }
}
