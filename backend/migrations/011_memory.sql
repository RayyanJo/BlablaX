-- Migration 011 — conversation memory (plan item 62): WhatsApp imports,
-- per-conversation AI opt-in, decisions/appointments board, guest links,
-- and the shared ask+extract daily-usage log.
--
-- Idempotent (IF NOT EXISTS everywhere) — migrate.ts re-runs every
-- migration on each deploy, so a re-run must be a no-op.
--
--   - memory_imports / memory_import_messages: a WhatsApp .txt export
--     owned by exactly one user (owner_id). No other user can ever
--     read these rows (every query filters on owner_id). Messages
--     cascade when the import is deleted (one-click delete).
--     content_normalized is the same generated column as messages
--     (migration 002's blablax_normalize_arabic + pg_trgm + FTS GIN),
--     so import search ranks exactly like live message search.
--   - conversation_memory_opt_in: per-conversation AI-reading consent,
--     default OFF (no row = off). The AI never reads a live
--     conversation without a row with enabled=true.
--   - memory_decisions: decisions + appointments extracted by AI or
--     added manually, members only (enforced in the service).
--   - memory_guest_links: read-only guest access. Only the SHA-256
--     hash of the token is stored — the raw token is never persisted
--     and cannot be recovered from the database.
--   - memory_ai_usage: one row per SUCCESSFUL ask/extract call, so the
--     daily cap (20/user/day, ask + extract together) counts successes
--     only. Rows are per UTC day (day = CURRENT_DATE at insert).

CREATE EXTENSION IF NOT EXISTS pg_trgm;

-- WhatsApp imports (owner-private).
CREATE TABLE IF NOT EXISTS memory_imports (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  owner_id uuid NOT NULL,
  title text NOT NULL,
  message_count integer NOT NULL DEFAULT 0,
  created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS memory_imports_owner_idx ON memory_imports (owner_id, created_at DESC);

CREATE TABLE IF NOT EXISTS memory_import_messages (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  import_id uuid NOT NULL REFERENCES memory_imports (id) ON DELETE CASCADE,
  sender_name text NOT NULL,
  content text NOT NULL,
  content_normalized text GENERATED ALWAYS AS (blablax_normalize_arabic(COALESCE(content, ''))) STORED,
  created_at timestamptz NOT NULL,
  seq integer NOT NULL
);
CREATE INDEX IF NOT EXISTS memory_import_messages_import_idx ON memory_import_messages (import_id, seq);
CREATE INDEX IF NOT EXISTS memory_import_messages_content_trgm_idx
  ON memory_import_messages USING gin (content_normalized gin_trgm_ops);
CREATE INDEX IF NOT EXISTS memory_import_messages_content_fts_idx
  ON memory_import_messages USING gin (to_tsvector('simple', content_normalized));

-- Per-conversation AI-reading opt-in (default OFF: no row = off).
CREATE TABLE IF NOT EXISTS conversation_memory_opt_in (
  conversation_id uuid PRIMARY KEY,
  enabled boolean NOT NULL DEFAULT false,
  updated_at timestamptz NOT NULL DEFAULT now()
);

-- Decisions + appointments board.
CREATE TABLE IF NOT EXISTS memory_decisions (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  conversation_id uuid NOT NULL,
  text text NOT NULL,
  kind text NOT NULL CHECK (kind IN ('decision', 'appointment')),
  due_at timestamptz,
  message_id uuid,
  created_by uuid NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS memory_decisions_conversation_idx ON memory_decisions (conversation_id, created_at);

-- Guest links (token stored as SHA-256 hash only).
CREATE TABLE IF NOT EXISTS memory_guest_links (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  conversation_id uuid NOT NULL,
  token_hash text NOT NULL UNIQUE,
  expires_at timestamptz NOT NULL,
  revoked_at timestamptz,
  created_by uuid NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS memory_guest_links_conversation_idx ON memory_guest_links (conversation_id, created_at DESC);

-- Successful ask/extract calls, one row each (daily cap counts successes only).
CREATE TABLE IF NOT EXISTS memory_ai_usage (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL,
  kind text NOT NULL CHECK (kind IN ('ask', 'extract')),
  day date NOT NULL DEFAULT CURRENT_DATE,
  created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS memory_ai_usage_user_day_idx ON memory_ai_usage (user_id, day);
