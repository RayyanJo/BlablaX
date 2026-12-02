import { NestFactory } from '@nestjs/core';
import { Logger } from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { DocumentBuilder, SwaggerModule } from '@nestjs/swagger';
import { AppModule } from './app.module';
import { StructuredLogger } from './common/logger/structured-logger';
import { applyAppSetup } from './config/app-setup';
import { MetricsService } from './common/observability/metrics.service';
import { GlobalRateLimitGuard } from './common/security/rate-limit.guard';

async function bootstrap() {
  const app = await NestFactory.create(AppModule, { logger: new StructuredLogger() });
  const config = app.get(ConfigService);
  // Loud persistence-mode warning (Phase 3–4): without DATABASE_URL /
  // REDIS_URL the app runs on in-memory stores and data does not survive
  // a restart. /health reports the same state (db: unreachable,
  // redis: not_configured). This is a boot log, not a crash: the app
  // still serves traffic, but nothing it stores is durable.
  const bootLogger = new Logger('Bootstrap');
  if (!config.get<string>('databaseUrl')) bootLogger.warn('PERSISTENCE WARNING: DATABASE_URL is not set — using IN-MEMORY repositories (users, conversations, messages, sessions, media metadata, AI usage). ALL DATA IS LOST ON RESTART. Set DATABASE_URL and run `npm run migrate` for Postgres persistence.');
  else bootLogger.log('Persistence: Postgres repositories active (DATABASE_URL is set).');
  if (!config.get<string>('redisUrl')) bootLogger.warn('PERSISTENCE WARNING: REDIS_URL is not set — presence and the offline message queue are IN-MEMORY ONLY (process-local, lost on restart, not shared across instances). Set REDIS_URL for Redis-backed presence/queue.');
  else bootLogger.log('Persistence: Redis presence + offline queue active (REDIS_URL is set).');
  if (!config.get<string>('livekit.url') || !config.get<string>('livekit.apiKey') || !config.get<string>('livekit.apiSecret')) bootLogger.warn('CALLS: LiveKit is not configured (LIVEKIT_URL / LIVEKIT_API_KEY / LIVEKIT_API_SECRET unset) — call state is tracked but join refuses with 503 (no media token can be issued).');
  if (!config.get<string>('push.fcmServiceAccountJson') && !config.get<string>('push.apnsKeyId')) bootLogger.warn('PUSH: no FCM/APNs credentials configured — push sends refuse with 503 (interface-only).');
  if (!config.get<string>('twoFactorEncryptionKey')) bootLogger.warn('2FA: TWO_FACTOR_ENCRYPTION_KEY is not set — TOTP secrets use an ephemeral per-process key and are unrecoverable after a restart.');
  // Helmet + CORS allow-list + body limits + ValidationPipe + global
  // rate-limit backstop + logging/metrics: see config/app-setup.ts.
  // The security spec boots the same function, so prod == tested.
  applyAppSetup(app, { metrics: app.get(MetricsService), rateLimitGuard: new GlobalRateLimitGuard() });
  const swagger = new DocumentBuilder().setTitle('BlablaX API').setDescription('Messaging + AI ecosystem — Phase 1 skeleton').setVersion('0.1.0').addBearerAuth().build();
  SwaggerModule.setup('api/docs', app, SwaggerModule.createDocument(app, swagger));
  const port = config.get<number>('port') || 3000;
  await app.listen(port);
  // eslint-disable-next-line no-console
  console.log(JSON.stringify({ ts: new Date().toISOString(), level: 'info', msg: `blablax-backend listening on ${port}` }));
}
bootstrap();
