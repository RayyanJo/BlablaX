# BlablaX — E2EE Signal Protocol Integration Plan (Phase 9–10)

Status: **DESIGN + key-distribution scaffolding only.** Messages are NOT
end-to-end encrypted by this backend yet, and nothing in this codebase
claims they are. The server stores only public key material; all
cryptography runs on the client with libsignal.

## 1. Library (verified on this VM)

- Package: `@signalapp/libsignal-client` v0.108.7 (installed as a real
  backend dependency in this phase).
- Verification performed 2026-12-01 with plain Node (NOT Jest):
  `node scripts/verify-libsignal.mjs` prints `libsignal: loaded OK`,
  private key 32 bytes, public key 33 bytes with type byte `0x05`,
  `PublicKey.deserialize` round-trip OK, second keypair distinct.
  The script is committed so the check is repeatable.
- Jest limitation (exact): the package is ESM-only (`"type":
  "module"`) and its native loader (`dist/NativeLoad.js`) uses
  `import.meta.url` / `import.meta.dirname`. This repo's Jest setup
  (ts-jest, CommonJS transform) cannot load it — a static import in
  app code fails every suite that boots `AppModule` with
  `SyntaxError: Cannot use 'import.meta' outside a module`. The
  Nest service therefore validates key-bundle SHAPE only (33 bytes,
  `0x05`-prefixed, non-zero; 64-byte signatures) and full point
  validation happens in libsignal on the client when it consumes a
  bundle. No curve arithmetic was re-implemented server-side.

## 2. What the server does (implemented, Phase 9–10)

`src/e2ee/` — `E2eeService` + `InMemoryE2eeKeyBundleStore` +
`E2eeController` (`/e2ee/keys`, JWT-authenticated):

| Operation | Behaviour |
|---|---|
| Publish bundle | Owner publishes identity key, signed prekey + signature, one-time prekeys. All validated with libsignal (33-byte public keys, 64-byte signature) before storage. |
| Fetch bundle | Any authenticated user fetches a device's public bundle (needed to start an X3DH handshake). |
| Consume one-time prekey | Exactly once: the key is deleted as it is returned, so it can never be handed out twice (SECURITY.md §8.3). Empty supply → 404; the client must replenish (design threshold: < 10 remaining). |
| Revoke device | Owner-only; deletes the bundle. Group Sender Keys must be rotated by clients afterwards (SECURITY.md §8.3) — server does not do this. |

Storage: in-memory only, lost on restart. Durable home is the
`sender_keys` / prekey tables in `DATABASE_SCHEMA.md` §9 — no such
tables exist in `migrations/001_init.sql` yet; a migration must add
them and this store must be swapped for a Postgres implementation.

## 3. What the client must do (not implemented — client work)

Per `docs/SECURITY.md` §8, using libsignal on the device:

1. **First setup:** generate an identity key pair (Curve25519) in the
   OS keystore; generate a signed prekey (rotate every 7–30 days) and
   ~100 one-time prekeys; publish only the public parts via
   `POST /e2ee/keys`.
2. **1:1 chat:** X3DH with the peer's bundle (consuming one one-time
   prekey via `POST /e2ee/keys/:user/:device/consume`), then Double
   Ratchet sessions. Out-of-order / duplicate handling is libsignal's,
   not BlablaX's.
3. **Groups:** Sender Keys — one per group per sender; distribute the
   Sender Key Distribution Message to members as an opaque message.
   The server routes it; it never reads it.
4. **Safety numbers:** display the fingerprint for out-of-band
   verification (libsignal `Fingerprint` / `ScannableFingerprint`).
   A changed identity key must be surfaced to the user, never silently
   trusted.
5. **AI boundary:** E2EE plaintext is never sent to the AI Gateway
   without the explicit per-conversation authorisation already enforced
   by `AiGatewayService` (§9 of SECURITY.md). The client must decrypt
   client-side and send plaintext itself only under that authorisation.

## 4. Explicitly NOT claimed

- No message in BlablaX is end-to-end encrypted today: the message
  send path (`MessagesService`) stores plaintext content, and no
  client exists here that performs Signal encryption.
- No forward secrecy / post-compromise security properties hold until
  the client implements §3 against this key distribution.
- No safety-number verification endpoint, no signed-prekey rotation
  enforcement, no group Sender Key distribution endpoint, no key
  backup / recovery (by design: no server-side plaintext backup of
  private keys, SECURITY.md §10.5 — losing a device keystore can mean
  permanent loss of E2EE history).
- The UI must never show a lock icon or the words "end-to-end
  encrypted" for a conversation until §3 is implemented and verified
  end-to-end (SECURITY.md §8.9).

## 5. Next steps (in order)

1. Add the prekey / sender-key tables to a migration; swap the
   in-memory store for a Postgres store.
2. Build the client-side libsignal integration (§3) in the mobile app.
3. Add a safety-number verification flow + signed-prekey rotation
   enforcement (reject bundles whose signed prekey is older than the
   rotation window).
4. Independent review of the E2EE boundary (§8.10 testable claims)
   before any "E2EE" label is shown to users.
