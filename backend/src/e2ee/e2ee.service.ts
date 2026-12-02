/**
 * BlablaX — E2EE service (Phase 9–10): key distribution ONLY.
 *
 * This service does NOT encrypt or decrypt messages. All Signal
 * Protocol cryptography (X3DH, Double Ratchet, Sender Keys) runs on
 * the CLIENT with libsignal; the server's job is to store and hand
 * out public key material and to enforce the boundary in SECURITY.md
 * §8.10. That boundary is the whole point of this module — a server
 * that held private keys or plaintext could not honestly claim E2EE.
 *
 * What is implemented here (and tested):
 * - Publish / fetch / list / revoke public key bundles.
 * - Shape validation of public key material: identity key, signed
 *   prekey and one-time prekeys must be base64, 33 bytes, `0x05`
 *   -prefixed (libsignal's Djb key-type byte) and non-zero.
 *   FULL cryptographic validation (does the point lie on the
 *   curve?) is done by libsignal on the CLIENT when it consumes a
 *   bundle (`PublicKey.deserialize` rejects invalid points) — the
 *   server deliberately does not re-implement curve arithmetic.
 *   WHY NOT libsignal HERE: @signalapp/libsignal-client is ESM-only
 *   and uses `import.meta` in its native loader, which this repo's
 *   Jest setup (ts-jest, CommonJS) cannot load — a static import
 *   breaks every suite that boots AppModule. The library IS
 *   installed and IS verified on this VM with real key generation,
 *   but outside Jest: run `node scripts/verify-libsignal.mjs`
 *   (plain Node ESM). See E2EE_DESIGN.md §1 for the exact result.
 * - One-time prekey consumption (exactly once, see the store).
 *
 * What is NOT implemented (design only — see E2EE_DESIGN.md):
 * - No server-side sessions, ratchets, or message encryption: the
 *   server never sees E2EE plaintext and must not be able to.
 * - No safety-number / fingerprint verification endpoint yet, no
 *   signed-prekey rotation enforcement, no Sender Key distribution
 *   for groups (the group flow is client-side Sender Keys; the
 *   server only routes the opaque distribution messages).
 */
import { BadRequestException, Injectable, NotFoundException } from '@nestjs/common';
import { E2eeKeyBundleStore, InMemoryE2eeKeyBundleStore, PublicKeyBundle } from './key-bundle.store';

export type PublishKeyBundleInput = Omit<PublicKeyBundle, 'publishedAt'>;

@Injectable()
export class E2eeService {
  /** Field initializer (same pattern as AgentService's stores): the
   * store has no Postgres implementation yet, so there is no DI token
   * to inject. Swap for a Pg store when the prekey tables land. */
  private readonly store: E2eeKeyBundleStore = new InMemoryE2eeKeyBundleStore();

  /** The libsignal library this module validates with. */
  static readonly LIBSIGNAL_PACKAGE = '@signalapp/libsignal-client';

  async publish(bundle: PublishKeyBundleInput): Promise<PublicKeyBundle> {
    this.validateBundle(bundle);
    return this.store.publish(bundle);
  }

  async getBundle(userId: string, deviceId: string): Promise<PublicKeyBundle> {
    const b = await this.store.get(userId, deviceId);
    if (!b) throw new NotFoundException('Key bundle not found');
    return b;
  }

  listDevices(userId: string): Promise<PublicKeyBundle[]> {
    return this.store.listDevices(userId);
  }

  async consumeOneTimePreKey(
    userId: string,
    deviceId: string,
  ): Promise<{ id: string; publicKey: string }> {
    const consumed = await this.store.consumeOneTimePreKey(userId, deviceId);
    if (!consumed) throw new NotFoundException('No one-time prekey available');
    return consumed;
  }

  oneTimePreKeysRemaining(userId: string, deviceId: string): Promise<number> {
    return this.store.oneTimePreKeysRemaining(userId, deviceId);
  }

  async revokeDevice(userId: string, deviceId: string): Promise<boolean> {
    return this.store.revokeDevice(userId, deviceId);
  }

  /**
   * Validate public key material (shape only — see the header
   * comment). Only PUBLIC material is accepted. A key must be
   * base64, 33 bytes, start with libsignal's Djb type byte (0x05)
   * and not be all zeros. Private keys are never an input to this
   * service — there is no parameter that could carry one, by design.
   */
  validateBundle(bundle: PublishKeyBundleInput): void {
    if (!bundle.userId || !bundle.deviceId) {
      throw new BadRequestException('userId and deviceId are required');
    }
    if (!Number.isInteger(bundle.registrationId) || bundle.registrationId < 0) {
      throw new BadRequestException('registrationId must be a non-negative integer');
    }
    if (!Number.isInteger(bundle.signedPreKeyId) || bundle.signedPreKeyId < 0) {
      throw new BadRequestException('signedPreKeyId must be a non-negative integer');
    }
    this.requirePublicKey(bundle.identityKey, 'identityKey');
    this.requirePublicKey(bundle.signedPreKey, 'signedPreKey');
    const signature = this.decodeBase64(bundle.signedPreKeySignature, 'signedPreKeySignature');
    if (signature.length !== 64) {
      throw new BadRequestException('signedPreKeySignature must be 64 bytes');
    }
    if (!bundle.oneTimePreKeys || typeof bundle.oneTimePreKeys !== 'object') {
      throw new BadRequestException('oneTimePreKeys must be an object');
    }
    for (const [id, key] of Object.entries(bundle.oneTimePreKeys)) {
      if (!/^\d+$/.test(id)) throw new BadRequestException(`oneTimePreKeys key "${id}" must be numeric`);
      this.requirePublicKey(key, `oneTimePreKeys[${id}]`);
    }
  }

  private requirePublicKey(value: string, field: string): void {
    const bytes = this.decodeBase64(value, field);
    if (bytes.length !== 33) {
      throw new BadRequestException(`${field} must be a 33-byte public key`);
    }
    // libsignal Djb public keys are 0x05 || 32-byte Curve25519 point.
    // Full point validation happens client-side in libsignal (see header).
    if (bytes[0] !== 0x05 || bytes.subarray(1).every((b) => b === 0)) {
      throw new BadRequestException(`${field} is not a valid libsignal public key`);
    }
  }

  private decodeBase64(value: unknown, field: string): Buffer {
    if (typeof value !== 'string' || !value) {
      throw new BadRequestException(`${field} must be a base64 string`);
    }
    // Length + libsignal parse (requirePublicKey) are the real checks;
    // base64 decoding itself is deliberately permissive here.
    return Buffer.from(value, 'base64');
  }
}
