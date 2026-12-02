jest.setTimeout(30_000);
import { Test } from '@nestjs/testing';
import { ConfigModule } from '@nestjs/config';
import { JwtModule } from '@nestjs/jwt';
import configuration from '../config/configuration';
import { AuthService } from './auth.service';
import { TwoFactorService } from './two-factor.service';
import { UsersModule } from '../users/users.module';
import { SESSION_REPOSITORY } from '../database/repositories';
import { InMemorySessionRepository } from '../database/in-memory-repositories';

/**
 * Google sign-in (POST /auth/google via AuthService.loginWithGoogle).
 * The tokeninfo HTTP call is mocked at global fetch — no real Google
 * request is made. Tests run against the in-memory user repository
 * (no DATABASE_URL in this environment).
 */
const CLIENT_ID = 'test-web-client.apps.googleusercontent.com';

function validInfo(over: Record<string, unknown> = {}): Record<string, unknown> {
  return {
    iss: 'https://accounts.google.com',
    aud: CLIENT_ID,
    sub: 'google-sub-123',
    email: 'gail@example.com',
    email_verified: 'true',
    name: 'Gail Google',
    exp: Math.floor(Date.now() / 1000) + 3600,
    ...over,
  };
}

function mockTokeninfo(info: unknown, ok = true, status = 200): void {
  jest.spyOn(globalThis, 'fetch').mockResolvedValue(
    { ok, status, json: async () => info } as unknown as Response,
  );
}

describe('AuthService.loginWithGoogle', () => {
  let svc: AuthService;

  beforeEach(async () => {
    process.env.GOOGLE_CLIENT_ID = CLIENT_ID;
    const m = await Test.createTestingModule({
      imports: [
        ConfigModule.forRoot({ isGlobal: true, load: [configuration] }),
        JwtModule.register({}),
        UsersModule,
      ],
      providers: [
        AuthService,
        TwoFactorService,
        { provide: SESSION_REPOSITORY, useValue: new InMemorySessionRepository() },
      ],
    }).compile();
    svc = m.get(AuthService);
  });

  afterEach(() => {
    jest.restoreAllMocks();
    delete process.env.GOOGLE_CLIENT_ID;
  });

  it('creates a Google user and issues tokens', async () => {
    mockTokeninfo(validInfo());
    const { user, tokens } = await svc.loginWithGoogle('id-token');
    expect(user.email).toBe('gail@example.com');
    expect(user.displayName).toBe('Gail Google');
    expect(tokens.accessToken).toBeTruthy();
    expect(tokens.refreshToken).toBeTruthy();
  });

  it('returns the same user on a second Google login (no duplicate)', async () => {
    mockTokeninfo(validInfo());
    const first = await svc.loginWithGoogle('id-token');
    mockTokeninfo(validInfo());
    const second = await svc.loginWithGoogle('id-token');
    expect(second.user.id).toBe(first.user.id);
    expect(second.user.email).toBe('gail@example.com');
  });

  it('links Google to an existing email account (password login keeps working)', async () => {
    await svc.register('gail@example.com', 'Gail', 'password123');
    mockTokeninfo(validInfo());
    const { user } = await svc.loginWithGoogle('id-token');
    expect(user.email).toBe('gail@example.com');
    const plain = await svc.login('gail@example.com', 'password123');
    expect(plain.user.id).toBe(user.id);
  });

  it('rejects an unverified email', async () => {
    mockTokeninfo(validInfo({ email_verified: 'false' }));
    await expect(svc.loginWithGoogle('id-token')).rejects.toThrow('Invalid Google token');
  });

  it('rejects a wrong audience', async () => {
    mockTokeninfo(validInfo({ aud: 'other.apps.googleusercontent.com' }));
    await expect(svc.loginWithGoogle('id-token')).rejects.toThrow('Invalid Google token');
  });

  it('rejects a wrong issuer', async () => {
    mockTokeninfo(validInfo({ iss: 'https://evil.example.com' }));
    await expect(svc.loginWithGoogle('id-token')).rejects.toThrow('Invalid Google token');
  });

  it('rejects a token Google refuses (tokeninfo 400)', async () => {
    mockTokeninfo({ error: 'invalid_token' }, false, 400);
    await expect(svc.loginWithGoogle('bad-token')).rejects.toThrow('Invalid Google token');
  });

  it('fails closed with 503 when GOOGLE_CLIENT_ID is not set', async () => {
    delete process.env.GOOGLE_CLIENT_ID;
    const m = await Test.createTestingModule({
      imports: [
        ConfigModule.forRoot({ isGlobal: true, load: [configuration] }),
        JwtModule.register({}),
        UsersModule,
      ],
      providers: [
        AuthService,
        TwoFactorService,
        { provide: SESSION_REPOSITORY, useValue: new InMemorySessionRepository() },
      ],
    }).compile();
    const unconfigured = m.get(AuthService);
    await expect(unconfigured.loginWithGoogle('id-token')).rejects.toThrow(
      'GOOGLE_CLIENT_ID',
    );
  });

  it('a Google-only account cannot log in with a password', async () => {
    mockTokeninfo(validInfo());
    await svc.loginWithGoogle('id-token');
    await expect(svc.login('gail@example.com', 'anything')).rejects.toThrow(
      'Invalid credentials',
    );
  });
});
