-- Migration 012 — fix round 2 (2026-12-09).
--
-- Idempotent (IF NOT EXISTS everywhere) — migrate.ts re-runs every
-- migration on each deploy, so a re-run must be a no-op.
--
--   - conversation_participants.muted: per-membership mute flag
--     (PATCH /conversations/:id/mute). Default false; unmuted.
--   - conversation_participants.last_read_at: per-membership
--     last-read watermark. GET /conversations unreadCount counts the
--     caller's non-deleted messages from OTHER senders created after
--     this watermark (all of them when NULL = never read). Advanced
--     (never regressed) by message-list fetch and by
--     POST /conversations/:id/read.
--   - messages.citations: nullable JSONB holding the @AI citations
--     grounding an AI reply ([{messageId, content}]). Stored when an
--     @AI mention reply is delivered; message list/detail payloads
--     carry it when present. NULL = no citations (all non-AI rows).
--     Old rows keep NULL on re-run (ADD COLUMN IF NOT EXISTS never
--     touches existing rows).

ALTER TABLE conversation_participants
  ADD COLUMN IF NOT EXISTS muted boolean NOT NULL DEFAULT false;

ALTER TABLE conversation_participants
  ADD COLUMN IF NOT EXISTS last_read_at timestamptz;

ALTER TABLE messages
  ADD COLUMN IF NOT EXISTS citations jsonb;

-- Unread-count lookup: per (conversation, sender) scan filtered by
-- the reader's watermark (see PgMessageRepository.countUnreadForUser).
CREATE INDEX IF NOT EXISTS idx_messages_unread
  ON messages (conversation_id, created_at)
  WHERE deleted_at IS NULL;
