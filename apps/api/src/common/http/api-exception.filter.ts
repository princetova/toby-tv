import {
  ArgumentsHost,
  Catch,
  ExceptionFilter,
  HttpException,
  HttpStatus,
  Logger,
} from '@nestjs/common';
import type { Request, Response } from 'express';

interface ExceptionBody {
  readonly code?: string;
  readonly message?: string | string[];
  readonly details?: readonly unknown[];
}

@Catch()
export class ApiExceptionFilter implements ExceptionFilter {
  private readonly logger = new Logger(ApiExceptionFilter.name);

  catch(exception: unknown, host: ArgumentsHost): void {
    const context = host.switchToHttp();
    const request = context.getRequest<Request>();
    const response = context.getResponse<Response>();
    const isHttpException = exception instanceof HttpException;
    const status = isHttpException
      ? exception.getStatus()
      : HttpStatus.INTERNAL_SERVER_ERROR;
    const rawBody = isHttpException ? exception.getResponse() : undefined;
    const body =
      typeof rawBody === 'object' && rawBody !== null
        ? (rawBody as ExceptionBody)
        : undefined;

    if (!isHttpException) {
      this.logger.error(
        JSON.stringify({
          category: 'UNHANDLED_ERROR',
          method: request.method,
          path: request.path,
          status,
          requestId: request.id,
        }),
      );
    }

    const fallbackCode =
      status === HttpStatus.TOO_MANY_REQUESTS
        ? 'RATE_LIMITED'
        : status === HttpStatus.UNAUTHORIZED
          ? 'UNAUTHORIZED'
          : status >= 500
            ? 'INTERNAL_ERROR'
            : 'REQUEST_FAILED';
    const rawMessage = body?.message;
    const message = Array.isArray(rawMessage)
      ? 'The request could not be processed.'
      : (rawMessage ??
        (status >= 500
          ? 'An unexpected error occurred.'
          : 'The request could not be processed.'));

    response.status(status).json({
      error: {
        code: body?.code ?? fallbackCode,
        message,
        details: body?.details ?? (Array.isArray(rawMessage) ? rawMessage : []),
        requestId: request.id,
      },
    });
  }
}
