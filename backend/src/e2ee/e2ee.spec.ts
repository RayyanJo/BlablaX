/**
 * E2EE key-bundle tests (Phase 9–10).
 *
 * The crypto itself is NOT tested here — it belongs to libsignal.
 * What is tested: the key-store logic (publish / fetch / list /
 * consume-exactly-once / revoke) and the server's shape validation
 * of public key material (malformed keys rejected with 400 before
 * storage). Fixtures are shape-valid public keys (0x05 || 32 random
 * bytes — the libsignal Djb wire shape); full point validation is
 * libsignal's job on the client. Real libsignal key generation is
 * verified outside Jest by `node scripts/verify-libsignal.mjs`
 * (the ESM-only package cannot be loaded by this repo's CommonJS
 * Jest setup — see E2EE_DESIGN.md §1).
 */
jest.setTimeout(30_000);
import * as nodeCrypto from 'node:crypto';
import { E2eeService } from './e2ee.service';

function b64(bytes: Uint8Array): string {
  return Buffer.from(bytes).toString('base64');
}

/** Shape-valid libsignal public key: 0x05 || 32 non-zero random bytes. */
function pubKey(): string {
  const bytes = Buffer.concat([Buffer.from([0x05]), nodeCrypto.randomBytes(32)]);
  return b64(bytes);
}

function makeBundle(overrides: Record<string, unknown> = {}) {
  return {
    userId: 'user-1',
    deviceId: 'device-a',
    registrationId: 42,
    identityKey: pubKey(),
    signedPreKey: pubKey(),
    signedPreKeyId: 1,
    // A signature is 64 bytes; this fixture is random bytes of the
    // right length (signature *verification* against the identity key
    // is a client/libsignal concern, not a server one — the server
    // checks shape only; see E2EE_DESIGN.md).
    signedPreKeySignature: b64(nodeCrypto.randomBytes(64)),
    oneTimePreKeys: { '1': pubKey(), '2': pubKey() },
    ...overrides,
  };
}

describe('E2eeService (key distribution only — no message crypto)', () => {
  let svc: E2eeService;

  beforeEach(() => {
    svc = new E2eeService();
  });

  it('publishes, fetches and lists a valid bundle', async () => {
    const bundle = makeBundle();
    const saved = await svc.publish(bundle);
    expect(saved.userId).toBe('user-1');
    expect(saved.publishedAt).toBeInstanceOf(Date);
    const fetched = await svc.getBundle('user-1', 'device-a');
    expect(fetched.identityKey).toBe(bundle.identityKey);
    expect(fetched.oneTimePreKeys['1']).toBe(bundle.oneTimePreKeys['1']);
    const devices = await svc.listDevices('user-1');
    expect(devices).toHaveLength(1);
    expect(await svc.oneTimePreKeysRemaining('user-1', 'device-a')).toBe(2);
  });

  it('consumes one-time prekeys exactly once, then reports none left', async () => {
    await svc.publish(makeBundle());
    const first = await svc.consumeOneTimePreKey('user-1', 'device-a');
    expect(first.publicKey).toBeTruthy();
    const second = await svc.consumeOneTimePreKey('user-1', 'device-a');
    expect(second.id).not.toBe(first.id);
    expect(await svc.oneTimePreKeysRemaining('user-1', 'device-a')).toBe(0);
    await expect(svc.consumeOneTimePreKey('user-1', 'device-a')).rejects.toThrow('No one-time prekey available');
  });

  it('revokes a device (bundle gone afterwards)', async () => {
    await svc.publish(makeBundle());
    expect(await svc.revokeDevice('user-1', 'device-a')).toBe(true);
    await expect(svc.getBundle('user-1', 'device-a')).rejects.toThrow('Key bundle not found');
    expect(await svc.revokeDevice('user-1', 'device-a')).toBe(false);
  });

  it('rejects a bundle with a short identity key', async () => {
    await expect(svc.publish(makeBundle({ identityKey: b64(new Uint8Array(10)) }))).rejects.toThrow('33-byte public key');
  });

  it('rejects a bundle with a public key missing the 0x05 type byte', async () => {
    // 33 bytes, right length, wrong type byte: not a libsignal key.
    const bad = Buffer.concat([Buffer.from([0x06]), nodeCrypto.randomBytes(32)]);
    await expect(svc.publish(makeBundle({ identityKey: b64(bad) }))).rejects.toThrow('not a valid libsignal public key');
  });

  it('rejects a bundle with an all-zero public key', async () => {
    await expect(svc.publish(makeBundle({ identityKey: b64(new Uint8Array(33)) }))).rejects.toThrow('not a valid libsignal public key');
  });

  it('rejects a bundle with a short signed-prekey signature', async () => {
    await expect(
      svc.publish(makeBundle({ signedPreKeySignature: b64(new Uint8Array(32)) })),
    ).rejects.toThrow('64 bytes');
  });

  it('rejects a bundle with a malformed one-time prekey', async () => {
    await expect(
      svc.publish(makeBundle({ oneTimePreKeys: { '1': '!!!not-base64-or-a-key!!!' } })),
    ).rejects.toThrow('33-byte public key');
  });

  it('rejects a bundle with a non-numeric one-time prekey id', async () => {
    await expect(
      svc.publish(makeBundle({ oneTimePreKeys: { abc: pubKey() } })),
    ).rejects.toThrow('must be numeric');
  });

  it('fetching an unknown bundle is 404', async () => {
    await expect(svc.getBundle('nobody', 'device-a')).rejects.toThrow('Key bundle not found');
  });
});
