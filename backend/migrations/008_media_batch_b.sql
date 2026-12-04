-- BlablaX 008_media_batch_b — Phase 1 batch B: media messages + stories
-- (2026-12-04).
--
-- 1. `stories` table: 24h ephemeral stories. A story references a ready
--    media asset its owner posted (media_asset_id -> media_assets(id));
--    media_type is 'image' or 'video' only; expires_at is created_at +
--    24h (set by the service, not a DB default — the service computes it
--    from the creation time). Expired stories are filtered at read time
--    (expires_at > now()), so no sweeper is needed. No view tracking in
--    v1. Deleting a story is a hard delete of the row (the asset stays).
-- 2. Message type 'video': widens the CHECK on messages.type, following
--    the 007_dolphin_message_type.sql pattern exactly (drop the existing
--    type CHECK by definition, re-add with 'video'). The original
--    constraint from 001_init.sql has a Postgres-generated name, so it
--    is found by definition; re-running drops the replacement by the
--    same rule and re-adds it (see 007 for why the match is on
--    `type = ANY (...)`).
-- 3. `conversations.avatar_url`: group picture, same `media:<assetId>`
--    reference convention as users.avatar_url (resolved to a fresh
--    presigned GET URL at serialization time; plain https URLs are
--    stored as-is).
--
-- Idempotent: safe to re-run on every Render deploy (migrate.ts applies
-- 001–008 in order).

CREATE TABLE IF NOT EXISTS stories (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  media_asset_id UUID NOT NULL REFERENCES media_assets(id) ON DELETE CASCADE,
  media_type TEXT NOT NULL CHECK (media_type IN ('image', 'video')),
  caption TEXT CHECK (caption IS NULL OR char_length(caption) <= 500),
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  expires_at TIMESTAMPTZ NOT NULL
);
CREATE INDEX IF NOT EXISTS idx_stories_user_expires ON stories(user_id, expires_at);

ALTER TABLE conversations ADD COLUMN IF NOT EXISTS avatar_url TEXT;

DO $$
DECLARE
  c record;
BEGIN
  FOR c IN
    SELECT conname FROM pg_constraint
    WHERE conrelid = 'messages'::regclass
      AND contype = 'c'
      AND (pg_get_constraintdef(oid) LIKE '%type = ANY%'
        OR pg_get_constraintdef(oid) LIKE '%type IN%')
  LOOP
    EXECUTE 'ALTER TABLE messages DROP CONSTRAINT ' || quote_ident(c.conname);
  END LOOP;
END $$;

ALTER TABLE messages
  ADD CONSTRAINT messages_type_check
  CHECK (type IN ('text', 'image', 'video', 'file', 'voice', 'system', 'dolphin'));
