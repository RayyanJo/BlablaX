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
describe('AuthService', () => {
  let svc: AuthService;
  beforeEach(async () => { const m = await Test.createTestingModule({ imports: [ConfigModule.forRoot({ isGlobal: true, load: [configuration] }), JwtModule.register({}), UsersModule], providers: [AuthService, TwoFactorService, { provide: SESSION_REPOSITORY, useValue: new InMemorySessionRepository() }] }).compile(); svc = m.get(AuthService); });
  it('registers, logs in, refreshes (rotating) and logs out', async () => {
    const { tokens } = await svc.register('a@blablax.test', 'Aya', 'password123');
    expect(tokens.accessToken).toBeTruthy();
    const login = await svc.login('a@blablax.test', 'password123');
    expect(login.user.email).toBe('a@blablax.test');
    const rotated = await svc.refresh(login.tokens.refreshToken);
    expect(rotated.refreshToken).not.toBe(login.tokens.refreshToken);
    await expect(svc.refresh(login.tokens.refreshToken)).rejects.toThrow(); // old token revoked
    await svc.logout(rotated.refreshToken);
    await expect(svc.refresh(rotated.refreshToken)).rejects.toThrow();
  });
  it('rejects wrong password and duplicate registration', async () => {
    await svc.register('b@blablax.test', 'Bob', 'password123');
    await expect(svc.login('b@blablax.test', 'wrong')).rejects.toThrow();
    await expect(svc.register('b@blablax.test', 'Bob', 'password123')).rejects.toThrow();
  });
  it('2FA is implemented (Phase 9–10): setup returns a secret + otpauth URI, not a stub', async () => {
    const { user } = await svc.register('c@blablax.test', 'Cid', 'password123');
    const setup = await svc.setupTwoFactor(user.id, 'c@blablax.test');
    expect(setup.secret).toBeTruthy();
    expect(setup.otpauthUrl).toMatch(/^otpauth:\/\/totp\//);
    expect(setup.recoveryCodes).toHaveLength(10);
    expect(svc.twoFactorEnabled(user.id)).toBe(false);
  });
});
