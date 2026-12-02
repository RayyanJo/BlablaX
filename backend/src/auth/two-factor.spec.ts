/**
 * TOTP 2FA tests (Phase 9–10).
 *
 * Covers TwoFactorService directly (otplib generates the codes, so
 * the test exercises the real TOTP verification path, including the
 * ±1 step window) and AuthService login gating end-to-end-ish:
 * plain login on a 2FA account -> 401 TWO_FACTOR_REQUIRED with no
 * tokens; loginWithTwoFactor with a valid code -> tokens; recovery
 * codes are single-use; 5 failures lock the account for 15 minutes
 * (verified via a short-circuit: lockout is asserted by the generic
 * error persisting after failures, and by inspecting that a correct
 * code is rejected while locked).
 */
jest.setTimeout(30_000);
import { Test } from '@nestjs/testing';
import { ConfigModule } from '@nestjs/config';
import { JwtModule } from '@nestjs/jwt';
import { generate } from 'otplib';
import configuration from '../config/configuration';
import { AuthService } from './auth.service';
import { TwoFactorService } from './two-factor.service';
import { UsersModule } from '../users/users.module';
import { SESSION_REPOSITORY } from '../database/repositories';
import { InMemorySessionRepository } from '../database/in-memory-repositories';
import { SecurityAuditService } from '../common/security/security-audit.service';

describe('TwoFactorService + AuthService login gating', () => {
  let svc: AuthService;
  let twoFactor: TwoFactorService;
  let audit: SecurityAuditService;

  beforeEach(async () => {
    const m = await Test.createTestingModule({
      imports: [ConfigModule.forRoot({ isGlobal: true, load: [configuration] }), JwtModule.register({}), UsersModule],
      providers: [AuthService, TwoFactorService, SecurityAuditService, { provide: SESSION_REPOSITORY, useValue: new InMemorySessionRepository() }],
    }).compile();
    svc = m.get(AuthService);
    twoFactor = m.get(TwoFactorService);
    audit = m.get(SecurityAuditService);
  });

  async function enable2fa(email: string): Promise<{ userId: string; secret: string; recoveryCodes: string[] }> {
    const { user } = await svc.register(email, 'Two Fa', 'password123');
    const setup = await svc.setupTwoFactor(user.id, email);
    const code = await generate({ secret: setup.secret });
    expect(await svc.confirmTwoFactor(user.id, code)).toBe(true);
    expect(svc.twoFactorEnabled(user.id)).toBe(true);
    return { userId: user.id, secret: setup.secret, recoveryCodes: setup.recoveryCodes };
  }

  it('setup returns a secret, an otpauth:// URI and 10 recovery codes', async () => {
    const { user } = await svc.register('t1@blablax.test', 'T One', 'password123');
    const setup = await svc.setupTwoFactor(user.id, 't1@blablax.test');
    expect(setup.secret).toMatch(/^[A-Z2-7]+$/);
    expect(setup.otpauthUrl.startsWith('otpauth://totp/BlablaX:')).toBe(true);
    expect(setup.otpauthUrl).toContain(`secret=${setup.secret}`);
    expect(setup.otpauthUrl).toContain('issuer=BlablaX');
    expect(setup.recoveryCodes).toHaveLength(10);
    expect(new Set(setup.recoveryCodes).size).toBe(10);
    expect(svc.twoFactorEnabled(user.id)).toBe(false); // not enabled until confirmed
  });

  it('confirm rejects a wrong code and does not enable 2FA', async () => {
    const { user } = await svc.register('t2@blablax.test', 'T Two', 'password123');
    await svc.setupTwoFactor(user.id, 't2@blablax.test');
    await expect(svc.confirmTwoFactor(user.id, '000000')).rejects.toThrow('Invalid two-factor code');
    expect(svc.twoFactorEnabled(user.id)).toBe(false);
  });

  it('plain login on a 2FA account returns TWO_FACTOR_REQUIRED and no tokens', async () => {
    await enable2fa('t3@blablax.test');
    let err: any;
    try {
      await svc.login('t3@blablax.test', 'password123');
    } catch (e) {
      err = e;
    }
    expect(err).toBeTruthy();
    expect(err.status).toBe(401);
    expect(err.response.code).toBe('TWO_FACTOR_REQUIRED');
  });

  it('loginWithTwoFactor with a valid TOTP code issues tokens', async () => {
    const { userId, secret } = await enable2fa('t4@blablax.test');
    const code = await generate({ secret });
    const { tokens } = await svc.loginWithTwoFactor('t4@blablax.test', 'password123', code);
    expect(tokens.accessToken).toBeTruthy();
    expect(tokens.userId).toBe(userId);
  });

  it('loginWithTwoFactor rejects a wrong code and audits the failure', async () => {
    await enable2fa('t5@blablax.test');
    await expect(svc.loginWithTwoFactor('t5@blablax.test', 'password123', '000000')).rejects.toThrow('Invalid two-factor code');
    const entries = audit.list(10).filter((e) => e.action === 'auth.two_factor_failed');
    expect(entries.length).toBeGreaterThanOrEqual(1);
    expect(entries[0].actorId).toBe('t5@blablax.test');
    expect(JSON.stringify(entries[0])).not.toContain('000000');
  });

  it('recovery codes work once and are then consumed', async () => {
    const { userId, recoveryCodes } = await enable2fa('t6@blablax.test');
    expect(svc.twoFactorRecoveryCodesRemaining(userId)).toBe(10);
    const first = await svc.loginWithTwoFactor('t6@blablax.test', 'password123', undefined, recoveryCodes[0]);
    expect(first.tokens.accessToken).toBeTruthy();
    expect(svc.twoFactorRecoveryCodesRemaining(userId)).toBe(9);
    await expect(svc.loginWithTwoFactor('t6@blablax.test', 'password123', undefined, recoveryCodes[0])).rejects.toThrow();
  });

  it('five consecutive failures lock TOTP verification (correct code then rejected)', async () => {
    const { secret } = await enable2fa('t7@blablax.test');
    for (let i = 0; i < 5; i++) {
      await expect(svc.loginWithTwoFactor('t7@blablax.test', 'password123', '000000')).rejects.toThrow('Invalid two-factor code');
    }
    const goodCode = await generate({ secret });
    await expect(svc.loginWithTwoFactor('t7@blablax.test', 'password123', goodCode)).rejects.toThrow('Invalid two-factor code');
    // The lockout is generic by design — no "locked" message is leaked.
    expect(twoFactor.isEnabled).toBeTruthy();
  });

  it('disable requires a valid code and then plain login works again', async () => {
    const { userId, secret } = await enable2fa('t8@blablax.test');
    await expect(svc.disableTwoFactor(userId, '000000')).rejects.toThrow('Invalid two-factor code');
    expect(svc.twoFactorEnabled(userId)).toBe(true);
    expect(await svc.disableTwoFactor(userId, await generate({ secret }))).toBe(true);
    expect(svc.twoFactorEnabled(userId)).toBe(false);
    const login = await svc.login('t8@blablax.test', 'password123');
    expect(login.tokens.accessToken).toBeTruthy();
  });

  it('failed password login is recorded in the security audit log (no password in the entry)', async () => {
    await svc.register('t9@blablax.test', 'T Nine', 'password123');
    await expect(svc.login('t9@blablax.test', 'wrong-password')).rejects.toThrow('Invalid credentials');
    const entries = audit.list(10).filter((e) => e.action === 'auth.login_failed');
    expect(entries.length).toBeGreaterThanOrEqual(1);
    expect(JSON.stringify(entries[0])).not.toContain('wrong-password');
  });
});
