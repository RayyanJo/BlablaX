import { Body, Controller, Get, Param, Post, UseGuards } from '@nestjs/common';
import { AuthService } from './auth.service';
import { LoginDto, RefreshDto, RegisterDto, GoogleLoginDto, TwoFactorCodeDto, TwoFactorVerifyDto } from './dto';
import { JwtAuthGuard } from '../common/guards/jwt-auth.guard';
import { CurrentUser } from '../common/decorators/current-user.decorator';
import { AuthRateLimitGuard } from '../common/security/rate-limit.guard';

@Controller('auth')
@UseGuards(AuthRateLimitGuard)
export class AuthController {
  constructor(private readonly auth: AuthService) {}
  @Post('register') async register(@Body() dto: RegisterDto) { const { user, tokens } = await this.auth.register(dto.email, dto.displayName, dto.password); return { user: { id: user.id, email: user.email, displayName: user.displayName, role: user.role }, tokens }; }
  @Post('login') async login(@Body() dto: LoginDto) { const { user, tokens } = await this.auth.login(dto.email, dto.password); return { user: { id: user.id, email: user.email, displayName: user.displayName, role: user.role }, tokens }; }
  /** Google sign-in: verifies the Google ID token, creates or links the account, issues the same token pair as login. */
  @Post('google') async google(@Body() dto: GoogleLoginDto) { const { user, tokens } = await this.auth.loginWithGoogle(dto.idToken); return { user: { id: user.id, email: user.email, displayName: user.displayName, role: user.role }, tokens }; }
  @Post('refresh') async refresh(@Body() dto: RefreshDto) { return this.auth.refresh(dto.refreshToken); }
  @Post('logout') async logout(@Body() dto: RefreshDto) { await this.auth.logout(dto.refreshToken); return { ok: true }; }
  @UseGuards(JwtAuthGuard) @Get('sessions') sessions(@CurrentUser('sub') userId: string) { return this.auth.listSessions(userId); }
  @UseGuards(JwtAuthGuard) @Post('sessions/:id/revoke') async revoke(@CurrentUser('sub') userId: string, @Param('id') id: string) { return { revoked: await this.auth.revokeSession(userId, id) }; }
  /**
   * 2FA (Phase 9–10, TOTP via otplib — see two-factor.service.ts).
   * setup returns the secret + otpauth URI + recovery codes ONCE;
   * confirm proves possession with a current code and enables 2FA;
   * verify completes a login that returned 401 TWO_FACTOR_REQUIRED.
   */
  @UseGuards(JwtAuthGuard) @Post('2fa/setup') async setup2fa(@CurrentUser('sub') userId: string, @CurrentUser('email') email: string) { return this.auth.setupTwoFactor(userId, email); }
  @UseGuards(JwtAuthGuard) @Post('2fa/confirm') async confirm2fa(@CurrentUser('sub') userId: string, @Body() dto: TwoFactorCodeDto) { return { enabled: await this.auth.confirmTwoFactor(userId, dto.code) }; }
  @Post('2fa/verify') async verify2fa(@Body() dto: TwoFactorVerifyDto) {
    const { user, tokens } = await this.auth.loginWithTwoFactor(dto.email, dto.password, dto.code, dto.recoveryCode, dto.device);
    return { user: { id: user.id, email: user.email, displayName: user.displayName, role: user.role }, tokens };
  }
  @UseGuards(JwtAuthGuard) @Post('2fa/disable') async disable2fa(@CurrentUser('sub') userId: string, @Body() dto: TwoFactorCodeDto) { return { disabled: await this.auth.disableTwoFactor(userId, dto.code) }; }
  @UseGuards(JwtAuthGuard) @Get('2fa/status') status2fa(@CurrentUser('sub') userId: string) { return { enabled: this.auth.twoFactorEnabled(userId), recoveryCodesRemaining: this.auth.twoFactorRecoveryCodesRemaining(userId) }; }
}
