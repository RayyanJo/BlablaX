import { IsEmail, IsOptional, IsString, MinLength } from 'class-validator';
export class RegisterDto { @IsEmail() email!: string; @IsString() @MinLength(2) displayName!: string; @IsString() @MinLength(8) password!: string; }
export class LoginDto { @IsEmail() email!: string; @IsString() password!: string; }
/** Google sign-in: the ID token the app receives from the native Google account picker. */
export class GoogleLoginDto { @IsString() idToken!: string; }
export class RefreshDto { @IsString() refreshToken!: string; }
export class TwoFactorSetupDto { @IsOptional() @IsString() method?: string; }
export class TwoFactorCodeDto { @IsString() code!: string; }
export class TwoFactorVerifyDto {
  @IsEmail() email!: string;
  @IsString() password!: string;
  @IsOptional() @IsString() code?: string;
  @IsOptional() @IsString() recoveryCode?: string;
  @IsOptional() @IsString() device?: string;
}
