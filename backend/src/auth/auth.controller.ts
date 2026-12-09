import { Body, Controller, Delete, Get, Param, Post, Req, UseGuards } from '@nestjs/common';
import type { Request } from 'express';
import { AuthService, SessionClientInfo } from './auth.service';
import { LoginDto, LogoutDto, RefreshDto, RegisterDto, GoogleLoginDto, TwoFactorCodeDto, TwoFactorVerifyDto } from './dto';
import { JwtAuthGuard } from '../common/guards/jwt-auth.guard';
import { CurrentUser } from '../common/decorators/current-user.decorator';
import { AuthRateLimitGuard } from '../common/security/rate-limit.guard';

/**
 * Client descriptor for the sessions list (reliability item 11):
 * the User-Agent header and the client IP (first x-forwarded-for hop
 * when behind a proxy, else the socket address).
 */
function clientInfo(req: Request): SessionClientInfo {
  const forwarded = req.headers['x-forwarded-for'];
  const ip =
    (typeof forwarded === 'string' && forwarded.split(',')[0]?.trim()) ||
    (Array.isArray(forwarded) && forwarded[0]?.split(',')[0]?.trim()) ||
    req.ip ||
    undefined;
  const userAgent = req.headers['user-agent'];
  return { userAgent: typeof userAgent === 'string' ? userAgent : undefined, ip };
}

@Controller('auth')
@UseGuards(AuthRateLimitGuard)
export class AuthController {
  constructor(private readonly auth: AuthService) {}
  @Post('register') async register(@Req() req: Request, @Body() dto: RegisterDto) { const { user, tokens } = await this.auth.register(dto.email, dto.displayName, dto.password, clientInfo(req)); return { user: { id: user.id, email: user.email, displayName: user.displayName, role: user.role }, tokens }; }
  @Post('login') async login(@Req() req: Request, @Body() dto: LoginDto) { const { user, tokens } = await this.auth.login(dto.email, dto.password, undefined, clientInfo(req)); return { user: { id: user.id, email: user.email, displayName: user.displayName, role: user.role }, tokens }; }
  /** Google sign-in: verifies the Google ID token, creates or links the account, issues the same token pair as login. */
  @Post('google') async google(@Req() req: Request, @Body() dto: GoogleLoginDto) { const { user, tokens } = await this.auth.loginWithGoogle(dto.idToken, clientInfo(req)); return { user: { id: user.id, email: user.email, displayName: user.displayName, role: user.role }, tokens }; }
  @Post('refresh') async refresh(@Body() dto: RefreshDto) { return this.auth.refresh(dto.refreshToken); }
  /**
   * Fix round 3 — the body is optional (LogoutDto: refreshToken
   * optional). No body at all → 200 {ok: true}; when the caller sends
   * a Bearer access token it is passed through so the current session
   * is revoked server-side even without a refresh token.
   */
  @Post('logout') async logout(@Req() req: Request, @Body() dto?: LogoutDto) {
    const header = req.headers.authorization;
    const accessToken = typeof header === 'string' && header.startsWith('Bearer ') ? header.slice(7) : undefined;
    await this.auth.logout(dto?.refreshToken, accessToken);
    return { ok: true };
  }
  /**
   * Active sessions for the caller (reliability item 11, agreed with
   * the mobile sessions screen): 200 [{id, createdAt, lastUsedAt,
   * current, userAgent, ip}]. `current` is the session this access
   * token belongs to (its jti). No token material is returned.
   */
  @UseGuards(JwtAuthGuard) @Get('sessions') sessions(@CurrentUser('sub') userId: string, @CurrentUser('jti') jti: string) { return this.auth.listSessions(userId, jti); }
  @UseGuards(JwtAuthGuard) @Post('sessions/:id/revoke') async revoke(@CurrentUser('sub') userId: string, @Param('id') id: string) { return { revoked: await this.auth.revokeSession(userId, id) }; }
  /**
   * Revoke one session (reliability item 11): 200 {ok: true}. Refuses
   * the CURRENT session with 400 (log out with POST /auth/logout
   * instead) and 404s on an unknown / foreign / malformed id.
   */
  @UseGuards(JwtAuthGuard) @Delete('sessions/:id') async deleteSession(@CurrentUser('sub') userId: string, @CurrentUser('jti') jti: string, @Param('id') id: string) {
    await this.auth.deleteSession(userId, id, jti);
    return { ok: true };
  }
  /**
   * 2FA (Phase 9–10, TOTP via otplib — see two-factor.service.ts).
   * setup returns the secret + otpauth URI + recovery codes ONCE;
   * confirm proves possession with a current code and enables 2FA;
   * verify completes a login that returned 401 TWO_FACTOR_REQUIRED.
   */
  @UseGuards(JwtAuthGuard) @Post('2fa/setup') async setup2fa(@CurrentUser('sub') userId: string, @CurrentUser('email') email: string) { return this.auth.setupTwoFactor(userId, email); }
  @UseGuards(JwtAuthGuard) @Post('2fa/confirm') async confirm2fa(@CurrentUser('sub') userId: string, @Body() dto: TwoFactorCodeDto) { return { enabled: await this.auth.confirmTwoFactor(userId, dto.code) }; }
  @Post('2fa/verify') async verify2fa(@Req() req: Request, @Body() dto: TwoFactorVerifyDto) {
    const { user, tokens } = await this.auth.loginWithTwoFactor(dto.email, dto.password, dto.code, dto.recoveryCode, dto.device, clientInfo(req));
    return { user: { id: user.id, email: user.email, displayName: user.displayName, role: user.role }, tokens };
  }
  @UseGuards(JwtAuthGuard) @Post('2fa/disable') async disable2fa(@CurrentUser('sub') userId: string, @Body() dto: TwoFactorCodeDto) { return { disabled: await this.auth.disableTwoFactor(userId, dto.code) }; }
  @UseGuards(JwtAuthGuard) @Get('2fa/status') status2fa(@CurrentUser('sub') userId: string) { return { enabled: this.auth.twoFactorEnabled(userId), recoveryCodesRemaining: this.auth.twoFactorRecoveryCodesRemaining(userId) }; }
}
