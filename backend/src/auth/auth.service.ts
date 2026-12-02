import { ConflictException, HttpException, HttpStatus, Inject, Injectable, NotImplementedException, Optional, UnauthorizedException } from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { JwtService } from '@nestjs/jwt';
import * as bcrypt from 'bcryptjs';
import { v4 as uuid } from 'uuid';
import { UsersService, UserRecord } from '../users/users.service';
import { SESSION_REPOSITORY, SessionRepository } from '../database/repositories';
/** Decoded payload of Google's tokeninfo response (only the fields we check). */
export interface GoogleTokenInfo { iss: string; aud: string; sub: string; email: string; email_verified?: boolean | string; name?: string; exp?: number | string; }
import { TwoFactorService, TwoFactorSetupResult } from './two-factor.service';
import { SecurityAuditService } from '../common/security/security-audit.service';
export interface TokenPair { accessToken: string; refreshToken: string; userId: string; }
export interface SessionRecord { id: string; userId: string; device?: string; createdAt: Date; lastSeenAt: Date; refreshTokenHash: string; }
/**
 * AuthService — users live in UsersService and refresh-token sessions in the
 * injected SessionRepository (Postgres `sessions` when DATABASE_URL is set —
 * one row per refresh token, hash only, never the raw token — otherwise the
 * clearly-labelled in-memory fallback, lost on restart).
 */
