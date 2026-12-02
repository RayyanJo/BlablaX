/**
 * Shared helpers for HTTP (supertest) specs (Phase 5–8).
 *
 * Boots the real AppModule with in-memory repositories (no DATABASE_URL
 * / REDIS_URL in the test env) and the production global prefix
 * (`/api/v1`) + ValidationPipe, so specs exercise the same routing and
 * guards as the running app. No live DB, Redis, S3, or AI provider is
 * used; provider keys are expected to be unset (chat attempts fail with
 * a clear provider error, never a fake reply).
 *
 * Timeout: booting the full app + bcrypt password hashing is slow on
 * this VM's shared CPU (a cold boot can take >5 s under parallel Jest
 * workers), so HTTP specs get a 30 s timeout instead of Jest's 5 s
 * default. This is a test-harness setting, not an app behaviour.
 */
jest.setTimeout(30_000);
import { INestApplication, ValidationPipe } from '@nestjs/common';
import { Test } from '@nestjs/testing';
import request = require('supertest');
import { AppModule } from './app.module';
import { AuthService } from './auth/auth.service';
import { UsersService } from './users/users.service';

export interface TestApp {
  app: INestApplication;
  auth: AuthService;
  users: UsersService;
}

export async function createTestApp(): Promise<TestApp> {
  const moduleRef = await Test.createTestingModule({ imports: [AppModule] }).compile();
  const app = moduleRef.createNestApplication();
  app.setGlobalPrefix('api/v1');
  app.useGlobalPipes(new ValidationPipe({ whitelist: true, forbidNonWhitelisted: true, transform: true }));
  await app.init();
  return { app, auth: app.get(AuthService), users: app.get(UsersService) };
}

export async function closeTestApp(t: TestApp): Promise<void> {
  await t.app.close();
}

/** Register a user and return their access token + user record. */
export async function registerUser(
  t: TestApp,
  email: string,
  displayName = 'Test User',
  password = 'password123',
): Promise<{ userId: string; email: string; token: string }> {
  const { user, tokens } = await t.auth.register(email, displayName, password);
  return { userId: user.id, email: user.email, token: tokens.accessToken };
}

/** Register a user, promote them to `role`, and return a fresh token (the role lives in the token). */
export async function registerWithRole(
  t: TestApp,
  email: string,
  role: 'admin' | 'moderator',
  displayName = 'Privileged User',
): Promise<{ userId: string; email: string; token: string }> {
  const { user } = await t.auth.register(email, displayName, 'password123');
  await t.users.setRole(user.id, role);
  const login = await t.auth.login(email, 'password123');
  return { userId: user.id, email: user.email, token: login.tokens.accessToken };
}

export function http(t: TestApp) {
  return request(t.app.getHttpServer());
}
