/**
 * BlablaX — push-token cryptography (Step 4 follow-up: production push trigger).
 *
 * FCM/APNs device tokens are credentials (SECURITY.md §18.5): they are
 * stored server-side AES-256-GCM encrypted, never returned by any
 * endpoint, never logged. The stored row also keeps the SHA-256 hash
 * of the token (for dedup / change detection without decrypting).
 *
 * Key management (no new env var, no new operator step): the 32-byte
 * encryption key is derived from the existing JWT refresh secret
 * (`jwt.refreshSecret`, already a high-entropy secret in Render env)
 * with HKDF-SHA-256 and a fixed domain-separation label. Deriving a
 * distinct key from a signing key is sound exactly because of the
 * domain separation — the derived key cannot be confused with the
 * JWT HMAC key, and the refresh secret itself is never used directly
 * as an encryption key. Consequences, stated plainly:
 * - Rotating JWT_REFRESH_SECRET makes previously stored tokens
 *   undecryptable. That is safe by design: decryption failures are
 *   treated as "no usable token" (the device is skipped, never
 *   crashed), and the app re-registers its token on next launch
 *   (sign-in / token refresh), which upserts a fresh ciphertext.
 * - In dev the refresh secret is the committed dev default, so the
 *   derived key is derivable by anyone with the source — dev only,
 *   same posture as the rest of the dev defaults. Production MUST use
 *   a real random secret (Render generates one).
 *
 * Ciphertext format (same packed format as the 2FA service):
 * `base64(iv):base64(authTag):base64(ciphertext)` — a fresh random
 * 12-byte IV per encryption, so re-registering the same token yields
 * a different ciphertext every time.
 */
import * as crypto from 'node:crypto';

/** HKDF info string — the domain-separation label for this key. */
export const PUSH_TOKEN_KEY_INFO = 'blablax-push-token-v1';

/** HKDF salt (public, fixed). Security rests on the refresh secret, not the salt. */
const PUSH_TOKEN_KEY_SALT = crypto
  .createHash('sha256')
  .update('blablax-push-token-v1-salt')
  .digest();

/**
 * Derive the 32-byte AES-256-GCM key from the JWT refresh secret.
 * Deterministic: the same secret always yields the same key.
 */
export function derivePushTokenKey(refreshSecret: string): Buffer {
  // hkdfSync returns an ArrayBuffer; wrap it so callers get a Buffer.
  return Buffer.from(
    crypto.hkdfSync(
      'sha256',
      Buffer.from(refreshSecret, 'utf8'),
      PUSH_TOKEN_KEY_SALT,
      Buffer.from(PUSH_TOKEN_KEY_INFO, 'utf8'),
      32,
    ),
  );
}

/** Encrypt a push token. Returns the packed `iv:tag:data` string. */
export function encryptPushToken(plaintext: string, key: Buffer): string {
  const iv = crypto.randomBytes(12);
  const cipher = crypto.createCipheriv('aes-256-gcm', key, iv);
  const data = Buffer.concat([cipher.update(plaintext, 'utf8'), cipher.final()]);
  return `${iv.toString('base64')}:${cipher.getAuthTag().toString('base64')}:${data.toString('base64')}`;
}

/**
 * Decrypt a packed push token. Throws on a wrong key, corrupt input,
 * or a tampered tag — callers treat that as "no usable token".
 */
export function decryptPushToken(packed: string, key: Buffer): string {
  const [ivB64, tagB64, dataB64] = packed.split(':');
  if (!ivB64 || !tagB64 || !dataB64) throw new Error('malformed encrypted push token');
  const decipher = crypto.createDecipheriv('aes-256-gcm', key, Buffer.from(ivB64, 'base64'));
  decipher.setAuthTag(Buffer.from(tagB64, 'base64'));
  return Buffer.concat([
    decipher.update(Buffer.from(dataB64, 'base64')),
    decipher.final(),
  ]).toString('utf8');
}

/** SHA-256 hex of a push token — stored alongside the ciphertext for dedup. */
export function hashPushToken(token: string): string {
  return crypto.createHash('sha256').update(token).digest('hex');
}
