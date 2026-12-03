-- BlablaX 005_push_devices — production push trigger: durable device
-- tokens for automatic push on new messages (2026-12-03).
--
-- - `push_devices`: one row per (user, device). The raw FCM/APNs token
--   is stored AES-256-GCM ENCRYPTED (`token_ciphertext`, packed
--   `base64(iv):base64(tag):base64(data)` — see
--   src/notifications/push-token-crypto.ts; the key is HKDF-derived
--   from the JWT refresh secret, so no new env var is needed). The
--   SHA-256 hash (`token_hash`) is kept alongside for dedup / change
--   detection without decrypting. Plaintext tokens are NEVER stored,
--   NEVER returned by any endpoint, NEVER logged.
-- - Re-registering the same (user_id, device_id) upserts the token
--   (ON CONFLICT), so token rotation on re-install just works.
-- - user_id cascades: deleting an account removes its devices (and
--   therefore stops its pushes) — the token revocation rule of
--   SECURITY.md §18.5.
-- Idempotent: safe to re-run on every Render deploy (migrate.ts applies
-- 001–005 in order). CREATE TABLE / CREATE INDEX use IF NOT EXISTS.
CREATE TABLE IF NOT EXISTS push_devices (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  device_id TEXT NOT NULL,
  platform TEXT NOT NULL CHECK (platform IN ('ios', 'android')),
  provider TEXT NOT NULL CHECK (provider IN ('fcm', 'apns')),
  token_ciphertext TEXT NOT NULL,
  token_hash TEXT NOT NULL,
  registered_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  UNIQUE (user_id, device_id)
);
CREATE INDEX IF NOT EXISTS idx_push_devices_user ON push_devices(user_id);
