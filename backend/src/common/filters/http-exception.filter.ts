import { ArgumentsHost, Catch, ExceptionFilter, HttpException, HttpStatus, Logger } from '@nestjs/common';
@Catch()
export class AllExceptionsFilter implements ExceptionFilter {
  private readonly logger = new Logger(AllExceptionsFilter.name);
  catch(exception: unknown, host: ArgumentsHost) {
    const ctx = host.switchToHttp();
    const res = ctx.getResponse();
    const req = ctx.getRequest();
    const { status, body } = this.toStatusAndBody(exception);
    this.logger.error(`${req.method} ${req.url} -> ${status} ${JSON.stringify(body)}`);
    res.status(status).json({ statusCode: status, timestamp: new Date().toISOString(), path: req.url, message: typeof body === 'string' ? body : (body as Record<string, unknown>).message || body, error: typeof body === 'object' ? (body as Record<string, unknown>).error : undefined });
  }

  /**
   * Maps an exception to an HTTP status + body. HttpExceptions keep
   * their own status. Two non-Nest errors need explicit mapping
   * (Phase 9–10): body-parser errors from the 1 MB request-size
   * limit — `entity.too.large` (413) and malformed JSON
   * `entity.parse.failed` (400) — would otherwise surface as 500
   * even though the request was correctly rejected.
   */
  private toStatusAndBody(exception: unknown): { status: number; body: unknown } {
    if (exception instanceof HttpException) {
      return { status: exception.getStatus(), body: exception.getResponse() };
    }
    const err = exception as { type?: string; status?: number; message?: string };
    if (err?.type === 'entity.too.large') {
      return { status: HttpStatus.PAYLOAD_TOO_LARGE, body: 'Request body too large' };
    }
    if (err?.type === 'entity.parse.failed') {
      return { status: HttpStatus.BAD_REQUEST, body: 'Malformed JSON in request body' };
    }
    if (typeof err?.status === 'number' && err.status >= 400 && err.status < 600) {
      return { status: err.status, body: err.message || 'Request failed' };
    }
    return { status: HttpStatus.INTERNAL_SERVER_ERROR, body: 'Internal server error' };
  }
}
