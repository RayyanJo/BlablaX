-- BlablaX 006_starred_archive — starred messages + per-user conversation
-- archive (2026-12-03).
--
-- - `starred_messages`: one row per (user, message). Toggling a star
--   inserts or deletes the row (UNIQUE prevents duplicates). message_id
--   cascades so stars vanish with a hard-deleted message; a silently
--   soft-deleted message keeps no star either — MessagesService.delete
--   removes its star rows, and listStarred filters deleted_at IS NULL —
--   so no tombstone can leak through the starred list.
-- - `conversation_archives`: one row per (user, conversation). Archive is
--   per-user, NOT a column on conversations (a conversation has no
--   per-user row — participants are a list on the shared conversation),
--   so archiving by one user never hides the conversation for anyone
--   else. A new message auto-unarchives the conversation for its
--   RECIPIENTS (not the sender) — see MessagesService.send.
-- Idempotent: safe to re-run on every Render deploy (migrate.ts applies
-- 001–006 in order). CREATE TABLE / CREATE INDEX use IF NOT EXISTS.
CREATE TABLE IF NOT EXISTS starred_messages (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  message_id UUID NOT NULL REFERENCES messages(id) ON DELETE CASCADE,
  conversation_id UUID NOT NULL,
  starred_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  UNIQUE (user_id, message_id)
);
CREATE INDEX IF NOT EXISTS idx_starred_user_time ON starred_messages(user_id, starred_at DESC);
CREATE INDEX IF NOT EXISTS idx_starred_message ON starred_messages(message_id);

CREATE TABLE IF NOT EXISTS conversation_archives (
  user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  conversation_id UUID NOT NULL REFERENCES conversations(id) ON DELETE CASCADE,
  archived_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  PRIMARY KEY (user_id, conversation_id)
);
CREATE INDEX IF NOT EXISTS idx_archives_user_time ON conversation_archives(user_id, archived_at DESC);
