/**
 * BlablaX — TOTP two-factor authentication (Phase 9–10).
 *
 * Implements SECURITY.md §4.5 as written: RFC 6238 TOTP via the vetted
 * `otplib` library (6 digits, 30-second step, verification window ±1
 * step for clock skew), setup over an authenticated session with a QR
 * provisioning URI (`otpauth://`), 10 single-use recovery codes.
 *
 * What this is, honestly:
 * - Secret generation, provisioning URI, verification, recovery codes
 *   (bcrypt-hashed, single-use), per-account TOTP failure lockout
 *   (5 failures -> 15-minute lockout, generic error message) and
 *   disable-with-step-up-code are all implemented and tested here.
 *   The TOTP library is `otplib` v13 (functional API: `generateSecret`
 *   / `generateURI` / `verify` with `epochTolerance: 30` for the ±1
 *   step window; 6 digits, 30-second step per RFC 6238).
 * - Login gating lives in AuthService: when 2FA is enabled, plain
 *   login returns 401 TWO_FACTOR_REQUIRED and issues NO tokens; the
 *   client then calls POST /auth/2fa/verify with the code.
 *
 * Storage honesty (read before treating this as production-ready):
 * - 2FA state lives in this clearly-labelled IN-MEMORY store (lost on
 *   restart, process-local). There is no `user_two_factor` table in
 *   migrations/001_init.sql yet — the DDL must be added (see the note
 *   at the bottom of this file) and this store swapped for a Postgres
 *   implementation before 2FA is relied on across restarts.
 * - TOTP secrets are encrypted at rest with AES-256-GCM. The key comes
 *   from TWO_FACTOR_ENCRYPTION_KEY (64 hex chars, from the secrets
 *   manager / KMS in production — SECURITY.md §7.4). When it is unset,
 *   an ephemeral per-process key is generated at boot and the service
 *   logs a warning: 2FA then works within one run, but enrolled
 *   secrets are unrecoverable after a restart (users must re-enrol).
 *   No KMS exists on this VM; the env key is the stand-in, not a KMS.
 * - Recovery codes are bcrypt-hashed (like passwords) and never stored
 *   or logged in plaintext; they are shown to the user exactly once,
 *   at setup. There is deliberately NO "support can disable 2FA on
 *   request" bypass (SECURITY.md §4.5).
 */
import {
  BadRequestException,
  Injectable,
  Logger,
  UnauthorizedException,
} from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { generateSecret, generateURI, verify as verifyTotp } from 'otplib';
import * as bcrypt from 'bcryptjs';
import * as crypto from 'node:crypto';

export interface TwoFactorSetupResult {
  /** Base32 secret — returned ONCE at setup. Never returned again. */
  secret: string;
  /** otpauth:// URI for the authenticator app QR code. */
  otpauthUrl: string;
  /** 10 single-use recovery codes — shown ONCE at setup. */
  recoveryCodes: string[];
}

interface StoredTwoFactor {
  /** AES-256-GCM encrypted secret: base64(iv):base64(tag):base64(data). */
  encryptedSecret: string;
  enabled: boolean;
  recoveryCodeHashes: string[];
  failedAttempts: number;
  lockedUntil: number; // epoch ms, 0 = not locked
}

const MAX_FAILED_ATTEMPTS = 5;
const LOCKOUT_MS = 15 * 60 * 1000;
const RECOVERY_CODE_COUNT = 10;

@Injectable()
export class TwoFactorService {
  private readonly logger = new Logger(TwoFactorService.name);
  private readonly store = new Map<string, StoredTwoFactor>();
  private readonly key: Buffer;
  private readonly keyIsEphemeral: boolean;

  constructor(config?: ConfigService) {
    const hex = config?.get<string>('twoFactorEncryptionKey') || '';
    if (/^[0-9a-fA-F]{64}$/.test(hex)) {
      this.key = Buffer.from(hex, 'hex');
      this.keyIsEphemeral = false;
    } else {
      if (hex) {
        this.logger.warn(
          'TWO_FACTOR_ENCRYPTION_KEY is set but is not 64 hex chars — ignoring it and using an ephemeral per-process key.',
        );
      } else {
        this.logger.warn(
          'TWO_FACTOR_ENCRYPTION_KEY is not set — 2FA secrets are encrypted with an ephemeral per-process key and are unrecoverable after a restart. Set it from the secrets manager in production (SECURITY.md §7.4).',
        );
      }
      this.key = crypto.randomBytes(32);
      this.keyIsEphemeral = true;
    }
  }

  /** True when the operator supplied a durable encryption key. */
  get encryptionKeyIsEphemeral(): boolean {
    return this.keyIsEphemeral;
  }

  isEnabled(userId: string): boolean {
    return this.store.get(userId)?.enabled ?? false;
  }

  /** Begin enrolment: generates a secret + recovery codes (both shown once). */
  async setup(userId: string, accountName: string): Promise<TwoFactorSetupResult> {
    const secret = generateSecret();
    const otpauthUrl = generateURI({ issuer: 'BlablaX', label: accountName, secret });
    const recoveryCodes = Array.from({ length: RECOVERY_CODE_COUNT }, () =>
      this.formatRecoveryCode(),
    );
    const recoveryCodeHashes = await Promise.all(
      recoveryCodes.map((c) => bcrypt.hash(this.normalizeRecoveryCode(c), 10)),
    );
    this.store.set(userId, {
      encryptedSecret: this.encrypt(secret),
      enabled: false,
      recoveryCodeHashes,
      failedAttempts: 0,
      lockedUntil: 0,
    });
    return { secret, otpauthUrl, recoveryCodes };
  }

