# Migration note 002 — NOT APPLIED (Phase 5–8)

**This file is a design note, not a migration.** `npm run migrate`
applies only `migrations/001_init.sql`. None of the DDL below has been
applied to any database, and no code in this backend pretends these
tables exist:

- **Communities/channels** (`src/communities/`): community/channel
  metadata currently lives in a clearly-labelled in-memory store. The
  underlying channel *conversations* and *messages* are durable in
  001's tables; only the community/channel metadata is in-memory.
- **`message_deliveries`** (`src/messages/delivery.store.ts`):
  per-participant sent/delivered/read rows currently live in a
  clearly-labelled in-memory store. The durable read signal remains
  `messages.read_by` (001).
- **`audit_logs`** (`src/admin/audit.service.ts`,
  `src/ai/agents/agent-runtime.service.ts`): admin-action and agent
  audit entries currently live in clearly-labelled in-memory stores.

## Proposed DDL (to become `migrations/002_init.sql` when a live
## Postgres is available to test it against — do NOT apply blind)

```sql
-- Communities: a named group of members that owns channels.
CREATE TABLE IF NOT EXISTS communities (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  name TEXT NOT NULL,
  description TEXT,
  owner_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE TABLE IF NOT EXISTS community_members (
  community_id UUID NOT NULL REFERENCES communities(id) ON DELETE CASCADE,
  user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  role TEXT NOT NULL DEFAULT 'member' CHECK (role IN ('owner','admin','member')),
  joined_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  PRIMARY KEY (community_id, user_id)
);
-- Channels: one row per channel, backed by a conversation of type
-- 'channel' in 001's conversations table.
CREATE TABLE IF NOT EXISTS channels (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  community_id UUID NOT NULL REFERENCES communities(id) ON DELETE CASCADE,
  name TEXT NOT NULL,
  topic TEXT,
  conversation_id UUID NOT NULL UNIQUE REFERENCES conversations(id) ON DELETE CASCADE,
  created_by UUID REFERENCES users(id) ON DELETE SET NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- Per-participant delivery/read receipts for messages.
CREATE TABLE IF NOT EXISTS message_deliveries (
  message_id UUID NOT NULL REFERENCES messages(id) ON DELETE CASCADE,
  user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  status TEXT NOT NULL DEFAULT 'sent' CHECK (status IN ('sent','delivered','read')),
  sent_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  delivered_at TIMESTAMPTZ,
  read_at TIMESTAMPTZ,
  PRIMARY KEY (message_id, user_id)
);
CREATE INDEX IF NOT EXISTS idx_deliveries_message ON message_deliveries(message_id);

-- Durable audit log (admin actions + agent runtime events).
-- Entries contain metadata only — never message content or secrets.
CREATE TABLE IF NOT EXISTS audit_logs (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  actor_id UUID REFERENCES users(id) ON DELETE SET NULL,
  agent_id UUID,
  source TEXT NOT NULL CHECK (source IN ('admin','agent_runtime')),
  event TEXT NOT NULL,
  target_id UUID,
  detail JSONB NOT NULL DEFAULT '{}',
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_audit_logs_created ON audit_logs(created_at);
```

When 002 lands, the in-memory stores above are replaced by Pg
implementations behind the same interfaces, `npm run migrate` is
extended to apply 002, and this note is replaced by a BUILD_STATUS
entry recording the live-DB verification.
