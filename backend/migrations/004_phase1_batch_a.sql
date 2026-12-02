-- BlablaX 004_phase1_batch_a — Phase 1 batch A (messaging): emoji
-- reactions + disappearing messages (2026-12-02).
--
-- - `message_reactions`: one row per (message, user, emoji); toggling a
--   reaction inserts or deletes the row (UNIQUE prevents duplicates).
--   message_id cascades so reactions vanish with a hard-deleted message;
--   soft-deleted messages keep their rows but are never listed (reads
--   filter deleted_at IS NULL), so no tombstone can leak through a
--   reaction.
-- - `conversations.disappearing_seconds`: NULL = off; otherwise one of
--   86400 (1 day), 604800 (7 days), 7776000 (90 days) — enforced by the
--   CHECK here and by ConversationsService.setDisappearing.
-- Idempotent: safe to re-run on every Render deploy (migrate.ts applies
-- 001, 002, 003, 004 in order). CREATE TABLE / ADD COLUMN / CREATE INDEX
-- use IF NOT EXISTS.
CREATE TABLE IF NOT EXISTS message_reactions (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  message_id UUID NOT NULL REFERENCES messages(id) ON DELETE CASCADE,
  user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  emoji TEXT NOT NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  UNIQUE (message_id, user_id, emoji)
);
CREATE INDEX IF NOT EXISTS idx_reactions_message ON message_reactions(message_id);

ALTER TABLE conversations ADD COLUMN IF NOT EXISTS disappearing_seconds INTEGER NULL
  CHECK (disappearing_seconds IS NULL OR disappearing_seconds IN (86400, 604800, 7776000));
