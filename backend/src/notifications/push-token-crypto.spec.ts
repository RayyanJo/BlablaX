/**
 * Push-token crypto tests — HKDF derivation + AES-256-GCM round-trip.
 * Uses deliberately fake secrets/tokens (never real credentials).
 */
import {
  decryptPushToken,
  derivePushTokenKey,
  encryptPushToken,
  hashPushToken,
  PUSH_TOKEN_KEY_INFO,
} from './push-token-crypto';

describe('push-token crypto', () => {
  it('round-trips a token through encrypt/decrypt', () => {
    const key = derivePushTokenKey('fake-refresh-secret-for-tests-only');
    const ciphertext = encryptPushToken('fake-fcm-token-abc', key);
    expect(ciphertext).not.toContain('fake-fcm-token-abc');
    expect(decryptPushToken(ciphertext, key)).toBe('fake-fcm-token-abc');
  });

  it('derivation is deterministic and domain-separated', () => {
    const a = derivePushTokenKey('same-secret');
    const b = derivePushTokenKey('same-secret');
    const c = derivePushTokenKey('different-secret');
    expect(a.equals(b)).toBe(true);
    expect(a.equals(c)).toBe(false);
    expect(a.length).toBe(32);
    expect(PUSH_TOKEN_KEY_INFO).toBe('blablax-push-token-v1');
  });

  it('re-encrypting the same token yields a different ciphertext (fresh IV)', () => {
    const key = derivePushTokenKey('fake-refresh-secret-for-tests-only');
    expect(encryptPushToken('tok', key)).not.toBe(encryptPushToken('tok', key));
  });

  it('decryption with the wrong key fails (auth tag mismatch)', () => {
    const key = derivePushTokenKey('correct-secret');
    const wrong = derivePushTokenKey('wrong-secret');
    const ciphertext = encryptPushToken('fake-fcm-token-abc', key);
    expect(() => decryptPushToken(ciphertext, wrong)).toThrow();
  });

  it('decryption of malformed input fails', () => {
    const key = derivePushTokenKey('fake-refresh-secret-for-tests-only');
    expect(() => decryptPushToken('not-a-packed-token', key)).toThrow();
    expect(() => decryptPushToken('a:b:c', key)).toThrow();
  });

  it('hash is deterministic SHA-256 hex and never contains the token', () => {
    const h1 = hashPushToken('fake-fcm-token-abc');
    const h2 = hashPushToken('fake-fcm-token-abc');
    expect(h1).toBe(h2);
    expect(h1).toMatch(/^[0-9a-f]{64}$/);
    expect(h1).not.toContain('fake-fcm-token-abc');
    expect(hashPushToken('other-token')).not.toBe(h1);
  });
});