  /** Complete enrolment: the user proves possession with a current TOTP code. */
  async confirmSetup(userId: string, code: string): Promise<boolean> {
    const entry = this.requirePending(userId);
    if (!(await this.verifyCode(this.decrypt(entry.encryptedSecret), code))) {
      this.recordFailure(entry);
      throw new UnauthorizedException('Invalid two-factor code');
    }
    entry.enabled = true;
    entry.failedAttempts = 0;
    entry.lockedUntil = 0;
    return true;
  }

  /** Verify a TOTP code for an enabled account. Throws on failure/lockout. */
  async verify(userId: string, code: string): Promise<boolean> {
    const entry = this.store.get(userId);
    if (!entry?.enabled) {
      throw new UnauthorizedException('Two-factor authentication is not enabled');
    }
    this.assertNotLocked(entry);
    if (!(await this.verifyCode(this.decrypt(entry.encryptedSecret), code))) {
      this.recordFailure(entry);
      // Generic message on purpose (SECURITY.md §4.5): do not distinguish
      // "wrong code" from "account locked" for an attacker.
      throw new UnauthorizedException('Invalid two-factor code');
    }
    entry.failedAttempts = 0;
    return true;
  }

  /** Consume one single-use recovery code. Returns false when it does not match. */
  async verifyRecoveryCode(userId: string, code: string): Promise<boolean> {
    const entry = this.store.get(userId);
    if (!entry?.enabled) return false;
    this.assertNotLocked(entry);
    const normalized = this.normalizeRecoveryCode(code);
    for (let i = 0; i < entry.recoveryCodeHashes.length; i++) {
      if (await bcrypt.compare(normalized, entry.recoveryCodeHashes[i])) {
        entry.recoveryCodeHashes.splice(i, 1); // single-use
        entry.failedAttempts = 0;
        return true;
      }
    }
    this.recordFailure(entry);
    return false;
  }

  /** Disable 2FA. Requires a currently valid TOTP code (step-up). */
  async disable(userId: string, code: string): Promise<boolean> {
    await this.verify(userId, code); // throws unless the code is valid
    this.store.delete(userId);
    return true;
  }

  /** Remaining recovery codes (count only — codes themselves are never listed). */
  recoveryCodesRemaining(userId: string): number {
    return this.store.get(userId)?.recoveryCodeHashes.length ?? 0;
  }

  private async verifyCode(secret: string, code: string): Promise<boolean> {
    if (!/^\d{6}$/.test(code.trim())) return false;
    try {
      // epochTolerance 30 s = the ±1 step window for clock skew.
      const result = await verifyTotp({ token: code.trim(), secret, epochTolerance: 30 });
      return result.valid;
    } catch {
      return false;
    }
  }

  private requirePending(userId: string): StoredTwoFactor {
    const entry = this.store.get(userId);
    if (!entry) throw new BadRequestException('Two-factor setup has not been started');
    if (entry.enabled) throw new BadRequestException('Two-factor authentication is already enabled');
    return entry;
  }

  private assertNotLocked(entry: StoredTwoFactor): void {
    if (entry.lockedUntil > Date.now()) {
      throw new UnauthorizedException('Invalid two-factor code');
    }
  }

  private recordFailure(entry: StoredTwoFactor): void {
    entry.failedAttempts += 1;
    if (entry.failedAttempts >= MAX_FAILED_ATTEMPTS) {
      entry.lockedUntil = Date.now() + LOCKOUT_MS;
      entry.failedAttempts = 0;
    }
  }

  private normalizeRecoveryCode(code: string): string {
    return code.replace(/[\s-]/g, '').toUpperCase();
  }

  private formatRecoveryCode(): string {
    const hex = crypto.randomBytes(4).toString('hex').toUpperCase();
    return `${hex.slice(0, 4)}-${hex.slice(4)}`;
  }

  private encrypt(plaintext: string): string {
    const iv = crypto.randomBytes(12);
    const cipher = crypto.createCipheriv('aes-256-gcm', this.key, iv);
    const data = Buffer.concat([cipher.update(plaintext, 'utf8'), cipher.final()]);
    return `${iv.toString('base64')}:${cipher.getAuthTag().toString('base64')}:${data.toString('base64')}`;
  }

  private decrypt(packed: string): string {
    const [ivB64, tagB64, dataB64] = packed.split(':');
    const decipher = crypto.createDecipheriv(
      'aes-256-gcm',
      this.key,
      Buffer.from(ivB64, 'base64'),
    );
    decipher.setAuthTag(Buffer.from(tagB64, 'base64'));
    return Buffer.concat([
      decipher.update(Buffer.from(dataB64, 'base64')),
      decipher.final(),
    ]).toString('utf8');
  }
}

/**
 * PROPOSED DDL (not applied — no migration for this exists yet):
 *
 *   CREATE TABLE user_two_factor (
 *     user_id UUID PRIMARY KEY REFERENCES users(id) ON DELETE CASCADE,
 *     encrypted_secret TEXT NOT NULL,   -- AES-256-GCM, key in KMS
 *     enabled BOOLEAN NOT NULL DEFAULT FALSE,
 *     recovery_code_hashes TEXT[] NOT NULL DEFAULT '{}',
 *     failed_attempts INT NOT NULL DEFAULT 0,
 *     locked_until TIMESTAMPTZ,
 *     created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
 *     updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
 *   );
 */
