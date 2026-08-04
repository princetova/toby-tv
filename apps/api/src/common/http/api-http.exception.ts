import { HttpException, type HttpStatus } from '@nestjs/common';

export class ApiHttpException extends HttpException {
  constructor(
    readonly code: string,
    message: string,
    status: HttpStatus,
    readonly details: readonly unknown[] = [],
  ) {
    super({ code, message, details }, status);
  }
}
