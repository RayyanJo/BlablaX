-- BlablaX 001_init — Phase 1 schema (PostgreSQL 16), extended in Phase 3–4.
-- Applied automatically by docker-compose on first Postgres start, or with
-- `npm run migrate` (scripts/migrate.ts, needs DATABASE_URL).
-- Phase 3–4: services use real Postgres repositories against these tables
-- when DATABASE_URL is set, and clearly-labelled in-memory fallbacks when
-- it is not. /health reports db: ok ONLY when SELECT 1 succeeds.
-- NOTE: this file is the Phase 1 schema target, NOT the full production
-- schema in docs/DATABASE_SCHEMA.md — see BUILD_STATUS.md Phase 3–4 for
-- the documented divergences (devices, refresh_tokens, groups, usage_records,
-- message_deliveries, sender_keys, audit_logs, etc. are not in 001 yet).
-- Idempotent for fresh databases (CREATE ... IF NOT EXISTS). It is NOT a
-- versioned migration for already-provisioned databases: if 001 was
-- applied before the Phase 3–4 additions, apply the new tables/columns
-- manually (see the Phase 3–4 notes in BUILD_STATUS.md) or re-provision.
CREATE EXTENSION IF NOT EXISTS pgcrypto;
CREATE EXTENSION IF NOT EXISTS citext; -- users.email is CITEXT; without this the migration fails on a fresh Postgres
CREATE TABLE IF NOT EXISTS users (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  email CITEXT UNIQUE NOT NULL,
  display_name TEXT NOT NULL,
  bio TEXT,
  avatar_url TEXT,
  role TEXT NOT NULL DEFAULT 'user' CHECK (role IN ('user','moderator','admin')),
  plan TEXT NOT NULL DEFAULT 'free' CHECK (plan IN ('free','plus','pro','business','enterprise')), -- Phase 5–8: subscription plan; quota dimensions only, no prices (src/subscriptions/plans.ts)
  password_hash TEXT NOT NULL,
  privacy JSONB NOT NULL DEFAULT '{"showLastSeen":true,"allowAiInGroups":false,"allowMessagesFromStrangers":true}',
  banned BOOLEAN NOT NULL DEFAULT FALSE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE TABLE IF NOT EXISTS sessions (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  device TEXT,
  refresh_token_hash TEXT NOT NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  last_seen_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE TABLE IF NOT EXISTS conversations (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  type TEXT NOT NULL CHECK (type IN ('dm','group','channel')),
  title TEXT,
  created_by UUID REFERENCES users(id) ON DELETE SET NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE TABLE IF NOT EXISTS conversation_participants (
  conversation_id UUID NOT NULL REFERENCES conversations(id) ON DELETE CASCADE,
  user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  role TEXT NOT NULL DEFAULT 'member' CHECK (role IN ('owner','admin','member')),
  joined_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  PRIMARY KEY (conversation_id, user_id)
);
CREATE TABLE IF NOT EXISTS messages (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  conversation_id UUID NOT NULL REFERENCES conversations(id) ON DELETE CASCADE,
  sender_id UUID REFERENCES users(id) ON DELETE SET NULL,
  type TEXT NOT NULL CHECK (type IN ('text','image','file','voice','system','dolphin')),
  content TEXT,
  media_id TEXT,
  reply_to_id UUID REFERENCES messages(id) ON DELETE SET NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  edited_at TIMESTAMPTZ,
  deleted_at TIMESTAMPTZ,
  read_by UUID[] NOT NULL DEFAULT '{}'
);
CREATE INDEX IF NOT EXISTS idx_messages_conversation_created ON messages(conversation_id, created_at);
CREATE TABLE IF NOT EXISTS blocks (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  blocker_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  target_user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  reason TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  UNIQUE (blocker_id, target_user_id)
);
CREATE TABLE IF NOT EXISTS reports (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  reporter_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  target_user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  reason TEXT NOT NULL,
  status TEXT NOT NULL DEFAULT 'open' CHECK (status IN ('open','reviewed','actioned')),
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE TABLE IF NOT EXISTS ai_usage (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id UUID REFERENCES users(id) ON DELETE SET NULL,
  agent_id UUID, -- Phase 3–4: agent-initiated calls (UsageRecord.agentId). No FK: no agents table exists in 001 yet; add the FK when agents land (see BUILD_STATUS.md). Do NOT point it at users(id) — agent ids are not user ids.
  conversation_id UUID REFERENCES conversations(id) ON DELETE SET NULL,
  provider TEXT NOT NULL,
  model TEXT NOT NULL,
  prompt_tokens INT NOT NULL DEFAULT 0,
  completion_tokens INT NOT NULL DEFAULT 0,
  estimated_cost_usd NUMERIC(12,6) NOT NULL DEFAULT 0,
  request_id TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_ai_usage_created ON ai_usage(created_at);
CREATE INDEX IF NOT EXISTS idx_ai_usage_user_created ON ai_usage(user_id, created_at);

-- Media metadata (Phase 3–4; DATABASE_SCHEMA.md §9.13 `media_assets` and
-- §9.14 `attachments`). The DB never holds file bytes; objects live in S3.
-- Enums are created idempotently via DO blocks (CREATE TYPE has no
-- IF NOT EXISTS).
DO $$ BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_type WHERE typname = 'media_type') THEN
    CREATE TYPE media_type AS ENUM ('image', 'video', 'audio', 'file', 'sticker');
  END IF;
END $$;
DO $$ BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_type WHERE typname = 'media_status') THEN
    CREATE TYPE media_status AS ENUM ('uploading', 'ready', 'processing', 'failed', 'deleted');
  END IF;
END $$;
CREATE TABLE IF NOT EXISTS media_assets (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  owner_id UUID REFERENCES users(id) ON DELETE SET NULL,
  s3_key TEXT NOT NULL UNIQUE,
  s3_etag TEXT,
  media_type media_type NOT NULL,
  mime_type TEXT NOT NULL,
  file_name TEXT,
  file_size_bytes BIGINT NOT NULL CHECK (file_size_bytes >= 0),
  width_px INT CHECK (width_px IS NULL OR width_px > 0),
  height_px INT CHECK (height_px IS NULL OR height_px > 0),
  duration_ms INT CHECK (duration_ms IS NULL OR duration_ms >= 0),
  thumbnail_s3_key TEXT,
  is_e2ee_encrypted BOOLEAN NOT NULL DEFAULT FALSE,
  status media_status NOT NULL DEFAULT 'uploading',
  deleted_at TIMESTAMPTZ,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_media_owner_created ON media_assets(owner_id, created_at DESC) WHERE deleted_at IS NULL;
CREATE INDEX IF NOT EXISTS idx_media_status ON media_assets(status, created_at) WHERE status IN ('uploading', 'processing');
CREATE TABLE IF NOT EXISTS attachments (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  message_id UUID NOT NULL REFERENCES messages(id) ON DELETE CASCADE,
  media_asset_id UUID NOT NULL REFERENCES media_assets(id) ON DELETE RESTRICT,
  position INT NOT NULL DEFAULT 0 CHECK (position >= 0),
  caption TEXT CHECK (caption IS NULL OR char_length(caption) <= 1000),
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  UNIQUE (message_id, position)
);
CREATE INDEX IF NOT EXISTS idx_attachments_media ON attachments(media_asset_id);
CREATE INDEX IF NOT EXISTS idx_attachments_message ON attachments(message_id, position);
