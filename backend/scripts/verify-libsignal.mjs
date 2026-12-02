/**
 * Standalone libsignal verification (Phase 9–10) — run with plain
 * Node, NOT with Jest:
 *
 *   node scripts/verify-libsignal.mjs
 *
 * Why not a Jest test: @signalapp/libsignal-client is ESM-only and
 * uses `import.meta` in its native loader (dist/NativeLoad.js),
 * which this repo's Jest setup (ts-jest, CommonJS transform) cannot
 * load — a static import in app code breaks every suite that boots
 * AppModule. So the library is verified here, in the runtime it will
 * actually run in, and the Nest service validates key-bundle shape
 * only (see src/e2ee/e2ee.service.ts). This script proves the
 * installed library loads, generates keys, and round-trips public
 * keys — nothing more.
 */
import { PrivateKey, PublicKey } from '@signalapp/libsignal-client';

const identity = PrivateKey.generate();
const pub = identity.getPublicKey().serialize();
console.log('libsignal: loaded OK');
console.log('private key bytes:', identity.serialize().length);
console.log('public key bytes:', pub.length);
console.log('public key type byte:', `0x${pub[0].toString(16).padStart(2, '0')}`);
const reparsed = PublicKey.deserialize(pub);
console.log('PublicKey.deserialize round-trip OK:', Buffer.from(reparsed.serialize()).equals(Buffer.from(pub)));
const signed = PrivateKey.generate();
console.log('second keypair OK, distinct:', !Buffer.from(signed.getPublicKey().serialize()).equals(Buffer.from(pub)));
