import { IsEmail, IsOptional, IsString, MinLength } from 'class-validator';
export class RegisterDto { @IsEmail() email!: string; @IsString() @MinLength(2) displayName!: string; @IsString() @MinLength(8) password!: string; }
export class LoginDto { @IsEmail() email!: string; @IsString() password!: string; }
/** Google sign-in: the ID token the app receives from the native Google account picker. */
export class GoogleLoginDto { @IsString() idToken!: string; }
export class RefreshDto { @IsString() refreshToken!: string; }
/**
 * Fix round 3 — logout takes an OPTIONAL refresh token: POST
 * /auth/logout with no body used to 400 (RefreshDto required it).
 * The refresh token is optional here (NOT on /auth/refresh, where it
 * stays required); when supplied its session is revoked, otherwise
 * the caller just drops its tokens locally. The controller also
 * passes a Bearer access token when present, so a body-less logout
 * from a logged-in client still revokes its session server-side.
 */
export class LogoutDto { @IsOptional() @IsString() refreshToken?: string; }
export class TwoFactorSetupDto { @IsOptional() @IsString() method?: string; }
export class TwoFactorCodeDto { @IsString() code!: string; }
export class TwoFactorVerifyDto {
  @IsEmail() email!: string;
  @IsString() password!: string;
  @IsOptional() @IsString() code?: string;
  @IsOptional() @IsString() recoveryCode?: string;
  @IsOptional() @IsString() device?: string;
}