@Injectable()
export class AuthService {
  constructor(
    private readonly users: UsersService,
    private readonly jwt: JwtService,
    private readonly config: ConfigService,
    @Inject(SESSION_REPOSITORY) private readonly sessions: SessionRepository,
    @Optional() private readonly twoFactor?: TwoFactorService,
    @Optional() private readonly securityAudit?: SecurityAuditService,
  ) {}
  async register(email: string, displayName: string, password: string): Promise<{ user: UserRecord; tokens: TokenPair }> {
    if (await this.users.findByEmail(email)) throw new ConflictException('Email already registered');
    const passwordHash = await bcrypt.hash(password, 12);
    const user = await this.users.create({ email, displayName, passwordHash });
    return { user, tokens: await this.issueTokens(user, 'registration') };
  }
  /**
   * Login. When the account has 2FA enabled this throws 401 with code
   * TWO_FACTOR_REQUIRED and issues NO tokens (API_SPEC §8.5) — the
   * client must then call POST /auth/2fa/verify (loginWithTwoFactor).
   * Failed attempts are recorded in the security audit log (metadata
   * only: email + reason, never the password or a TOTP code).
   */
  async login(email: string, password: string, device?: string): Promise<{ user: UserRecord; tokens: TokenPair }> {
    const user = await this.validateCredentials(email, password);
    if (this.twoFactor?.isEnabled(user.id)) {
      throw new HttpException(
        { message: 'Two-factor authentication required', code: 'TWO_FACTOR_REQUIRED' },
        HttpStatus.UNAUTHORIZED,
      );
    }
    return { user, tokens: await this.issueTokens(user, device) };
  }
  /** Password + TOTP (or recovery code) login for 2FA-enabled accounts. */
  async loginWithTwoFactor(
    email: string,
    password: string,
    code?: string,
    recoveryCode?: string,
    device?: string,
  ): Promise<{ user: UserRecord; tokens: TokenPair }> {
    const user = await this.validateCredentials(email, password);
    if (!this.twoFactor) throw new NotImplementedException('Two-factor authentication is not wired in this deployment');
    if (!this.twoFactor.isEnabled(user.id)) {
      // Not a 2FA account: plain login semantics (no second factor to check).
      return { user, tokens: await this.issueTokens(user, device) };
    }
    let ok = false;
    if (code) {
      try {
        ok = await this.twoFactor.verify(user.id, code);
      } catch (err) {
        this.securityAudit?.append('auth.two_factor_failed', email, { reason: 'invalid_totp' });
        throw err;
      }
    } else if (recoveryCode) {
      ok = await this.twoFactor.verifyRecoveryCode(user.id, recoveryCode);
      if (!ok) {
        this.securityAudit?.append('auth.two_factor_failed', email, { reason: 'invalid_recovery_code' });
        throw new UnauthorizedException('Invalid two-factor code');
      }
    } else {
      throw new UnauthorizedException('Two-factor code required');
    }
    if (!ok) throw new UnauthorizedException('Invalid two-factor code');
    return { user, tokens: await this.issueTokens(user, device) };
  }
  /**
   * Google sign-in ("Continue with Google").
   * Verifies the Google ID token against Google's tokeninfo endpoint and
   * checks issuer, audience (the configured GOOGLE_CLIENT_ID) and that
   * the email is verified. Provisioning: existing Google `sub` wins,
   * then an existing account with the same email is linked to the Google
   * identity, otherwise a new Google account (role `user`, no password)
   * is created. Issues the same access+refresh pair as `login`.
   * Google's own authentication (including its 2FA) already verified the
   * user, so no app-level TOTP challenge is issued for Google sign-in.
   * Fails closed with 503 when GOOGLE_CLIENT_ID is not configured.
   */
  async loginWithGoogle(idToken: string): Promise<{ user: UserRecord; tokens: TokenPair }> {
    const clientId = this.config.get<string>('googleClientId');
    if (!clientId) {
      throw new HttpException(
        { message: 'Google sign-in is not configured (GOOGLE_CLIENT_ID is not set)', code: 'google_not_configured' },
        HttpStatus.SERVICE_UNAVAILABLE,
      );
    }
    const info = await this.verifyGoogleIdToken(idToken);
    if (info.iss !== 'accounts.google.com' && info.iss !== 'https://accounts.google.com') throw new UnauthorizedException('Invalid Google token');
    if (info.aud !== clientId) throw new UnauthorizedException('Invalid Google token');
    if (!(info.email_verified === true || info.email_verified === 'true')) throw new UnauthorizedException('Invalid Google token');
    if (!info.sub || !info.email) throw new UnauthorizedException('Invalid Google token');
    if (info.exp !== undefined && Number(info.exp) * 1000 < Date.now()) throw new UnauthorizedException('Invalid Google token');
    let user = await this.users.findByGoogleId(info.sub);
    if (!user) {
      user = await this.users.findByEmail(info.email);
      if (user) {
        const linked = await this.users.linkGoogleId(user.id, info.sub);
        if (linked) user = linked;
      }
    }
    if (!user) {
      const displayName = (info.name ?? '').trim() || info.email.split('@')[0];
      user = await this.users.create({ email: info.email, displayName, passwordHash: null, googleId: info.sub, provider: 'google' });
    }
    return { user, tokens: await this.issueTokens(user, 'google') };
  }
  /** Verifies a Google ID token via Google's tokeninfo endpoint (no SDK). */
  private async verifyGoogleIdToken(idToken: string): Promise<GoogleTokenInfo> {
    const url = `https://oauth2.googleapis.com/tokeninfo?id_token=${encodeURIComponent(idToken)}`;
    let res: Response;
    try {
      const controller = new AbortController();
      const timer = setTimeout(() => controller.abort(), 10_000);
      try { res = await fetch(url, { signal: controller.signal }); } finally { clearTimeout(timer); }
    } catch {
      throw new HttpException(
        { message: 'Could not verify the Google token', code: 'google_verification_failed' },
        HttpStatus.BAD_GATEWAY,
      );
    }
    if (!res.ok) throw new UnauthorizedException('Invalid Google token');
    return (await res.json()) as GoogleTokenInfo;
  }
  private async validateCredentials(email: string, password: string): Promise<UserRecord> {
    const user = await this.users.findByEmail(email);
    // Google-only accounts have a null passwordHash and can never log in
    // with a password — bcrypt.compare(null) would throw, so guard first.
    if (!user || !user.passwordHash || !(await bcrypt.compare(password, user.passwordHash))) {
      this.securityAudit?.append('auth.login_failed', email, {
        reason: user ? 'wrong_password' : 'unknown_account',
      });
      throw new UnauthorizedException('Invalid credentials');
    }
    return user;
  }
  async refresh(refreshToken: string): Promise<TokenPair> {
    let payload: { sub: string; jti: string };
    try { payload = this.jwt.verify(refreshToken, { secret: this.config.get('jwt.refreshSecret') }); } catch { throw new UnauthorizedException('Invalid refresh token'); }
    const session = await this.sessions.findById(payload.jti);
    if (!session || !(await bcrypt.compare(refreshToken, session.refreshTokenHash))) throw new UnauthorizedException('Refresh token revoked');
    const user = await this.users.findById(payload.sub);
    if (!user) throw new UnauthorizedException('User not found');
    await this.sessions.deleteById(payload.jti); // rotation: old refresh token is single-use
    return this.issueTokens(user, session.device);
  }
  async logout(refreshToken: string): Promise<void> {
    try { const p = this.jwt.verify(refreshToken, { secret: this.config.get('jwt.refreshSecret') }); await this.sessions.deleteById(p.jti); } catch { /* already invalid — logout is idempotent */ }
  }
  async listSessions(userId: string): Promise<Omit<SessionRecord, 'refreshTokenHash'>[]> {
    const rows = await this.sessions.listByUser(userId);
    return rows.map(({ refreshTokenHash: _h, ...rest }) => rest);
  }
  async revokeSession(userId: string, sessionId: string): Promise<boolean> {
    const s = await this.sessions.findById(sessionId);
    if (!s || s.userId !== userId) return false;
    return this.sessions.deleteById(sessionId);
  }
  /** 2FA (Phase 9–10, implemented — see two-factor.service.ts). */
  setupTwoFactor(userId: string, accountName: string): Promise<TwoFactorSetupResult> {
    if (!this.twoFactor) throw new NotImplementedException('Two-factor authentication is not wired in this deployment');
    return this.twoFactor.setup(userId, accountName);
  }
  confirmTwoFactor(userId: string, code: string): Promise<boolean> {
    if (!this.twoFactor) throw new NotImplementedException('Two-factor authentication is not wired in this deployment');
    return this.twoFactor.confirmSetup(userId, code);
  }
  verifyTwoFactor(userId: string, code: string): Promise<boolean> {
    if (!this.twoFactor) throw new NotImplementedException('Two-factor authentication is not wired in this deployment');
    return this.twoFactor.verify(userId, code);
  }
  disableTwoFactor(userId: string, code: string): Promise<boolean> {
    if (!this.twoFactor) throw new NotImplementedException('Two-factor authentication is not wired in this deployment');
    return this.twoFactor.disable(userId, code);
  }
  twoFactorEnabled(userId: string): boolean {
    return this.twoFactor?.isEnabled(userId) ?? false;
  }
  twoFactorRecoveryCodesRemaining(userId: string): number {
    return this.twoFactor?.recoveryCodesRemaining(userId) ?? 0;
  }
  private async issueTokens(user: UserRecord, device?: string): Promise<TokenPair> {
    const jti = uuid();
    const accessToken = this.jwt.sign({ sub: user.id, email: user.email, role: user.role }, { secret: this.config.get('jwt.accessSecret'), expiresIn: this.config.get('jwt.accessTtlSeconds') });
    const refreshToken = this.jwt.sign({ sub: user.id, jti }, { secret: this.config.get('jwt.refreshSecret'), expiresIn: this.config.get('jwt.refreshTtlSeconds') });
    await this.sessions.create({ id: jti, userId: user.id, device, createdAt: new Date(), lastSeenAt: new Date(), refreshTokenHash: await bcrypt.hash(refreshToken, 10) });
    return { accessToken, refreshToken, userId: user.id };
  }
}
