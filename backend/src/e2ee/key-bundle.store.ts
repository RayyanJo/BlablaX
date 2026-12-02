/**
 * BlablaX — E2EE key-bundle store (Phase 9–10).
 *
 * The server stores and distributes ONLY PUBLIC key material
 * (SECURITY.md §8.10): public identity keys, public signed prekeys +
 * signatures, public one-time prekeys. It NEVER receives, stores,
 * logs, or backs up any E2EE private key, ratchet key, message key,
 * Sender Key private material, or E2EE plaintext. A bundle that
 * contains anything else is rejected by the service before storage.
 *
 * Storage honesty: in-memory only (lost on restart, process-local).
 * The durable home for this data is the `sender_keys` / prekey tables
 * in DATABASE_SCHEMA.md §9 — no such tables exist in
 * migrations/001_init.sql yet, so this store is the labelled fallback
 * until that migration lands. One-time prekeys are consumed exactly
 * once: `consumeOneTimePreKey` deletes the key as it returns it, so a
 * consumed prekey can never be handed out twice (X3DH requirement,
 * SECURITY.md §8.3).
 */
export interface PublicKeyBundle {
  userId: string;
  deviceId: string;
  /** Numeric device registration id (libsignal registrationId). */
  registrationId: number;
  /** Base64 public identity key (33 bytes, Curve25519). */
  identityKey: string;
  /** Base64 public signed prekey (33 bytes). */
  signedPreKey: string;
  /** Signed prekey id. */
  signedPreKeyId: number;
  /** Base64 signature over the signed prekey (64 bytes). */
  signedPreKeySignature: string;
  /** Base64 public one-time prekeys (33 bytes each), keyed by id. */
  oneTimePreKeys: Record<string, string>;
  publishedAt: Date;
}

export interface E2eeKeyBundleStore {
  publish(bundle: Omit<PublicKeyBundle, 'publishedAt'>): Promise<PublicKeyBundle>;
  get(userId: string, deviceId: string): Promise<PublicKeyBundle | undefined>;
  listDevices(userId: string): Promise<PublicKeyBundle[]>;
  consumeOneTimePreKey(
    userId: string,
    deviceId: string,
  ): Promise<{ id: string; publicKey: string } | undefined>;
  oneTimePreKeysRemaining(userId: string, deviceId: string): Promise<number>;
  revokeDevice(userId: string, deviceId: string): Promise<boolean>;
}

export class InMemoryE2eeKeyBundleStore implements E2eeKeyBundleStore {
  private readonly bundles = new Map<string, PublicKeyBundle>(); // `${userId}:${deviceId}`

  private key(userId: string, deviceId: string): string {
    return `${userId}:${deviceId}`;
  }

  async publish(bundle: Omit<PublicKeyBundle, 'publishedAt'>): Promise<PublicKeyBundle> {
    const saved: PublicKeyBundle = { ...bundle, oneTimePreKeys: { ...bundle.oneTimePreKeys }, publishedAt: new Date() };
    this.bundles.set(this.key(bundle.userId, bundle.deviceId), saved);
    return saved;
  }

  async get(userId: string, deviceId: string): Promise<PublicKeyBundle | undefined> {
    const b = this.bundles.get(this.key(userId, deviceId));
    return b ? { ...b, oneTimePreKeys: { ...b.oneTimePreKeys } } : undefined;
  }

  async listDevices(userId: string): Promise<PublicKeyBundle[]> {
    return [...this.bundles.values()]
      .filter((b) => b.userId === userId)
      .map((b) => ({ ...b, oneTimePreKeys: { ...b.oneTimePreKeys } }));
  }

  async consumeOneTimePreKey(
    userId: string,
    deviceId: string,
  ): Promise<{ id: string; publicKey: string } | undefined> {
    const b = this.bundles.get(this.key(userId, deviceId));
    if (!b) return undefined;
    const ids = Object.keys(b.oneTimePreKeys);
    if (ids.length === 0) return undefined;
    const id = ids[0];
    const publicKey = b.oneTimePreKeys[id];
    delete b.oneTimePreKeys[id]; // consumed exactly once — never re-issued
    return { id, publicKey };
  }

  async oneTimePreKeysRemaining(userId: string, deviceId: string): Promise<number> {
    return Object.keys(this.bundles.get(this.key(userId, deviceId))?.oneTimePreKeys ?? {}).length;
  }

  async revokeDevice(userId: string, deviceId: string): Promise<boolean> {
    return this.bundles.delete(this.key(userId, deviceId));
  }
}
