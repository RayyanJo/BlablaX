import { CallHandler, ExecutionContext, Injectable, Logger, NestInterceptor, Optional } from '@nestjs/common';
import { Observable } from 'rxjs';
import { tap } from 'rxjs/operators';
import { MetricsService } from '../observability/metrics.service';

/**
 * Structured request logging (pre-existing) + metrics counting
 * (Phase 9–10). The metrics service is optional: the interceptor is
 * also constructed manually without it in tests (test-utils.ts), where
 * counting is simply skipped. Counts requests by final HTTP status;
 * errors (>=400) also increment errorsTotal. Metrics failures never
 * fail the request.
 */
@Injectable()
export class LoggingInterceptor implements NestInterceptor {
  private readonly logger = new Logger(LoggingInterceptor.name);
  constructor(@Optional() private readonly metrics?: MetricsService) {}
  intercept(context: ExecutionContext, next: CallHandler): Observable<unknown> {
    const ctxType = context.getType();
    if (ctxType !== 'http') return next.handle();
    const req = context.switchToHttp().getRequest();
    const res = context.switchToHttp().getResponse();
    const started = Date.now();
    return next.handle().pipe(
      tap({
        next: () => {
          this.logger.log(`${req.method} ${req.url} ${Date.now() - started}ms`);
          this.metrics?.recordRequest(res?.statusCode ?? 200);
        },
        error: (err: any) => {
          const status = err?.status ?? err?.statusCode ?? 500;
          this.logger.log(`${req.method} ${req.url} ${Date.now() - started}ms -> ${status}`);
          this.metrics?.recordRequest(status);
        },
      }),
    );
  }
}
