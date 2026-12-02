/**
 * BlablaX — shared HTTP app setup (Phase 9–10).
 *
 * The production bootstrap (main.ts) and the security spec use this
 * one function so the tested configuration IS the shipped
 * configuration. It applies, in order:
 *   1. `x-powered-by` disabled (Express fingerprinting).
 *   2. Helmet security headers (default policy).
 *   3. CORS allow-list from CORS_ORIGINS (config `corsOrigins`);
 *      credentials allowed. No wildcard origin.
 *   4. JSON / URL-encoded body limits (1 MB) — oversized bodies are
 *      rejected before they reach a controller.
 *   5. Global ValidationPipe (whitelist + forbidNonWhitelisted +
 *      transform) — unknown / extra fields are rejected with 400.
 *   6. Global exception filter (no stack traces / internals leak).
 *   7. Global LoggingInterceptor (+ metrics when supplied).
 *   8. Global rate-limit backstop (600 req/min/IP) when supplied.
 *   9. Global `/api/v1` prefix.
 *
 * Guards that are per-controller (AuthRateLimitGuard on
 * AuthController, AiRateLimitGuard on AiController, JwtAuthGuard /
 * RolesGuard) are NOT applied here — they live on the controllers.
 */
import { INestApplication, ValidationPipe } from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { json, urlencoded } from 'express';
import helmet from 'helmet';
import { AllExceptionsFilter } from '../common/filters/http-exception.filter';
import { LoggingInterceptor } from '../common/interceptors/logging.interceptor';
import { MetricsService } from '../common/observability/metrics.service';
import { GlobalRateLimitGuard } from '../common/security/rate-limit.guard';

export function applyAppSetup(
  app: INestApplication,
  opts: { metrics?: MetricsService; rateLimitGuard?: GlobalRateLimitGuard } = {},
): void {
  const config = app.get(ConfigService);
  const httpAdapter: any = app.getHttpAdapter?.();
  httpAdapter?.getInstance?.()?.disable?.('x-powered-by');
  app.use(helmet());
  app.enableCors({ origin: config.get<string[]>('corsOrigins'), credentials: true });
  app.use(json({ limit: '1mb' }));
  app.use(urlencoded({ limit: '1mb', extended: true }));
  app.useGlobalPipes(new ValidationPipe({ whitelist: true, forbidNonWhitelisted: true, transform: true }));
  app.useGlobalFilters(new AllExceptionsFilter());
  app.useGlobalInterceptors(new LoggingInterceptor(opts.metrics));
  if (opts.rateLimitGuard) app.useGlobalGuards(opts.rateLimitGuard);
  app.setGlobalPrefix('api/v1');
}
