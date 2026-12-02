# BlablaX — Database Schema

| Field | Value |
|---|---|
| **Document** | `DATABASE_SCHEMA.md` |
| **Version** | v0.1 — Phase 1 |
| **Date** | 2026-12-01 |
| **Status** | **Specification only — Phase 1 documentation. Not implemented.** |
| **Product** | BlablaX — messaging + AI communication ecosystem |

> **Read this first — status and scope.**
>
> This document is a **design specification**. It does **not** describe a deployed
> database, a running migration, or a tested schema. No database has been created
> from this document, no migration in this document has been applied or verified,
> and no performance claim in it (index choice, partitioning benefit, query cost)
> has been measured. Anything in this document that sounds like a statement about
> a live system is a design intent for a future implementation phase, not a fact
> about a current system. Where a decision is still open, it is listed in
> §14 Open Questions rather than presented as settled.
>
> Phase 1 is documentation only. All runtime features described by the tables
> below are **Not implemented** in Phase 1.

## 1. Purpose and scope

This document specifies the relational data model for BlablaX:

- 1:1 messaging, group messaging, communities, and broadcast channels;
- voice/video calls (signalling/metadata only — media itself is handled by
  LiveKit; see §4 and §12);
- media storage metadata (objects themselves live in S3; the database stores
  references, never file bytes);
- AI chat, AI agents, agent runs, agent memories, and workflows/automations;
- subscriptions, plans, quotas, usage metering, and payment references
  (the payment provider is external — see §9.38);
- administration, moderation, audit, feature flags, and notifications.

Out of scope for this document:

- The Redis 7.4 data model (cache keys, queue payloads, rate-limit counters,
  presence/ephemeral state). Redis is cache/queue only and is **not** primary
  data. Any data that must survive a Redis restart must live in PostgreSQL.
- LiveKit room/token internals, S3 bucket layout, and object-storage lifecycle
  beyond the metadata recorded in `media_assets` (see `ARCHITECTURE.md`).
- The Signal Protocol cryptography itself (see `SECURITY.md`). This document
  specifies only what public key material the server stores, and what it
  must never store (§8).
- Prisma schema source code. Prisma 6 is the chosen ORM/migrations tool
  (see §2), but this document is the human-readable specification that the
  future Prisma schema must implement. It is not itself a Prisma schema file,
  and no Prisma migration has been generated from it.

Companion documents (cross-references — see §15):

- `PRD.md` — product requirements, plans, quotas, and user-facing behaviour.
- `ARCHITECTURE.md` — system architecture, services, Redis, LiveKit, S3.
- `API_SPEC.md` — API endpoints and the request/response shapes that read
  and write these tables.
- `SECURITY.md` — authentication, encryption at rest, key handling, and
  threat model. In particular, encryption of secrets at rest (including
  TOTP secrets in §9.6) is a `SECURITY.md` matter, not a schema matter.

## 2. Shared baseline — use exactly

The following stack is fixed for this specification. Do not substitute
alternatives without a recorded decision in §14.

| Component | Choice |
|---|---|
| Relational database | **PostgreSQL 16** |
| ORM / migrations | **Prisma 6** (NestJS 11 application layer). Prisma is the chosen design for schema definition and migrations; raw SQL migrations are the exception, not the rule (see §12.1). |
| Cache / queues | **Redis 7.4** — cache and queues only, never the system of record |
| Primary keys | **UUIDv7** for every table's `id` (see §3.2) |
| Timestamps | **`timestamptz` everywhere** (see §3.3) |
| Soft delete | Where noted per table in §9 (see §3.5) |
| Audit | **`audit_logs` table** (§9.44) — the single audit record for administrative and sensitive data changes |
| Media | S3 object storage; PostgreSQL stores metadata/references only |
| Calls | LiveKit for voice/video media; PostgreSQL stores call records, participants, and signalling metadata only |
| E2EE | Signal Protocol via libsignal; server stores **only public key material** (§8) — never private keys or plaintext E2EE content |
| Plans | Free / Plus / Pro / Business / Enterprise. **No hardcoded prices** in this document or in the schema: prices, if any, are provider-side or admin-configured data, and quotas are admin-configurable (§9.37, §9.39). |

Consequences that follow from the baseline and are assumed throughout §9:

1. PostgreSQL is the only durable store for the entities in §9. If a row
   matters after a restart, it is in PostgreSQL.
2. Redis loss must be recoverable: cached reads can be rebuilt from
   PostgreSQL; queued work must be re-derivable or safely retryable.
   Queue payloads must reference PostgreSQL row IDs, not carry the only
   copy of a payload.
3. No business logic may depend on a Redis key existing.

## 3. Conventions

### 3.1 Naming — `snake_case`

- Tables, columns, indexes, constraints, and enums: `snake_case`, plural
  table names (e.g. `conversation_participants`, not `ConversationParticipant`).
- Primary key of every table: `id`.
- Foreign key column: `<referenced_table_singular>_id`
  (e.g. `conversation_id`, `sender_id`, `owner_id`). The single exception
  is self-references, which use a descriptive name (e.g.
  `parent_message_id`, `reply_to_message_id`).
- Join/association tables: `<entity_a>_<entity_b>` in alphabetical order
  where there is no better domain name (e.g. `group_members`,
  `channel_members`); domain names win where they exist
  (e.g. `conversation_participants`).
- Enum types: `snake_case` with a `_status`, `_type`, or `_role` suffix
  as appropriate (e.g. `conversation_type`, `message_status`).
- Index names: `idx_<table>_<column(s)>`; unique index/constraint names:
  `uq_<table>_<column(s)>`; check constraints: `chk_<table>_<rule>`;
  foreign keys: `fk_<table>_<referenced_table>`.
- No table or column name is a PostgreSQL reserved word. `user` is avoided
  as a table name in favour of `users`; the column `user_id` is fine.

### 3.2 Primary keys — UUIDv7

- Every table has `id uuid PRIMARY KEY`.
- IDs are **UUIDv7**: time-ordered, so that `ORDER BY id` approximates
  insertion order and B-tree inserts are not randomly scattered the way
  UUIDv4 inserts are. This matters for the hot tables (`messages`,
  `audit_logs`, `usage_records`).
- UUIDv7 values are **generated in the application layer** (NestJS) before
  insert. PostgreSQL 16 has no built-in UUIDv7 generator, and this
  specification does **not** rely on a database-side default for `id`.
  The Prisma model therefore declares the `id` field as `Uuid` with no
  database-generated default; the application supplies the value.
  This is a deliberate choice: it keeps ID generation identical across
  services and test fixtures, and it avoids depending on a PostgreSQL
  extension for key generation.
- Foreign keys referencing an `id` are `uuid NOT NULL` (unless the relation
  is genuinely optional, in which case the column is nullable and the
  reason is stated in the table).
- Never expose a sequential integer ID to clients as a resource identifier.
  UUIDs are the external identifier everywhere in the API (see `API_SPEC.md`).

### 3.3 Timestamps — `timestamptz` everywhere

- Every timestamp column is `timestamptz`, never `timestamp` (without time
  zone) and never a Unix epoch integer in PostgreSQL.
- Every table has `created_at timestamptz NOT NULL DEFAULT now()`.
- Mutable tables also have `updated_at timestamptz NOT NULL DEFAULT now()`,
  maintained by the application layer (Prisma `@updatedAt`) — not by a
  database trigger, unless a future decision records one. `updated_at`
  must change on every row update, including soft delete.
- All timestamps are stored in UTC by PostgreSQL; presentation in a user's
  local time zone is an application concern.
- Never store a date/time as text, and never store a local time without its
  offset.

### 3.4 Enums

- PostgreSQL native enum types are used for small, stable, closed value
  sets (status, type, role). They are listed in §5.
- Rules:
  - Add a new enum value only by migration (`ALTER TYPE … ADD VALUE`),
    never by editing this document alone.
  - Never rename or remove an enum value in place; deprecate it and stop
    writing it, then remove it in a later major migration if ever.
  - Do **not** use an enum for a value set the product team expects admins
    or users to extend at runtime (for example, custom plan features or
    user-defined labels). Those belong in a table (§9.37) or in `jsonb`.
  - Application code must treat an unknown enum value read from the
    database as an error, not silently coerce it.

### 3.5 Soft delete

Soft delete means: the row stays in the table, `deleted_at` is set to the
deletion time, and ordinary queries exclude it (`WHERE deleted_at IS NULL`).
It is **not** a substitute for hard deletion where the law or the product
requires erasure — see §11.

- Tables with `deleted_at timestamptz NULL` (soft-deletable) are marked
  **Soft delete: yes** in §9. Tables without that column are marked
  **Soft delete: no**; deleting such a row is a hard delete, or the row is
  append-only / historical and is never deleted in place.
- Soft-deleted rows keep their foreign keys intact, so history (audit,
  messages in a conversation the user left, invoices) remains referentially
  consistent.
- Unique constraints on soft-deletable tables must account for `deleted_at`:
  where a value must be reusable after deletion (e.g. a group invite code,
  a username — see `users`), the unique index is partial
  (`WHERE deleted_at IS NULL`) or the uniqueness is scoped accordingly.
  The exact form is stated per table in §9.
- `deleted_at` is set together with an `updated_at` bump. Restoring a row
  clears `deleted_at` (and is itself an auditable event where the table is
  audited — see §9.44).
- Cascading soft delete is an application responsibility, not a database
  `ON DELETE CASCADE`: deleting a parent (e.g. a group) soft-deletes its
  children (members, invites) in the same transaction in application code.
  Database-level `ON DELETE CASCADE` is reserved for hard-deleted,
  wholly-owned child rows (stated per FK in §9) and must never silently
  destroy user content.

### 3.6 Nullability and defaults

- Columns are `NOT NULL` unless the table explicitly says a value is
  genuinely optional. "Unknown yet" is not a reason for nullability — use
  an explicit status value instead.
- `NOT NULL` columns have either a meaningful `DEFAULT` or are always
  supplied by the application at insert time. The default is stated per
  column in §9.
- Empty string is not a substitute for `NULL`: a missing optional value is
  `NULL`; a present-but-empty value is `''` only where the domain says
  empty is meaningful (it almost never is).
- `jsonb` columns default to `'{}'::jsonb` (object) or `'[]'::jsonb` (array),
  never `NULL`, unless the table says otherwise. Application code must
  validate `jsonb` shape before write; PostgreSQL does not validate it
  beyond JSON well-formedness.

### 3.7 Indexing policy

Every index in §9 carries a stated rationale. The general policy:

- Primary keys and unique constraints are indexed automatically; do not
  add a duplicate index on the same leading column(s).
- Foreign keys that are used in joins or in `WHERE` clauses get an index.
  A foreign key that is never queried on its own (rare) is noted as such.
- Hot read paths get composite indexes in query order
  (`(conversation_id, created_at DESC, id DESC)` for a timeline — see §10.1).
  Index column order follows the query: equality columns first, then the
  ordering column(s).
- Partial indexes (`WHERE deleted_at IS NULL`, `WHERE status = '…'`) are
  preferred where a query always filters that way; they are smaller and
  faster than a full index.
- Full-text search uses a `tsvector` column + GIN index only where §9 says
  so (`messages`). Do not add trigram/GIN indexes speculatively.
- Do not add an index "just in case". Each index costs write throughput
  and storage on every insert/update. The indexes in §9 are the design
  set; additions need a query that justifies them (see §14).
- Index definitions in this document are logical (column list + type +
  predicate). Exact PostgreSQL syntax is a migration concern.

### 3.8 Migration policy

- Prisma 6 migrations are the only migration mechanism (see §12.1).
  Migrations are append-only, numbered, and never edited after they have
  been applied anywhere shared.
- Every schema change ships with: the migration, a rollback note (what to
  do if it fails — not necessarily a reverse migration), and a data
  backfill plan if existing rows need new values.
- Destructive changes (drop column/table, change a column type, remove an
  enum value) require a two-step expand/contract migration: first add the
  new shape and dual-write, then — in a later release — remove the old
  shape. See §12.1.
- No migration may contain real user data, credentials, or secrets.
  Seed data is development-only (§12.2).

### 3.9 General rules that apply to every table

Unless a table in §9 says otherwise:

- `id uuid PRIMARY KEY` (UUIDv7, application-generated — §3.2).
- `created_at timestamptz NOT NULL DEFAULT now()`.
- `updated_at timestamptz NOT NULL DEFAULT now()` on mutable tables.
- All foreign keys are `ON DELETE RESTRICT` unless §9 states a different
  action for that FK. `RESTRICT` is the safe default: it prevents
  accidental deletion of a row other rows depend on.
- All text is UTF-8. PostgreSQL database encoding is `UTF8`.
- Money is never a floating-point type. Amounts are integer minor units
  (e.g. cents) in `bigint`, with a 3-letter ISO 4217 `currency` column
  alongside. No `float`/`double precision` column stores money anywhere
  in this schema.
- No table stores a full payment-card number, CVV, or any card secret.
  See §9.38.
- No table stores a plaintext password, a plaintext E2EE private key, or
  plaintext E2EE message content. See §8 and `SECURITY.md`.

## 4. ER overview

### 4.1 Mermaid-style diagram

The diagram below is a logical overview, not a complete FK list. Every
relationship shown here is specified in full in §9 (per table) and §7.
Cardinalities use `||--o{` (one-to-many) and `}o--o{` (many-to-many via a
join table). Tables in `E2EE` (§8) are shown as a separate cluster because
they hold key material only, never message content.

```mermaid
erDiagram
    users ||--o{ user_profiles : has
    users ||--o{ devices : owns
    users ||--o{ sessions : has
    users ||--o{ refresh_tokens : has
    users ||--o{ two_factor : configures
    users ||--o{ push_tokens : registers
    users ||--o{ contacts : owns
    users ||--o{ blocks : blocks
    users ||--o{ notifications : receives
    users ||--o{ subscriptions : holds
    users ||--o{ usage_records : accrues
    users ||--o{ agent_memories : owns
    users ||--o{ agents : creates
    users ||--o{ ai_conversations : has
    users ||--o{ reports : files
    users ||--o{ audit_logs : "is actor in"

    conversations ||--o{ conversation_participants : has
    conversations ||--o{ messages : contains
    users }o--o{ conversations : participates
    messages ||--o{ message_deliveries : has
    messages ||--o{ message_reactions : has
    messages ||--o{ message_edits : has
    messages ||--o{ attachments : has
    messages }o--o{ media_assets : "references via attachments"
    media_assets ||--o{ attachments : referenced-by

    groups ||--o{ group_members : has
    groups ||--o{ group_invites : has
    groups ||--o{ conversations : "maps to 1 group conversation"
    communities ||--o{ community_members : has
    communities ||--o{ groups : contains
    communities ||--o{ channels : contains
    channels ||--o{ channel_members : has
    channels ||--o{ channel_posts : has
    channels ||--o{ conversations : "maps to 1 channel conversation"

    calls ||--o{ call_participants : has
    conversations ||--o{ calls : hosts
    users }o--o{ calls : joins

    ai_providers ||--o{ ai_models : offers
    ai_conversations ||--o{ ai_messages : contains
    ai_models ||--o{ ai_messages : "generated by"
    agents ||--o{ agent_tools : has
    agents ||--o{ agent_runs : executes
    agent_runs ||--o{ agent_run_steps : has
    agents ||--o{ agent_memories : has
    agents ||--o{ workflows : owns

    plans ||--o{ plan_features : defines
    plans ||--o{ subscriptions : "subscribed via"
    subscriptions ||--o{ invoices : bills
    subscriptions ||--o{ usage_records : meters
    plans ||--o{ quotas : "default quotas for"

    admin_roles ||--o{ admin_role_assignments : grants
    users }o--o{ admin_roles : "assigned via assignments"
    feature_flags ||--o{ users : "targets (via jsonb, not FK)"

    identity_keys ||--o{ signed_prekeys : "belongs to device"
    identity_keys ||--o{ one_time_prekeys : "belongs to device"
    conversations ||--o{ sender_keys : "group sender keys for"
```

### 4.2 ASCII overview (same relationships, grouped by domain)

```
IDENTITY & AUTH
  users ──< user_profiles          (1:1, profile extends user)
  users ──< devices                (1:N)
  users ──< sessions               (1:N)
  users ──< refresh_tokens         (1:N)
  users ──< two_factor             (1:1, at most one active row per user)
  users ──< push_tokens            (1:N)
  users ──< admin_role_assignments >── admin_roles   (M:N)

MESSAGING
  users >──< conversation_participants >── conversations
  conversations ──< messages
  messages ──< message_deliveries  (1:N, one row per recipient)
  messages ──< message_reactions   (1:N)
  messages ──< message_edits       (1:N, append-only history)
  messages ──< attachments >── media_assets
  messages ──< messages            (self: reply / thread parent)

SOCIAL GRAPH
  users ──< contacts               (1:N, owner -> contact user)
  users ──< blocks                 (1:N, blocker -> blocked user)
  users ──< reports                (1:N, reporter -> target)

GROUPS / COMMUNITIES / CHANNELS
  users >──< group_members >── groups
  groups ──< group_invites
  communities ──< community_members >── users
  communities ──< groups
  communities ──< channels
  channels ──< channel_members >── users
  channels ──< channel_posts
  groups ── 1:1 ── conversations   (group chat surface)
  channels ── 1:1 ─── conversations (channel discussion surface, where enabled)

CALLS
  conversations ──< calls ──< call_participants >── users

AI
  ai_providers ──< ai_models
  users ──< ai_conversations ──< ai_messages
  users ──< agents ──< agent_tools
  agents ──< agent_runs ──< agent_run_steps
  agents ──< agent_memories
  agents ──< workflows (automations)

BILLING
  plans ──< plan_features         (1:N, feature/quota definitions)
  plans ──< subscriptions >── users
  plans ──< quotas                (1:N, default quota rows)
  users ──< quotas                (1:N, per-user overrides)
  subscriptions ──< invoices
  subscriptions ──< usage_records
  users ──< usage_records

PLATFORM
  audit_logs (append-only; actor -> users, nullable for system actions)
  feature_flags (no FK to users; targeting lives in jsonb — §9.45)
  notifications ──< users (recipient)
  push_tokens ──< users / devices

E2EE (§8 — key material only)
  users ──< devices ──< identity_keys (1:1 per device)
  devices ──< signed_prekeys (1:N, current + previous)
  devices ──< one_time_prekeys (1:N, consumable)
  conversations ──< sender_keys (group sessions; one row per sender per group)
```

### 4.3 Table inventory

54 tables. "Soft delete" and "Audited" are as specified in §9; "Partitioned"
applies to the design intent in §10.

| # | Table | Domain | Soft delete | Partitioned (design) |
|---|---|---|---|---|
| 1 | `users` | Identity | yes | no |
| 2 | `user_profiles` | Identity | no (follows `users`) | no |
| 3 | `devices` | Identity / Auth | yes | no |
| 4 | `sessions` | Auth | no (expiry-driven) | no |
| 5 | `refresh_tokens` | Auth | no (revocation-driven) | no |
| 6 | `two_factor` | Auth | no | no |
| 7 | `conversations` | Messaging | yes | no |
| 8 | `conversation_participants` | Messaging | yes (leave = soft delete) | no |
| 9 | `messages` | Messaging | yes | **yes — by time (§10)** |
| 10 | `message_deliveries` | Messaging | no | yes — by time (§10) |
| 11 | `message_reactions` | Messaging | no (hard delete on un-react) | no |
| 12 | `message_edits` | Messaging | no (append-only) | no |
| 13 | `media_assets` | Media | yes | no |
| 14 | `attachments` | Messaging / Media | no (follows message) | no |
| 15 | `groups` | Groups | yes | no |
| 16 | `group_members` | Groups | yes (leave/kick) | no |
| 17 | `group_invites` | Groups | no (expiry/status-driven) | no |
| 18 | `communities` | Communities | yes | no |
| 19 | `community_members` | Communities | yes | no |
| 20 | `channels` | Channels | yes | no |
| 21 | `channel_members` | Channels | yes | no |
| 22 | `channel_posts` | Channels | yes | no |
| 23 | `calls` | Calls | no (historical record) | no |
| 24 | `call_participants` | Calls | no (historical record) | no |
| 25 | `contacts` | Social graph | no (hard delete on remove) | no |
| 26 | `blocks` | Social graph | no (hard delete on unblock) | no |
| 27 | `reports` | Moderation | no (historical record) | no |
| 28 | `ai_providers` | AI | yes | no |
| 29 | `ai_models` | AI | yes | no |
| 30 | `ai_conversations` | AI | yes | no |
| 31 | `ai_messages` | AI | yes | no |
| 32 | `agents` | AI agents | yes | no |
| 33 | `agent_tools` | AI agents | yes | no |
| 34 | `agent_runs` | AI agents | no (historical record) | no |
| 35 | `agent_run_steps` | AI agents | no (append-only) | no |
| 36 | `agent_memories` | AI agents | yes | no |
| 37 | `workflows` | Automations | yes | no |
| 38 | `subscriptions` | Billing | no (status-driven history) | no |
| 39 | `plans` | Billing | yes | no |
| 40 | `plan_features` | Billing | no (follows plan version) | no |
| 41 | `invoices` | Billing | no (financial record) | no |
| 42 | `payments` | Billing | no (financial record) | no |
| 43 | `usage_records` | Billing / Metering | no (append-only) | yes — by time (§10) |
| 44 | `quotas` | Billing | no | no |
| 45 | `audit_logs` | Platform | no (append-only, never deleted in place) | yes — by time (§10) |
| 46 | `admin_roles` | Admin | yes | no |
| 47 | `admin_role_assignments` | Admin | no (revocation = `revoked_at`) | no |
| 48 | `feature_flags` | Platform | yes | no |
| 49 | `notifications` | Platform | no (status-driven) | no |
| 50 | `push_tokens` | Platform | no (revocation-driven) | no |
| 51 | `identity_keys` | E2EE (§8) | no | no |
| 52 | `signed_prekeys` | E2EE (§8) | no | no |
| 53 | `one_time_prekeys` | E2EE (§8) | no (consumed = deleted) | no |
| 54 | `sender_keys` | E2EE (§8) | no | no |

## 5. Enum catalogue

All enums are PostgreSQL native enum types (§3.4). Values are lowercase
`snake_case`. The list below is the complete set used in §9; no other enum
is introduced without a migration and an update to this section.

| Enum | Values | Used by |
|---|---|---|
| `user_status` | `active`, `suspended`, `deactivated`, `pending_deletion` | `users.status` |
| `auth_provider` | `password`, `google`, `apple`, `github` | `users.auth_provider` — see Open Question OQ-3 |
| `device_platform` | `ios`, `android`, `web`, `macos`, `windows`, `linux` | `devices.platform` |
| `session_status` | `active`, `revoked`, `expired` | `sessions.status` |
| `conversation_type` | `direct`, `group`, `channel`, `community` | `conversations.type` |
| `participant_role` | `member`, `admin`, `owner` | `conversation_participants`, `group_members`, `community_members`, `channel_members` |
| `message_type` | `text`, `image`, `video`, `audio`, `file`, `location`, `contact`, `sticker`, `system`, `call_event`, `poll` | `messages.type` |
| `message_status` | `sent`, `delivered`, `read`, `failed` | `message_deliveries.status` (per-recipient); see §9.10 |
| `reaction_type` | `emoji` — the `emoji` value is stored as text in `message_reactions.emoji`; the enum is reserved for future non-emoji reaction kinds and is **not** required for v0.1 | — (see §9.11) |
| `media_type` | `image`, `video`, `audio`, `file`, `sticker` | `media_assets.media_type` |
| `media_status` | `uploading`, `ready`, `processing`, `failed`, `deleted` | `media_assets.status` |
| `group_privacy` | `public`, `private`, `invite_only` | `groups.privacy` |
| `community_privacy` | `public`, `private` | `communities.privacy` |
| `channel_type` | `broadcast`, `discussion` | `channels.type` |
| `call_type` | `voice`, `video` | `calls.type` |
| `call_status` | `ringing`, `ongoing`, `ended`, `missed`, `declined`, `failed` | `calls.status` |
| `report_status` | `open`, `under_review`, `resolved`, `dismissed` | `reports.status` |
| `report_reason` | `spam`, `harassment`, `hate_speech`, `violence`, `sexual_content`, `misinformation`, `impersonation`, `other` | `reports.reason` |
| `ai_provider_status` | `active`, `disabled`, `degraded` | `ai_providers.status` |
| `ai_message_role` | `user`, `assistant`, `system`, `tool` | `ai_messages.role` |
| `agent_status` | `draft`, `active`, `paused`, `archived` | `agents.status` |
| `agent_run_status` | `queued`, `running`, `succeeded`, `failed`, `cancelled`, `timed_out` | `agent_runs.status` |
| `agent_run_step_type` | `llm_call`, `tool_call`, `memory_read`, `memory_write`, `user_message`, `system_event` | `agent_run_steps.step_type` |
| `workflow_trigger_type` | `schedule`, `message_received`, `keyword`, `manual`, `webhook` | `workflows.trigger_type` |
| `workflow_status` | `active`, `paused`, `archived` | `workflows.status` |
| `plan_slug` | `free`, `plus`, `pro`, `business`, `enterprise` | `plans.slug` |
| `subscription_status` | `active`, `trialing`, `past_due`, `cancelled`, `expired`, `paused` | `subscriptions.status` |
| `invoice_status` | `draft`, `open`, `paid`, `void`, `uncollectible` | `invoices.status` |
| `payment_status` | `succeeded`, `failed`, `pending`, `refunded`, `cancelled` | `payments.status` |
| `usage_event_type` | `ai_message`, `ai_tokens`, `agent_run`, `media_upload_bytes`, `storage_bytes`, `call_minutes`, `message_sent` | `usage_records.event_type` |
| `quota_scope` | `plan`, `user` | `quotas.scope` |
| `notification_type` | `message`, `mention`, `reaction`, `group_invite`, `call_missed`, `subscription`, `system`, `ai_run_finished` | `notifications.type` |
| `audit_action` | See §9.44 — recorded as `text`, not an enum (the action set is open-ended) | `audit_logs.action` |
| `two_factor_method` | `totp` | `two_factor.method` — only `totp` in v0.1; other methods are a future decision |

> Note on `plan_slug`: the five plan slugs are the product's plan identities
> (Free / Plus / Pro / Business / Enterprise). Prices are **not** part of
> this enum and are **not** stored in `plans` as hardcoded values (see §9.39).

## 6. How to read a table specification (§9)

Each table in §9 follows the same layout:

- **Purpose** — what the table is for, in one or two sentences.
- **Soft delete / Audited / Partitioned** — the lifecycle flags from §4.3.
- **Columns** — a table with `name | type | nullability | default | description`.
  Types are PostgreSQL 16 types. `jsonb` columns state their expected shape
  in the description; the database does not enforce that shape.
- **Primary key / Foreign keys / Unique / Check** — stated explicitly.
- **Indexes** — each index with its rationale. An index listed here is a
  design decision; it has not been benchmarked (§1).

Conventions used inside §9 column tables:

- `uuid` = UUIDv7 primary/foreign key (§3.2).
- `timestamptz` = timestamp with time zone (§3.3).
- `text` = unbounded text. A length limit, where one exists, is enforced
  by a `CHECK (char_length(…) <= N)` constraint, not by `varchar(N)` —
  except where a column is defined as `varchar(N)` in the table, in which
  case the limit is the type itself.
- `jsonb` = JSONB. Shape is described, not enforced by the database.
- `bytea` = raw bytes. Used only for E2EE key material (§8) and for
  encrypted secrets where the encryption scheme is defined in `SECURITY.md`.
  No other table stores `bytea`.
- `bigint` = 64-bit integer. Used for counters and for money in minor units.
- `int` = 32-bit integer. Used for small counts and limits where `bigint`
  is unnecessary.

## 7. Relations — summary

This section states cardinality for each major relation. The authoritative
FK definition is the per-table section in §9; if this summary and §9 ever
disagree, §9 governs and the disagreement is a documentation defect to be
fixed, not a design choice.

| Relation | Cardinality | Join / FK | Notes |
|---|---|---|---|
| users — user_profiles | 1 : 1 | `user_profiles.user_id` unique FK | Profile is an extension of the user, not a separate identity |
| users — devices | 1 : N | `devices.user_id` | One user, many devices; each device has its own E2EE identity (§8) |
| users — sessions | 1 : N | `sessions.user_id` | Web/session records; see also `refresh_tokens` |
| users — refresh_tokens | 1 : N | `refresh_tokens.user_id` | Token rotation; one active token per device/session is the intent |
| users — two_factor | 1 : 0..1 | `two_factor.user_id` unique | At most one active TOTP configuration per user |
| users — push_tokens | 1 : N | `push_tokens.user_id` | One row per device token |
| users — conversation_participants — conversations | M : N | `conversation_participants` join table | A user in many conversations; a conversation has many participants |
| conversations — messages | 1 : N | `messages.conversation_id` | Messages belong to exactly one conversation |
| messages — message_deliveries | 1 : N | `message_deliveries.message_id` | One delivery row per recipient per message |
| messages — message_reactions | 1 : N | `message_reactions.message_id` | One row per (message, user, emoji) |
| messages — message_edits | 1 : N | `message_edits.message_id` | Append-only edit history, oldest first |
| messages — attachments — media_assets | M : N via `attachments` | `attachments.message_id`, `attachments.media_asset_id` | A message has many attachments; one asset may be attached to many messages only by explicit re-share (see §9.14) |
| messages — messages (reply) | 1 : N self | `messages.reply_to_message_id` | A message replies to at most one message |
| users — contacts | 1 : N | `contacts.owner_id` → user, `contacts.contact_user_id` → user | Directed: A lists B as a contact; B need not list A |
| users — blocks | 1 : N | `blocks.blocker_id`, `blocks.blocked_id` | Directed block |
| groups — group_members — users | M : N | `group_members` join table | Membership carries a role |
| groups — group_invites | 1 : N | `group_invites.group_id` | Invite codes/links per group |
| communities — community_members — users | M : N | `community_members` join table | |
| communities — groups | 1 : N | `groups.community_id` nullable | A group may belong to a community; standalone groups have `NULL` |
| communities — channels | 1 : N | `channels.community_id` nullable | A channel may belong to a community |
| channels — channel_members — users | M : N | `channel_members` join table | |
| channels — channel_posts | 1 : N | `channel_posts.channel_id` | Broadcast posts; discussion replies live in the channel's conversation |
| conversations — calls | 1 : N | `calls.conversation_id` nullable | A call may be ad-hoc (no conversation) — see §9.23 |
| calls — call_participants — users | M : N | `call_participants` join table | Historical participation record |
| ai_providers — ai_models | 1 : N | `ai_models.provider_id` | A provider offers many models |
| users — ai_conversations | 1 : N | `ai_conversations.user_id` | |
| ai_conversations — ai_messages | 1 : N | `ai_messages.ai_conversation_id` | Ordered by `created_at` / sequence |
| ai_models — ai_messages | 1 : N | `ai_messages.model_id` nullable | The model that produced an assistant message; `NULL` for user messages |
| users — agents | 1 : N | `agents.owner_id` | |
| agents — agent_tools | 1 : N | `agent_tools.agent_id` | Tool bindings per agent |
| agents — agent_runs | 1 : N | `agent_runs.agent_id` | |
| agent_runs — agent_run_steps | 1 : N | `agent_run_steps.agent_run_id` | Append-only step log, ordered by `step_index` |
| agents — agent_memories | 1 : N | `agent_memories.agent_id` | Scoped also to `user_id` — see §9.36 |
| agents — workflows | 1 : N | `workflows.agent_id` nullable | A workflow may run without an agent (trigger-only) |
| plans — plan_features | 1 : N | `plan_features.plan_id` | Feature/quota definitions per plan |
| plans — subscriptions | 1 : N | `subscriptions.plan_id` | Historical: a user may have many subscriptions over time, one active at a time (enforced in application code + partial unique index — §9.38) |
| users — subscriptions | 1 : N | `subscriptions.user_id` | Same history note |
| subscriptions — invoices | 1 : N | `invoices.subscription_id` | |
| invoices — payments | 1 : N | `payments.invoice_id` | One invoice may have several payment attempts |
| subscriptions — usage_records | 1 : N | `usage_records.subscription_id` nullable | Usage may exist before/without a subscription (Free plan) |
| users — usage_records | 1 : N | `usage_records.user_id` | Metering is per user |
| plans — quotas | 1 : N | `quotas.plan_id` nullable | Plan-default quotas |
| users — quotas | 1 : N | `quotas.user_id` nullable | Per-user overrides; exactly one of `plan_id` / `user_id` is set — §9.44 |
| admin_roles — admin_role_assignments — users | M : N | `admin_role_assignments` join table | Assignment carries grant/revoke timestamps |
| users — notifications | 1 : N | `notifications.recipient_id` | Recipient is always a user |
| users — reports | 1 : N | `reports.reporter_id` | Reporter; target is polymorphic — see §9.27 |
| users — audit_logs | 1 : N | `audit_logs.actor_user_id` nullable | `NULL` = system/automated action |
| devices — identity_keys | 1 : 1 | `identity_keys.device_id` unique | §8 |
| devices — signed_prekeys | 1 : N | `signed_prekeys.device_id` | §8 |
| devices — one_time_prekeys | 1 : N | `one_time_prekeys.device_id` | §8 |
| conversations — sender_keys | 1 : N | `sender_keys.conversation_id` | §8, group sessions only |

Referential actions: the default is `ON DELETE RESTRICT` (§3.9). The
exceptions are stated per FK in §9 and are, in every case, either
`ON DELETE CASCADE` for a wholly-owned child that has no meaning without
its parent (e.g. `message_deliveries` when a message is hard-deleted), or
`ON DELETE SET NULL` where the child must survive the parent's removal
(e.g. `ai_messages.model_id` when a model is retired).

## 8. E2EE key tables — Signal Protocol (libsignal)

This section is normative for what the server stores and what it must
never store. The cryptography itself is specified in `SECURITY.md`; this
section specifies only the data model.

### 8.1 What the server stores

Only **public** key material, and only the minimum needed for the
X3DH / Double Ratchet handshake and for group Sender Keys:

| Table | Stores (public material) |
|---|---|
| `identity_keys` (§9.51) | Long-term public identity key per device, plus its fingerprint (hash) for verification display. |
| `signed_prekeys` (§9.52) | Signed prekey public key + signature, per device, with a key ID and rotation timestamps. |
| `one_time_prekeys` (§9.53) | One-time prekey public keys, per device, each with a key ID. Consumed on first use. |
| `sender_keys` (§9.54) | Group sender-key public material (chain key / message key ciphertext is client-generated; the server stores the sender-key *distribution message* blob as an opaque, client-encrypted payload — see §9.54 for the exact boundary). |

### 8.2 What the server NEVER stores

The following must never appear in any table in this schema, in any
migration, seed, log, or backup:

- Any E2EE **private key** (identity private key, signed-prekey private
  key, one-time-prekey private key, ratchet private key, sender-key
  private material).
- **Plaintext E2EE message content.** `messages.body` / `messages.body_ciphertext`
  holds ciphertext only for E2EE conversations (see §9.9). The server
  cannot decrypt it, and no column exists for a plaintext copy.
- Plaintext media that was E2EE-encrypted by the client. `media_assets`
  holds an S3 reference and metadata (size, MIME type) only; the object
  itself is client-encrypted before upload where E2EE applies.
- Key-escrow material, recovery keys, or any copy of a user's private
  key "for backup" unless `SECURITY.md` explicitly defines such a
  (user-controlled, client-encrypted) mechanism in a future version.
  No such mechanism exists in v0.1.
- Passwords in plaintext (see `users.password_hash`, §9.1 — only a
  salted hash is stored).

If a future feature appears to require any item in this list, it is a
security-design change requiring a `SECURITY.md` update and a new
schema version — it is not a matter of adding a column.

### 8.3 Key lifecycle notes (data-model consequences)

- **One identity per device, not per user.** A user with three devices
  has three `identity_keys` rows (one per `devices` row). Key lookup is
  always `(user_id, device_id)`.
- **Signed prekey rotation** creates a new row; the previous row is kept
  until its rotation window expires (see §9.52 `superseded_at`), then it
  may be hard-deleted. There is no soft delete on key tables.
- **One-time prekeys are consumable.** Claiming one deletes it
  (`DELETE`, not a status flag) so it cannot be claimed twice. The
  count of remaining one-time prekeys per device is therefore
  `COUNT(*) WHERE device_id = …`, and clients must top it up — the
  server does not generate prekeys.
- **Sender keys are per (conversation, sender device).** A sender key is
  created when a device first sends to a group and is replaced on
  membership change (member added/removed) — the old row is deleted and
  a new one created. See §9.54.
- Key tables have **no `updated_at`** where the row is immutable after
  creation (identity keys, one-time prekeys). Mutable key rows
  (`signed_prekeys`) have one, as stated in §9.


## 9. Tables

### 9.1 `users`

**Purpose.** The account identity for a person (or, for Enterprise, a
provisioned member). One row per account. Authentication identity lives
here; display/profile data lives in `user_profiles` (§9.2).

**Soft delete:** yes (`deleted_at`). **Audited:** yes — create, status
change, deletion, and restoration are written to `audit_logs`.

| Column | Type | Null | Default | Description |
|---|---|---|---|---|
| `id` | `uuid` | NOT NULL | — (app-generated UUIDv7) | Primary key. |
| `email` | `citext` | NOT NULL | — | Login email, case-insensitive. Unique among non-deleted users. See note on `citext` below. |
| `email_verified_at` | `timestamptz` | NULL | NULL | When the email was verified; `NULL` = unverified. |
| `phone_e164` | `text` | NULL | NULL | Phone in E.164 format (`+…`), if supplied. Unique when present. |
| `phone_verified_at` | `timestamptz` | NULL | NULL | When the phone was verified; `NULL` = unverified / not supplied. |
| `password_hash` | `text` | NULL | NULL | Salted password hash (algorithm in `SECURITY.md`). `NULL` only for accounts that have never set a password (e.g. OAuth-only accounts). Never a plaintext password. |
| `username` | `citext` | NULL | NULL | Public handle, case-insensitive. Unique when present among non-deleted users. Nullable because a user may not have chosen one yet. |
| `display_name` | `text` | NULL | NULL | Display name as typed by the user; may duplicate other users'. |
| `auth_provider` | `auth_provider` | NOT NULL | `'password'` | How the account was created / primarily signs in. See OQ-3. |
| `status` | `user_status` | NOT NULL | `'active'` | `active` / `suspended` / `deactivated` / `pending_deletion`. Suspended users cannot sign in or send; deactivated is user-initiated. |
| `is_admin` | `boolean` | NOT NULL | `false` | Convenience flag for "holds any admin role". The authoritative grant is `admin_role_assignments` (§9.47); this flag is derived and must be kept in sync by the application. Do not use it as the sole authorisation check — see `SECURITY.md`. |
| `last_seen_at` | `timestamptz` | NULL | NULL | Last activity timestamp, for presence. Updated opportunistically, not on every request. |
| `deleted_at` | `timestamptz` | NULL | NULL | Soft-delete timestamp; `NULL` = not deleted. |
| `created_at` | `timestamptz` | NOT NULL | `now()` | |
| `updated_at` | `timestamptz` | NOT NULL | `now()` | |

- **Primary key:** `id`.
- **Foreign keys:** none.
- **Unique:** `uq_users_email` on (`email`) `WHERE deleted_at IS NULL`;
  `uq_users_username` on (`username`) `WHERE deleted_at IS NULL`;
  `uq_users_phone_e164` on (`phone_e164`) `WHERE deleted_at IS NULL AND phone_e164 IS NOT NULL`.
  Partial unique indexes are used so a deleted account's email/username/phone
  can be reused by a new account, while two live accounts can never collide.
- **Check:** `chk_users_email_format` — `email ~* '^[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}$'`
  (a basic shape check; deliverability is not checked by the database);
  `chk_users_phone_format` — `phone_e164 IS NULL OR phone_e164 ~ '^\+[1-9][0-9]{6,14}$'`.
- **Indexes:**
  - `idx_users_status` on (`status`) — admin user lists and suspension sweeps.
  - `idx_users_created_at` on (`created_at DESC`) — admin / growth queries.
  - `idx_users_last_seen_at` on (`last_seen_at`) — presence / inactivity sweeps (partial: `WHERE deleted_at IS NULL`).
- **Notes.**
  - `citext` requires the PostgreSQL `citext` extension. If the extension
    is not enabled in a given environment, the migration must enable it
    (`CREATE EXTENSION IF NOT EXISTS citext`) or the column type must be
    changed to `text` with application-level lower-casing — a decision to
    record in the migration, not silently in code. See OQ-7.
  - Deleting a user is a multi-step process (§11): status moves to
    `pending_deletion`, then after the retention window the row is
    anonymised/hard-deleted. `deleted_at` alone does not satisfy erasure.

### 9.2 `user_profiles`

**Purpose.** Public / semi-public profile data for a user, separated from
the authentication identity in `users` so that profile reads do not touch
credential columns and profile changes do not churn the `users` row.

**Soft delete:** no — follows `users` (hard-deleted / anonymised with the
user, §11). **Audited:** no (profile edits are ordinary user actions;
only admin edits to another user's profile are audited).

| Column | Type | Null | Default | Description |
|---|---|---|---|---|
| `id` | `uuid` | NOT NULL | — (app-generated UUIDv7) | Primary key. |
| `user_id` | `uuid` | NOT NULL | — | FK to `users.id`. One profile per user. |
| `bio` | `text` | NULL | NULL | Free-text bio. Max 500 chars — `CHECK (char_length(bio) <= 500)`. |
| `avatar_media_asset_id` | `uuid` | NULL | NULL | FK to `media_assets.id` (`ON DELETE SET NULL`). The current avatar image. `NULL` = no avatar. |
| `banner_media_asset_id` | `uuid` | NULL | NULL | FK to `media_assets.id` (`ON DELETE SET NULL`). Optional profile banner. |
| `website_url` | `text` | NULL | NULL | Optional link. Validated as a URL by the application, not the DB. |
| `location_text` | `text` | NULL | NULL | Free-text location as typed by the user (not a geocode). |
| `locale` | `text` | NULL | NULL | Preferred locale, e.g. `en`, `ar`. Application-validated against a locale list. |
| `timezone` | `text` | NULL | NULL | IANA time-zone name, e.g. `Asia/Riyadh`. Application-validated. |
| `is_public` | `boolean` | NOT NULL | `true` | Whether the profile is discoverable by non-contacts. |
| `metadata` | `jsonb` | NOT NULL | `'{}'::jsonb` | Extensible profile fields (e.g. custom links). Shape is application-defined; keys must be documented in `API_SPEC.md` before use. |
| `created_at` | `timestamptz` | NOT NULL | `now()` | |
| `updated_at` | `timestamptz` | NOT NULL | `now()` | |

- **Primary key:** `id`.
- **Foreign keys:** `fk_user_profiles_user` — `user_id → users.id`
  `ON DELETE CASCADE` (a profile has no meaning without its user);
  `fk_user_profiles_avatar` — `avatar_media_asset_id → media_assets.id`
  `ON DELETE SET NULL`; same for `banner_media_asset_id`.
- **Unique:** `uq_user_profiles_user_id` on (`user_id`).
- **Check:** `chk_user_profiles_bio_length` — `bio IS NULL OR char_length(bio) <= 500`.
- **Indexes:** none beyond the unique index on `user_id` (profile lookup
  is always by user).

### 9.3 `devices`

**Purpose.** A registered client device for a user (phone, desktop, web
session device). Devices are the unit of E2EE identity: each device has
its own identity key (§8, §9.51).

**Soft delete:** yes — unregistering a device soft-deletes it; its key
material is then removed under the rules in §8.3 / §9.51–9.53.
**Audited:** yes — device registration and removal.

| Column | Type | Null | Default | Description |
|---|---|---|---|---|
| `id` | `uuid` | NOT NULL | — (app-generated UUIDv7) | Primary key. |
| `user_id` | `uuid` | NOT NULL | — | FK to `users.id`. |
| `device_name` | `text` | NULL | NULL | User-visible name, e.g. "Ibrahim's iPhone". |
| `platform` | `device_platform` | NOT NULL | — | `ios` / `android` / `web` / `macos` / `windows` / `linux`. |
| `app_version` | `text` | NULL | NULL | Client app version string, for support/deprecation. |
| `device_fingerprint` | `text` | NULL | NULL | Opaque client-supplied fingerprint, if the client provides one. Not a secret; not used as an authentication factor on its own (see `SECURITY.md`). |
| `last_active_at` | `timestamptz` | NULL | NULL | Last seen activity from this device. |
| `is_current` | `boolean` | NOT NULL | `false` | Whether this is the device that created the current session. Denormalised convenience flag; the session table is authoritative. |
| `deleted_at` | `timestamptz` | NULL | NULL | Soft-delete timestamp. |
| `created_at` | `timestamptz` | NOT NULL | `now()` | |
| `updated_at` | `timestamptz` | NOT NULL | `now()` | |

- **Primary key:** `id`.
- **Foreign keys:** `fk_devices_user` — `user_id → users.id` `ON DELETE CASCADE`
  (devices belong wholly to the user; account deletion removes them — §11).
- **Unique:** none (a user may register the same platform twice).
- **Indexes:**
  - `idx_devices_user_id` on (`user_id`, `last_active_at DESC`) — "list my devices", most-recent-first.
  - `idx_devices_user_active` on (`user_id`) `WHERE deleted_at IS NULL` — active-device enumeration for push / E2EE fan-out.

### 9.4 `sessions`

**Purpose.** Server-side session records for authenticated clients
(web sessions and any session-based client). Token-based mobile clients
use `refresh_tokens` (§9.5); a session may exist alongside a refresh
token for the same device — the two tables are not interchangeable.

**Soft delete:** no — sessions expire or are revoked; rows are pruned by
a scheduled job after expiry + retention (see §11.2).
**Audited:** yes — creation from a new device/IP and revocation.

| Column | Type | Null | Default | Description |
|---|---|---|---|---|
| `id` | `uuid` | NOT NULL | — (app-generated UUIDv7) | Primary key. |
| `user_id` | `uuid` | NOT NULL | — | FK to `users.id`. |
| `device_id` | `uuid` | NULL | NULL | FK to `devices.id` (`ON DELETE SET NULL`). `NULL` for sessions not bound to a registered device. |
| `status` | `session_status` | NOT NULL | `'active'` | `active` / `revoked` / `expired`. |
| `ip_address` | `inet` | NULL | NULL | IP at creation, for security display ("active sessions"). |
| `user_agent` | `text` | NULL | NULL | User-Agent at creation. |
| `expires_at` | `timestamptz` | NOT NULL | — | Absolute expiry. No session is valid after this. |
| `revoked_at` | `timestamptz` | NULL | NULL | When revoked, if revoked (as opposed to expired). |
| `last_activity_at` | `timestamptz` | NULL | NULL | Last request seen on this session. |
| `created_at` | `timestamptz` | NOT NULL | `now()` | |

- **Primary key:** `id`.
- **Foreign keys:** `fk_sessions_user` — `user_id → users.id` `ON DELETE CASCADE`;
  `fk_sessions_device` — `device_id → devices.id` `ON DELETE SET NULL`.
- **Unique:** none.
- **Check:** `chk_sessions_revoked` — `status <> 'revoked' OR revoked_at IS NOT NULL`.
- **Indexes:**
  - `idx_sessions_user_active` on (`user_id`, `expires_at`) `WHERE status = 'active'` — "list my active sessions" and session validation.
  - `idx_sessions_expires_at` on (`expires_at`) `WHERE status = 'active'` — expiry sweeper job.

### 9.5 `refresh_tokens`

**Purpose.** Rotating refresh tokens for token-based authentication.
Only a **hash** of the token is stored — never the token itself.
See `SECURITY.md` for the hashing and rotation scheme; this table stores
the outcome of that scheme.

**Soft delete:** no — revocation is `revoked_at` / `status`-equivalent;
expired rows are pruned by a scheduled job.
**Audited:** yes — revocation of all tokens for a user (e.g. after a
password change or a security event).

| Column | Type | Null | Default | Description |
|---|---|---|---|---|
| `id` | `uuid` | NOT NULL | — (app-generated UUIDv7) | Primary key. |
| `user_id` | `uuid` | NOT NULL | — | FK to `users.id`. |
| `device_id` | `uuid` | NULL | NULL | FK to `devices.id` (`ON DELETE SET NULL`). |
| `token_hash` | `text` | NOT NULL | — | Hash of the refresh token (SHA-256 or as specified in `SECURITY.md`). The raw token is never stored. |
| `family_id` | `uuid` | NOT NULL | — | Token family: all rotations of one login share a `family_id`. Reuse of an old token in a family invalidates the whole family (reuse detection — see `SECURITY.md`). |
| `expires_at` | `timestamptz` | NOT NULL | — | Absolute expiry. |
| `revoked_at` | `timestamptz` | NULL | NULL | When revoked, if revoked. |
| `replaced_by_token_id` | `uuid` | NULL | NULL | FK to `refresh_tokens.id` (`ON DELETE SET NULL`) — the token that replaced this one on rotation. Forms the rotation chain. |
| `created_at` | `timestamptz` | NOT NULL | `now()` | |
| `updated_at` | `timestamptz` | NOT NULL | `now()` | |

- **Primary key:** `id`.
- **Foreign keys:** `fk_refresh_tokens_user` — `user_id → users.id` `ON DELETE CASCADE`;
  `fk_refresh_tokens_device` — `device_id → devices.id` `ON DELETE SET NULL`;
  `fk_refresh_tokens_replaced_by` — `replaced_by_token_id → refresh_tokens.id` `ON DELETE SET NULL`.
- **Unique:** `uq_refresh_tokens_token_hash` on (`token_hash`).
- **Check:** `chk_refresh_tokens_expiry` — `expires_at > created_at`.
- **Indexes:**
  - `idx_refresh_tokens_user_family` on (`user_id`, `family_id`, `created_at DESC`) — family lookup for rotation / reuse detection.
  - `idx_refresh_tokens_expires_at` on (`expires_at`) `WHERE revoked_at IS NULL` — expiry pruning.

### 9.6 `two_factor`

**Purpose.** Two-factor authentication configuration per user. v0.1
supports TOTP only (`method = 'totp'`). The TOTP secret is stored
**encrypted**; the encryption scheme, key management, and rotation are
defined in `SECURITY.md` — this document records only that the column
holds ciphertext, never a plaintext secret.

**Soft delete:** no — disabling 2FA hard-deletes the row (after audit).
**Audited:** yes — enable, disable, and recovery-code regeneration.

| Column | Type | Null | Default | Description |
|---|---|---|---|---|
| `id` | `uuid` | NOT NULL | — (app-generated UUIDv7) | Primary key. |
| `user_id` | `uuid` | NOT NULL | — | FK to `users.id`. One active row per user. |
| `method` | `two_factor_method` | NOT NULL | `'totp'` | Only `totp` in v0.1. |
| `secret_encrypted` | `bytea` | NOT NULL | — | **Encrypted** TOTP secret (ciphertext). Never a plaintext secret. Encryption at rest is a `SECURITY.md` matter. |
| `is_enabled` | `boolean` | NOT NULL | `false` | Whether 2FA is currently enforced for this user. A row may exist in a "set up but not yet confirmed" state with `is_enabled = false`. |
| `verified_at` | `timestamptz` | NULL | NULL | When the user confirmed the TOTP setup by entering a valid code. |
| `recovery_codes_hash` | `text[]` | NOT NULL | `'{}'` | Hashes of single-use recovery codes (one hash per code). Plaintext codes are shown to the user once at generation and never stored. |
| `last_used_at` | `timestamptz` | NULL | NULL | Last successful 2FA verification, for security display. |
| `created_at` | `timestamptz` | NOT NULL | `now()` | |
| `updated_at` | `timestamptz` | NOT NULL | `now()` | |

- **Primary key:** `id`.
- **Foreign keys:** `fk_two_factor_user` — `user_id → users.id` `ON DELETE CASCADE`.
- **Unique:** `uq_two_factor_user_id` on (`user_id`).
- **Check:** `chk_two_factor_enabled` — `is_enabled = false OR verified_at IS NOT NULL`
  (2FA cannot be enabled before it has been verified).
- **Indexes:** none beyond the unique index on `user_id`.
- **Notes.** Backup codes are single-use: using one removes its hash from
  the array. Regenerating codes replaces the whole array. The application
  must never log `secret_encrypted` or a recovery code.

### 9.7 `conversations`

**Purpose.** A conversation — the container for messages. One row per
1:1 conversation, per group chat, per channel discussion, and per
community conversation surface. The `type` distinguishes the surface;
the group/channel/community it belongs to (if any) is recorded in the
nullable FKs below, so the same table serves all surfaces without
duplicating the message model.

**Soft delete:** yes. **Audited:** no (ordinary user action; admin
deletion of a conversation is audited).

| Column | Type | Null | Default | Description |
|---|---|---|---|---|
| `id` | `uuid` | NOT NULL | — (app-generated UUIDv7) | Primary key. |
| `type` | `conversation_type` | NOT NULL | — | `direct` / `group` / `channel` / `community`. |
| `title` | `text` | NULL | NULL | Display title. For `direct`, usually `NULL` (the title is derived from the other participant). For groups/channels, the group/channel name may be denormalised here — see note. |
| `group_id` | `uuid` | NULL | NULL | FK to `groups.id` (`ON DELETE SET NULL`). Set only when `type = 'group'`. |
| `channel_id` | `uuid` | NULL | NULL | FK to `channels.id` (`ON DELETE SET NULL`). Set only when `type = 'channel'`. |
| `community_id` | `uuid` | NULL | NULL | FK to `communities.id` (`ON DELETE SET NULL`). Set only when `type = 'community'`. |
| `created_by_id` | `uuid` | NULL | NULL | FK to `users.id` (`ON DELETE SET NULL`). Creator. `NULL` for system-created conversations. |
| `last_message_id` | `uuid` | NULL | NULL | FK to `messages.id` (`ON DELETE SET NULL`). Denormalised pointer to the latest message, for conversation-list rendering without a per-conversation subquery. Maintained by the application on message insert/delete. May lag briefly under concurrency; the message table is authoritative. |
| `last_message_at` | `timestamptz` | NULL | NULL | Denormalised timestamp of the latest message, for conversation-list ordering. Same maintenance/lag note as `last_message_id`. |
| `is_archived_by_default` | `boolean` | NOT NULL | `false` | Reserved; per-user archiving lives in `conversation_participants.is_archived` (§9.8). |
| `metadata` | `jsonb` | NOT NULL | `'{}'::jsonb` | Surface-specific settings (e.g. slow-mode, disappearing-message timer — see OQ-5). Keys must be documented in `API_SPEC.md` before use. |
| `deleted_at` | `timestamptz` | NULL | NULL | Soft-delete timestamp. |
| `created_at` | `timestamptz` | NOT NULL | `now()` | |
| `updated_at` | `timestamptz` | NOT NULL | `now()` | |

- **Primary key:** `id`.
- **Foreign keys:** `group_id → groups.id`, `channel_id → channels.id`,
  `community_id → communities.id`, `created_by_id → users.id`,
  `last_message_id → messages.id` — all `ON DELETE SET NULL` except as noted.
- **Unique:** `uq_conversations_group_id` on (`group_id`) `WHERE group_id IS NOT NULL AND deleted_at IS NULL`;
  `uq_conversations_channel_id` on (`channel_id`) `WHERE channel_id IS NOT NULL AND deleted_at IS NULL`.
  (At most one live conversation per group / per channel. Direct
  conversations have no such constraint — uniqueness of a 1:1 pair is
  enforced in application code and is Open Question OQ-1.)
- **Check:** `chk_conversations_type_link` — the link column matches the
  type: `(type = 'group') = (group_id IS NOT NULL)` AND
  `(type = 'channel') = (channel_id IS NOT NULL)` AND
  `(type = 'community') = (community_id IS NOT NULL)` AND
  `(type = 'direct') = (group_id IS NULL AND channel_id IS NULL AND community_id IS NULL)`.
- **Indexes:**
  - `idx_conversations_last_message_at` on (`last_message_at DESC NULLS LAST`) — conversation-list ordering (combined with participant filtering — see §9.8).
  - `idx_conversations_group_id` on (`group_id`) `WHERE deleted_at IS NULL`.
  - `idx_conversations_channel_id` on (`channel_id`) `WHERE deleted_at IS NULL`.
- **Notes.** The denormalised `title` duplicates the group/channel name
  by design, so that renaming a group does not rewrite conversation
  history and so that a conversation list can render without joining
  three tables. If the product decides the title must always follow the
  group name, remove this column and derive the title at read time —
  record that decision in §14.

### 9.8 `conversation_participants`

**Purpose.** Membership of a user in a conversation, with per-user
conversation state (role, mute, archive, last-read pointer). This is
the join table for the users ↔ conversations many-to-many, and the
place where "unread" is computed from (see §10.2).

**Soft delete:** yes — leaving a conversation sets `deleted_at` (and
`left_at`); re-joining clears it. The row is kept so that re-join and
history remain possible.
**Audited:** no.

| Column | Type | Null | Default | Description |
|---|---|---|---|---|
| `id` | `uuid` | NOT NULL | — (app-generated UUIDv7) | Primary key. (A composite PK on `(conversation_id, user_id)` was considered and rejected: a surrogate `id` keeps the row stable across leave/re-join and simplifies FK references from other tables.) |
| `conversation_id` | `uuid` | NOT NULL | — | FK to `conversations.id`. |
| `user_id` | `uuid` | NOT NULL | — | FK to `users.id`. |
| `role` | `participant_role` | NOT NULL | `'member'` | `member` / `admin` / `owner` within this conversation. For `direct` conversations the role is informational only. |
| `joined_at` | `timestamptz` | NOT NULL | `now()` | When the user (most recently) joined. |
| `left_at` | `timestamptz` | NULL | NULL | When the user left, if they left. Mirrors `deleted_at` for this table. |
| `last_read_message_id` | `uuid` | NULL | NULL | FK to `messages.id` (`ON DELETE SET NULL`). The newest message this user has read. Unread count = messages after this pointer (see §10.2). |
| `last_read_at` | `timestamptz` | NULL | NULL | When the read pointer was last advanced. |
| `is_muted` | `boolean` | NOT NULL | `false` | Per-user mute for this conversation. |
| `is_archived` | `boolean` | NOT NULL | `false` | Per-user archive flag. |
| `is_pinned` | `boolean` | NOT NULL | `false` | Per-user pin flag. |
| `deleted_at` | `timestamptz` | NULL | NULL | Soft-delete timestamp (= left). |
| `created_at` | `timestamptz` | NOT NULL | `now()` | |
| `updated_at` | `timestamptz` | NOT NULL | `now()` | |

- **Primary key:** `id`.
- **Foreign keys:** `fk_conversation_participants_conversation` —
  `conversation_id → conversations.id` `ON DELETE CASCADE`;
  `fk_conversation_participants_user` — `user_id → users.id` `ON DELETE CASCADE`;
  `fk_conversation_participants_last_read` — `last_read_message_id → messages.id` `ON DELETE SET NULL`.
- **Unique:** `uq_conversation_participants_pair` on
  (`conversation_id`, `user_id`) `WHERE deleted_at IS NULL` — a user has
  at most one live membership per conversation. (Historical leave/re-join
  rows are kept with `deleted_at` set, so the partial index is required.)
- **Check:** `chk_participants_left` — `deleted_at IS NULL OR left_at IS NOT NULL`.
- **Indexes:**
  - `idx_participants_user_conversations` on (`user_id`, `conversation_id`) `WHERE deleted_at IS NULL` — "my conversations" (joined to `conversations.last_message_at` for ordering; see example query §13.1).
  - `idx_participants_conversation_users` on (`conversation_id`, `user_id`) `WHERE deleted_at IS NULL` — "who is in this conversation" / fan-out for delivery.
  - `idx_participants_last_read` on (`last_read_message_id`) — read-receipt updates.

### 9.9 `messages`

**Purpose.** A single message in a conversation. The hottest table in
the system and the primary partitioning candidate (§10). For E2EE
conversations `body_ciphertext` holds ciphertext only — there is no
plaintext column (see §8.2).

**Soft delete:** yes — deleting a message for everyone sets `deleted_at`
and clears the content columns in the same transaction (see note).
For "delete for me" the row stays and the per-user hide is recorded
elsewhere — see Open Question OQ-2.
**Audited:** no for ordinary messages; moderation deletion is recorded
in `reports` / `audit_logs` by the acting admin.

| Column | Type | Null | Default | Description |
|---|---|---|---|---|
| `id` | `uuid` | NOT NULL | — (app-generated UUIDv7) | Primary key. Time-ordered (UUIDv7), so `id` order approximates send order. |
| `conversation_id` | `uuid` | NOT NULL | — | FK to `conversations.id`. Partition key companion — see §10. |
| `sender_id` | `uuid` | NULL | NULL | FK to `users.id` (`ON DELETE SET NULL`). `NULL` only for system messages (`type = 'system'` / `'call_event'`). |
| `type` | `message_type` | NOT NULL | `'text'` | `text` / `image` / `video` / `audio` / `file` / `location` / `contact` / `sticker` / `system` / `call_event` / `poll`. |
| `body` | `text` | NULL | NULL | Plaintext body — **only for non-E2EE conversations** (e.g. channel posts mirrored here, AI-adjacent system messages, or conversations where E2EE is not enabled). `NULL` for E2EE messages and for media-only messages. Max 10,000 chars — enforced by check below. |
| `body_ciphertext` | `bytea` | NULL | NULL | E2EE ciphertext (Signal Protocol envelope bytes). Present only for E2EE conversations. The server cannot decrypt it. Exactly one of `body` / `body_ciphertext` is set for a text-bearing message; media-only messages may have neither (the media lives in `attachments`). |
| `reply_to_message_id` | `uuid` | NULL | NULL | FK to `messages.id` (`ON DELETE SET NULL`). The message this replies to, if any. Must belong to the same conversation (enforced in application code). |
| `thread_parent_id` | `uuid` | NULL | NULL | FK to `messages.id` (`ON DELETE SET NULL`). Thread root, if threaded replies are used. `NULL` for top-level messages. See OQ-6. |
| `is_edited` | `boolean` | NOT NULL | `false` | Whether the message has been edited. History lives in `message_edits` (§9.12). |
| `edited_at` | `timestamptz` | NULL | NULL | Last edit time. |
| `is_forwarded` | `boolean` | NOT NULL | `false` | Whether this message is a forward of another message. The original is not linked by FK in v0.1 — see OQ-6. |
| `metadata` | `jsonb` | NOT NULL | `'{}'::jsonb` | Type-specific payload: `location` coordinates, `contact` reference, `poll` definition/options, `call_event` call reference, sticker pack ID. Shape per `type` must be documented in `API_SPEC.md` before use. |
| `search_vector` | `tsvector` | NULL | NULL | Full-text search vector over `body` (non-E2EE only). Maintained by the application on insert/update, or by a generated column in a future migration — see §10.3. `NULL` for E2EE messages (they are not searchable server-side). |
| `deleted_at` | `timestamptz` | NULL | NULL | Soft-delete timestamp ("deleted for everyone"). |
| `created_at` | `timestamptz` | NOT NULL | `now()` | Send time. The timeline ordering key (with `id` as tie-breaker). |
| `updated_at` | `timestamptz` | NOT NULL | `now()` | |

- **Primary key:** `id`. (With partitioning by time — §10 — the PK becomes
  `(id, created_at)` on the partitioned table; the logical PK remains `id`.)
- **Foreign keys:** `fk_messages_conversation` — `conversation_id → conversations.id`
  `ON DELETE CASCADE` (messages belong wholly to the conversation);
  `fk_messages_sender` — `sender_id → users.id` `ON DELETE SET NULL`
  (a deleted user's messages remain, attributed to a tombstone sender);
  `fk_messages_reply_to` / `fk_messages_thread_parent` — self-FKs
  `ON DELETE SET NULL`.
- **Unique:** none.
- **Check:**
  - `chk_messages_body_length` — `body IS NULL OR char_length(body) <= 10000`.
  - `chk_messages_body_xor_cipher` — `body IS NULL OR body_ciphertext IS NULL`
    (a message does not carry both a plaintext body and ciphertext).
  - `chk_messages_system_sender` — `type NOT IN ('system', 'call_event') OR sender_id IS NULL OR true`
    — intentionally permissive in v0.1: system messages *may* carry a
    sender for audit display. Tighten only by a recorded decision.
- **Indexes** (rationale in §10; these are the design set, not measured):
  - `idx_messages_conversation_timeline` on (`conversation_id`, `created_at DESC`, `id DESC`) — the conversation timeline query (§13.1). This is the single most important index in the system.
  - `idx_messages_sender_created` on (`sender_id`, `created_at DESC`) `WHERE deleted_at IS NULL` — "messages by user" (profile / moderation views).
  - `idx_messages_search` — GIN on (`search_vector`) `WHERE search_vector IS NOT NULL` — full-text search over non-E2EE bodies (§10.3).
  - `idx_messages_reply_to` on (`reply_to_message_id`) `WHERE deleted_at IS NULL` — reply threading.
- **Notes.**
  - Soft-deleting a message ("delete for everyone") must, in the same
    transaction: set `deleted_at`, set `body = NULL`,
    `body_ciphertext = NULL`, `metadata = '{}'::jsonb`, and set
    `is_edited = false`. Attachments for the message are soft-deleted via
    `media_assets` where the asset is owned by this message (see §9.13).
    Delivery/reaction/edit rows are retained as history.
  - `created_at` is the ordering key. Clients must not rely on wall-clock
    equality: two messages can share a `created_at`; the tie-breaker is
    `id` (UUIDv7 ordering). Pagination is keyset-based
    (`(created_at, id) < (?, ?)`), never `OFFSET` — see §13.1.

### 9.10 `message_deliveries`

**Purpose.** Per-recipient delivery/read receipt for a message. One row
per (message, recipient). This is the table named "message_status /
deliveries" in the task: the per-message aggregate status is derived
from these rows, not stored separately.

**Soft delete:** no — rows are historical; a message's soft delete does
not delete its delivery rows.
**Audited:** no.

| Column | Type | Null | Default | Description |
|---|---|---|---|---|
| `id` | `uuid` | NOT NULL | — (app-generated UUIDv7) | Primary key. |
| `message_id` | `uuid` | NOT NULL | — | FK to `messages.id`. |
| `recipient_id` | `uuid` | NOT NULL | — | FK to `users.id`. The recipient (a conversation participant other than the sender). |
| `status` | `message_status` | NOT NULL | `'sent'` | `sent` / `delivered` / `read` / `failed`. Monotonic in the normal flow (`sent` → `delivered` → `read`); `failed` is terminal. Application code must not move a row backwards (e.g. `read` → `delivered`). |
| `delivered_at` | `timestamptz` | NULL | NULL | When the recipient's device acknowledged delivery. |
| `read_at` | `timestamptz` | NULL | NULL | When the recipient read the message. |
| `created_at` | `timestamptz` | NOT NULL | `now()` | When the delivery row was created (message sent). |
| `updated_at` | `timestamptz` | NOT NULL | `now()` | |

- **Primary key:** `id`.
- **Foreign keys:** `fk_deliveries_message` — `message_id → messages.id`
  `ON DELETE CASCADE`; `fk_deliveries_recipient` — `recipient_id → users.id`
  `ON DELETE CASCADE`.
- **Unique:** `uq_deliveries_message_recipient` on (`message_id`, `recipient_id`).
- **Check:** `chk_deliveries_read` — `status <> 'read' OR read_at IS NOT NULL`;
  `chk_deliveries_delivered` — `status IN ('sent','failed') OR delivered_at IS NOT NULL`.
- **Indexes:**
  - `idx_deliveries_recipient_unread` on (`recipient_id`, `status`) `WHERE status IN ('sent','delivered')` — unread-count support (§10.2) and "unread messages for user".
  - `idx_deliveries_message_status` on (`message_id`, `status`) — per-message receipt aggregation ("who has read this").
- **Notes.** Delivery rows are created at send time for every current
  participant except the sender. A participant who joins later does not
  get delivery rows for messages sent before they joined. Group size
  therefore bounds the fan-out: a message to a 10,000-member channel
  creates 10,000 delivery rows. That fan-out cost is a known design
  consequence; whether large channels use delivery rows at all is
  Open Question OQ-8 (an alternative is to record only reads for large
  channels).

### 9.11 `message_reactions`

**Purpose.** A reaction (emoji) by a user on a message. One row per
(message, user, emoji) — a user may react with several different emoji
to the same message, but not the same emoji twice.

**Soft delete:** no — removing a reaction hard-deletes the row.
**Audited:** no.

| Column | Type | Null | Default | Description |
|---|---|---|---|---|
| `id` | `uuid` | NOT NULL | — (app-generated UUIDv7) | Primary key. |
| `message_id` | `uuid` | NOT NULL | — | FK to `messages.id`. |
| `user_id` | `uuid` | NOT NULL | — | FK to `users.id`. |
| `emoji` | `text` | NOT NULL | — | A single emoji (or short emoji sequence). Max 16 chars. Validated as an emoji by the application; the database checks length only. |
| `created_at` | `timestamptz` | NOT NULL | `now()` | |

- **Primary key:** `id`.
- **Foreign keys:** `fk_reactions_message` — `message_id → messages.id`
  `ON DELETE CASCADE`; `fk_reactions_user` — `user_id → users.id`
  `ON DELETE CASCADE`.
- **Unique:** `uq_reactions_message_user_emoji` on (`message_id`, `user_id`, `emoji`).
- **Check:** `chk_reactions_emoji_length` — `char_length(emoji) BETWEEN 1 AND 16`.
- **Indexes:**
  - `idx_reactions_message` on (`message_id`, `emoji`, `created_at`) — reaction counts/grouping per message.

### 9.12 `message_edits`

**Purpose.** Append-only edit history for a message. Every edit appends
a row; the current content lives on `messages` (§9.9). There is no
update-in-place of history.

**Soft delete:** no (append-only). **Audited:** no.

| Column | Type | Null | Default | Description |
|---|---|---|---|---|
| `id` | `uuid` | NOT NULL | — (app-generated UUIDv7) | Primary key. |
| `message_id` | `uuid` | NOT NULL | — | FK to `messages.id`. |
| `editor_id` | `uuid` | NOT NULL | — | FK to `users.id`. Normally the sender; an admin edit records the admin here and is audited separately. |
| `previous_body` | `text` | NULL | NULL | The body before this edit (plaintext, non-E2EE only). `NULL` for E2EE messages — edit history for E2EE messages records that an edit happened, not the previous plaintext. |
| `previous_body_ciphertext` | `bytea` | NULL | NULL | The ciphertext before this edit, for E2EE messages. Stored so the history is complete for the participants who hold the keys; the server still cannot decrypt it. |
| `edited_at` | `timestamptz` | NOT NULL | `now()` | When this edit was made. |
| `created_at` | `timestamptz` | NOT NULL | `now()` | Same as `edited_at` for this table; kept for the §3.9 convention. |

- **Primary key:** `id`.
- **Foreign keys:** `fk_edits_message` — `message_id → messages.id`
  `ON DELETE CASCADE`; `fk_edits_editor` — `editor_id → users.id`
  `ON DELETE CASCADE`.
- **Unique:** none.
- **Indexes:**
  - `idx_edits_message_time` on (`message_id`, `edited_at ASC`) — edit history in chronological order.

### 9.13 `media_assets`

**Purpose.** Metadata for a media object stored in S3. The database
never holds file bytes. One row per uploaded object, regardless of how
many messages/channels reference it.

**Soft delete:** yes — deleting an asset soft-deletes the row; the S3
object itself is removed by a separate lifecycle/sweeper process (see
§11.2), never synchronously by the request that deletes the row.
**Audited:** yes — admin deletion of an asset.

| Column | Type | Null | Default | Description |
|---|---|---|---|---|
| `id` | `uuid` | NOT NULL | — (app-generated UUIDv7) | Primary key. |
| `owner_id` | `uuid` | NULL | NULL | FK to `users.id` (`ON DELETE SET NULL`). Uploader. |
| `s3_key` | `text` | NOT NULL | — | S3 object key (path within the bucket). Unique. The bucket name is configuration, not data — it is not stored per row. |
| `s3_etag` | `text` | NULL | NULL | S3 ETag returned on upload, for integrity checks. |
| `media_type` | `media_type` | NOT NULL | — | `image` / `video` / `audio` / `file` / `sticker`. |
| `mime_type` | `text` | NOT NULL | — | MIME type as supplied by the client and verified on upload, e.g. `image/jpeg`. |
| `file_name` | `text` | NULL | NULL | Original file name as supplied by the client. |
| `file_size_bytes` | `bigint` | NOT NULL | — | Size in bytes. Must be `>= 0`. |
| `width_px` | `int` | NULL | NULL | Image/video width in pixels, if applicable. |
| `height_px` | `int` | NULL | NULL | Image/video height in pixels, if applicable. |
| `duration_ms` | `int` | NULL | NULL | Audio/video duration in milliseconds, if applicable. |
| `thumbnail_s3_key` | `text` | NULL | NULL | S3 key of a generated thumbnail/preview, if any. |
| `is_e2ee_encrypted` | `boolean` | NOT NULL | `false` | Whether the object bytes were client-encrypted before upload (E2EE media). If `true`, the server must never attempt to transcode, thumbnail, or preview the object. |
| `status` | `media_status` | NOT NULL | `'uploading'` | `uploading` / `ready` / `processing` / `failed` / `deleted`. |
| `deleted_at` | `timestamptz` | NULL | NULL | Soft-delete timestamp. |
| `created_at` | `timestamptz` | NOT NULL | `now()` | |
| `updated_at` | `timestamptz` | NOT NULL | `now()` | |

- **Primary key:** `id`.
- **Foreign keys:** `fk_media_owner` — `owner_id → users.id` `ON DELETE SET NULL`.
- **Unique:** `uq_media_s3_key` on (`s3_key`).
- **Check:** `chk_media_size` — `file_size_bytes >= 0`;
  `chk_media_dimensions` — `(width_px IS NULL OR width_px > 0) AND (height_px IS NULL OR height_px > 0)`;
  `chk_media_duration` — `duration_ms IS NULL OR duration_ms >= 0`.
- **Indexes:**
  - `idx_media_owner_created` on (`owner_id`, `created_at DESC`) `WHERE deleted_at IS NULL` — "my uploads" / storage accounting per user.
  - `idx_media_status` on (`status`, `created_at`) `WHERE status IN ('uploading','processing')` — stuck-upload sweeper.

### 9.14 `attachments`

**Purpose.** The link between a message and a media asset: which assets
a message carries, and in what order. A message with three images has
three rows. Re-sharing the same asset in another message creates a new
row pointing at the same `media_asset_id` (the asset itself is not
duplicated in S3).

**Soft delete:** no — follows the message (message soft delete hides its
attachments; the rows remain for history).
**Audited:** no.

| Column | Type | Null | Default | Description |
|---|---|---|---|---|
| `id` | `uuid` | NOT NULL | — (app-generated UUIDv7) | Primary key. |
| `message_id` | `uuid` | NOT NULL | — | FK to `messages.id`. |
| `media_asset_id` | `uuid` | NOT NULL | — | FK to `media_assets.id`. |
| `position` | `int` | NOT NULL | `0` | Order of the attachment within the message (0-based). |
| `caption` | `text` | NULL | NULL | Optional per-attachment caption. Max 1,000 chars. |
| `created_at` | `timestamptz` | NOT NULL | `now()` | |

- **Primary key:** `id`.
- **Foreign keys:** `fk_attachments_message` — `message_id → messages.id`
  `ON DELETE CASCADE`; `fk_attachments_media` — `media_asset_id → media_assets.id`
  `ON DELETE RESTRICT` (an asset that is still attached cannot be hard-deleted).
- **Unique:** `uq_attachments_message_position` on (`message_id`, `position`).
- **Check:** `chk_attachments_position` — `position >= 0`;
  `chk_attachments_caption` — `caption IS NULL OR char_length(caption) <= 1000`.
- **Indexes:**
  - `idx_attachments_media` on (`media_asset_id`) — "where is this asset used" (needed before an asset may be hard-deleted from S3).
  - `idx_attachments_message` on (`message_id`, `position`) — attachments in order for a message (covered in part by the unique index; listed here for the read path).

### 9.15 `groups`

**Purpose.** A group chat: a named, member-managed collection of users
with its own conversation (§9.7, `type = 'group'`).

**Soft delete:** yes. **Audited:** yes — creation by an admin, deletion,
and privacy changes.

| Column | Type | Null | Default | Description |
|---|---|---|---|---|
| `id` | `uuid` | NOT NULL | — (app-generated UUIDv7) | Primary key. |
| `name` | `text` | NOT NULL | — | Group name. Max 100 chars. |
| `description` | `text` | NULL | NULL | Optional description. Max 1,000 chars. |
| `avatar_media_asset_id` | `uuid` | NULL | NULL | FK to `media_assets.id` (`ON DELETE SET NULL`). |
| `privacy` | `group_privacy` | NOT NULL | `'private'` | `public` / `private` / `invite_only`. |
| `owner_id` | `uuid` | NULL | NULL | FK to `users.id` (`ON DELETE SET NULL`). Group owner/creator. |
| `community_id` | `uuid` | NULL | NULL | FK to `communities.id` (`ON DELETE SET NULL`). Set when the group belongs to a community; `NULL` for a standalone group. |
| `member_limit` | `int` | NULL | NULL | Max members, if the plan or admin sets one. `NULL` = no explicit limit (plan quota still applies — see §9.44). |
| `is_discoverable` | `boolean` | NOT NULL | `false` | Whether the group appears in public discovery (only meaningful when `privacy = 'public'`). |
| `deleted_at` | `timestamptz` | NULL | NULL | Soft-delete timestamp. |
| `created_at` | `timestamptz` | NOT NULL | `now()` | |
| `updated_at` | `timestamptz` | NOT NULL | `now()` | |

- **Primary key:** `id`.
- **Foreign keys:** `avatar_media_asset_id → media_assets.id` `ON DELETE SET NULL`;
  `owner_id → users.id` `ON DELETE SET NULL`;
  `community_id → communities.id` `ON DELETE SET NULL`.
- **Unique:** none.
- **Check:** `chk_groups_name` — `char_length(name) BETWEEN 1 AND 100`;
  `chk_groups_member_limit` — `member_limit IS NULL OR member_limit > 0`.
- **Indexes:**
  - `idx_groups_community` on (`community_id`, `created_at DESC`) `WHERE deleted_at IS NULL` — groups in a community.
  - `idx_groups_discoverable` on (`is_discoverable`, `created_at DESC`) `WHERE privacy = 'public' AND deleted_at IS NULL` — public discovery listing.
  - `idx_groups_owner` on (`owner_id`) `WHERE deleted_at IS NULL` — groups owned by a user.

### 9.16 `group_members`

**Purpose.** Membership of a user in a group, with a role. Join table
for the groups ↔ users many-to-many.

**Soft delete:** yes — leaving / being removed sets `deleted_at` (and
`left_at` / `removed_by_id` as applicable). Re-joining clears it.
**Audited:** no for ordinary joins/leaves; admin removal is audited.

| Column | Type | Null | Default | Description |
|---|---|---|---|---|
| `id` | `uuid` | NOT NULL | — (app-generated UUIDv7) | Primary key. |
| `group_id` | `uuid` | NOT NULL | — | FK to `groups.id`. |
| `user_id` | `uuid` | NOT NULL | — | FK to `users.id`. |
| `role` | `participant_role` | NOT NULL | `'member'` | `member` / `admin` / `owner`. |
| `joined_at` | `timestamptz` | NOT NULL | `now()` | Most recent join. |
| `left_at` | `timestamptz` | NULL | NULL | When the user left / was removed, if applicable. |
| `removed_by_id` | `uuid` | NULL | NULL | FK to `users.id` (`ON DELETE SET NULL`). Who removed the member, if removed by someone else. `NULL` for voluntary leave. |
| `deleted_at` | `timestamptz` | NULL | NULL | Soft-delete timestamp. |
| `created_at` | `timestamptz` | NOT NULL | `now()` | |
| `updated_at` | `timestamptz` | NOT NULL | `now()` | |

- **Primary key:** `id`.
- **Foreign keys:** `group_id → groups.id` `ON DELETE CASCADE`;
  `user_id → users.id` `ON DELETE CASCADE`;
  `removed_by_id → users.id` `ON DELETE SET NULL`.
- **Unique:** `uq_group_members_pair` on (`group_id`, `user_id`) `WHERE deleted_at IS NULL`.
- **Indexes:**
  - `idx_group_members_user` on (`user_id`, `group_id`) `WHERE deleted_at IS NULL` — "my groups".
  - `idx_group_members_group_role` on (`group_id`, `role`) `WHERE deleted_at IS NULL` — member list + admin enumeration.

### 9.17 `group_invites`

**Purpose.** Invite links/codes for a group. An invite is a token that
lets a user join; it may expire and may have a use limit.

**Soft delete:** no — invites expire or are revoked (`revoked_at`);
expired rows are pruned after retention.
**Audited:** yes — creation and revocation by an admin.

| Column | Type | Null | Default | Description |
|---|---|---|---|---|
| `id` | `uuid` | NOT NULL | — (app-generated UUIDv7) | Primary key. |
| `group_id` | `uuid` | NOT NULL | — | FK to `groups.id`. |
| `created_by_id` | `uuid` | NULL | NULL | FK to `users.id` (`ON DELETE SET NULL`). |
| `code` | `text` | NOT NULL | — | The invite code (URL-safe token). Unique among active invites. Generated by the application with a CSPRNG; never sequential. |
| `max_uses` | `int` | NULL | NULL | Max number of joins via this invite. `NULL` = unlimited. |
| `uses_count` | `int` | NOT NULL | `0` | Joins so far via this invite. Incremented in the same transaction as the join. |
| `expires_at` | `timestamptz` | NULL | NULL | Expiry. `NULL` = never expires. |
| `revoked_at` | `timestamptz` | NULL | NULL | When revoked, if revoked. |
| `created_at` | `timestamptz` | NOT NULL | `now()` | |
| `updated_at` | `timestamptz` | NOT NULL | `now()` | |

- **Primary key:** `id`.
- **Foreign keys:** `group_id → groups.id` `ON DELETE CASCADE`;
  `created_by_id → users.id` `ON DELETE SET NULL`.
- **Unique:** `uq_group_invites_code` on (`code`) `WHERE revoked_at IS NULL`.
- **Check:** `chk_invites_max_uses` — `max_uses IS NULL OR max_uses > 0`;
  `chk_invites_uses` — `uses_count >= 0 AND (max_uses IS NULL OR uses_count <= max_uses)`.
- **Indexes:**
  - `idx_invites_group` on (`group_id`, `created_at DESC`) — invites for a group.
  - `idx_invites_code` on (`code`) — invite redemption lookup (covered by the unique index; listed for the read path).

### 9.18 `communities`

**Purpose.** A community: a larger container that holds groups and
channels (§9.15, §9.20) and has its own membership and conversation
surface.

**Soft delete:** yes. **Audited:** yes — creation, deletion, privacy changes.

| Column | Type | Null | Default | Description |
|---|---|---|---|---|
| `id` | `uuid` | NOT NULL | — (app-generated UUIDv7) | Primary key. |
| `name` | `text` | NOT NULL | — | Community name. Max 100 chars. |
| `description` | `text` | NULL | NULL | Optional description. Max 2,000 chars. |
| `avatar_media_asset_id` | `uuid` | NULL | NULL | FK to `media_assets.id` (`ON DELETE SET NULL`). |
| `privacy` | `community_privacy` | NOT NULL | `'private'` | `public` / `private`. |
| `owner_id` | `uuid` | NULL | NULL | FK to `users.id` (`ON DELETE SET NULL`). |
| `is_discoverable` | `boolean` | NOT NULL | `false` | Public discovery listing (only meaningful when `privacy = 'public'`). |
| `deleted_at` | `timestamptz` | NULL | NULL | Soft-delete timestamp. |
| `created_at` | `timestamptz` | NOT NULL | `now()` | |
| `updated_at` | `timestamptz` | NOT NULL | `now()` | |

- **Primary key:** `id`.
- **Foreign keys:** `avatar_media_asset_id → media_assets.id` `ON DELETE SET NULL`;
  `owner_id → users.id` `ON DELETE SET NULL`.
- **Unique:** none.
- **Check:** `chk_communities_name` — `char_length(name) BETWEEN 1 AND 100`.
- **Indexes:**
  - `idx_communities_discoverable` on (`is_discoverable`, `created_at DESC`) `WHERE privacy = 'public' AND deleted_at IS NULL`.
  - `idx_communities_owner` on (`owner_id`) `WHERE deleted_at IS NULL`.

### 9.19 `community_members`

**Purpose.** Membership of a user in a community, with a role. Join
table for the communities ↔ users many-to-many.

**Soft delete:** yes. **Audited:** no (admin removal is audited).

| Column | Type | Null | Default | Description |
|---|---|---|---|---|
| `id` | `uuid` | NOT NULL | — (app-generated UUIDv7) | Primary key. |
| `community_id` | `uuid` | NOT NULL | — | FK to `communities.id`. |
| `user_id` | `uuid` | NOT NULL | — | FK to `users.id`. |
| `role` | `participant_role` | NOT NULL | `'member'` | `member` / `admin` / `owner`. |
| `joined_at` | `timestamptz` | NOT NULL | `now()` | Most recent join. |
| `left_at` | `timestamptz` | NULL | NULL | When the user left / was removed. |
| `deleted_at` | `timestamptz` | NULL | NULL | Soft-delete timestamp. |
| `created_at` | `timestamptz` | NOT NULL | `now()` | |
| `updated_at` | `timestamptz` | NOT NULL | `now()` | |

- **Primary key:** `id`.
- **Foreign keys:** `community_id → communities.id` `ON DELETE CASCADE`;
  `user_id → users.id` `ON DELETE CASCADE`.
- **Unique:** `uq_community_members_pair` on (`community_id`, `user_id`) `WHERE deleted_at IS NULL`.
- **Indexes:**
  - `idx_community_members_user` on (`user_id`, `community_id`) `WHERE deleted_at IS NULL`.
  - `idx_community_members_community_role` on (`community_id`, `role`) `WHERE deleted_at IS NULL`.

### 9.20 `channels`

**Purpose.** A channel: a broadcast surface inside a community (or
standalone) where a small set of authors post and a large audience
reads. Discussion, where enabled, happens in the channel's conversation
(`conversations.type = 'channel'`, §9.7).

**Soft delete:** yes. **Audited:** yes — creation, deletion.

| Column | Type | Null | Default | Description |
|---|---|---|---|---|
| `id` | `uuid` | NOT NULL | — (app-generated UUIDv7) | Primary key. |
| `community_id` | `uuid` | NULL | NULL | FK to `communities.id` (`ON DELETE SET NULL`). `NULL` for a standalone channel. |
| `name` | `text` | NOT NULL | — | Channel name. Max 100 chars. |
| `description` | `text` | NULL | NULL | Optional description. Max 1,000 chars. |
| `avatar_media_asset_id` | `uuid` | NULL | NULL | FK to `media_assets.id` (`ON DELETE SET NULL`). |
| `type` | `channel_type` | NOT NULL | `'broadcast'` | `broadcast` (authors post, audience reads) / `discussion` (members may post). |
| `owner_id` | `uuid` | NULL | NULL | FK to `users.id` (`ON DELETE SET NULL`). |
| `is_discoverable` | `boolean` | NOT NULL | `false` | Public discovery listing. |
| `deleted_at` | `timestamptz` | NULL | NULL | Soft-delete timestamp. |
| `created_at` | `timestamptz` | NOT NULL | `now()` | |
| `updated_at` | `timestamptz` | NOT NULL | `now()` | |

- **Primary key:** `id`.
- **Foreign keys:** `community_id → communities.id` `ON DELETE SET NULL`;
  `avatar_media_asset_id → media_assets.id` `ON DELETE SET NULL`;
  `owner_id → users.id` `ON DELETE SET NULL`.
- **Unique:** none.
- **Check:** `chk_channels_name` — `char_length(name) BETWEEN 1 AND 100`.
- **Indexes:**
  - `idx_channels_community` on (`community_id`, `created_at DESC`) `WHERE deleted_at IS NULL` — channels in a community.
  - `idx_channels_owner` on (`owner_id`) `WHERE deleted_at IS NULL`.

### 9.21 `channel_members`

**Purpose.** Membership / subscription of a user in a channel, with a
role. For broadcast channels, most members are readers (`role = 'member'`);
authors are `admin`/`owner` or are granted posting rights by the
application using this role.

**Soft delete:** yes — leaving/unsubscribing sets `deleted_at`.
**Audited:** no.

| Column | Type | Null | Default | Description |
|---|---|---|---|---|
| `id` | `uuid` | NOT NULL | — (app-generated UUIDv7) | Primary key. |
| `channel_id` | `uuid` | NOT NULL | — | FK to `channels.id`. |
| `user_id` | `uuid` | NOT NULL | — | FK to `users.id`. |
| `role` | `participant_role` | NOT NULL | `'member'` | `member` / `admin` / `owner`. |
| `joined_at` | `timestamptz` | NOT NULL | `now()` | Most recent join. |
| `left_at` | `timestamptz` | NULL | NULL | When the user left. |
| `is_muted` | `boolean` | NOT NULL | `false` | Per-user mute for this channel. |
| `deleted_at` | `timestamptz` | NULL | NULL | Soft-delete timestamp. |
| `created_at` | `timestamptz` | NOT NULL | `now()` | |
| `updated_at` | `timestamptz` | NOT NULL | `now()` | |

- **Primary key:** `id`.
- **Foreign keys:** `channel_id → channels.id` `ON DELETE CASCADE`;
  `user_id → users.id` `ON DELETE CASCADE`.
- **Unique:** `uq_channel_members_pair` on (`channel_id`, `user_id`) `WHERE deleted_at IS NULL`.
- **Indexes:**
  - `idx_channel_members_user` on (`user_id`, `channel_id`) `WHERE deleted_at IS NULL` — "my channels".
  - `idx_channel_members_channel` on (`channel_id`, `role`) `WHERE deleted_at IS NULL` — member list + author enumeration. For very large channels this index is still required for admin views; fan-out for delivery must not scan it per post (see OQ-8).

### 9.22 `channel_posts`

**Purpose.** A broadcast post in a channel. Channel posts are **not**
`messages` rows: they have their own lifecycle (author, publication,
audience) and do not create per-recipient delivery rows. Discussion
replies to a post live in the channel's conversation as `messages`
(§9.9) and reference the post via `messages.metadata` where needed.

**Soft delete:** yes. **Audited:** yes — admin deletion of a post.

| Column | Type | Null | Default | Description |
|---|---|---|---|---|
| `id` | `uuid` | NOT NULL | — (app-generated UUIDv7) | Primary key. |
| `channel_id` | `uuid` | NOT NULL | — | FK to `channels.id`. |
| `author_id` | `uuid` | NULL | NULL | FK to `users.id` (`ON DELETE SET NULL`). |
| `title` | `text` | NULL | NULL | Optional post title. Max 200 chars. |
| `body` | `text` | NULL | NULL | Post body (plaintext — channel posts are not E2EE in v0.1; see OQ-9). Max 10,000 chars. |
| `media_asset_id` | `uuid` | NULL | NULL | FK to `media_assets.id` (`ON DELETE SET NULL`). A single featured asset, if any. Additional assets are attached via `attachments` only for messages, not for posts — see OQ-9. |
| `published_at` | `timestamptz` | NULL | NULL | When the post was published. `NULL` = draft (not visible to readers). |
| `view_count` | `bigint` | NOT NULL | `0` | Denormalised view counter. Incremented by the application (or a counter service); exactness is not guaranteed and the value is informational only. |
| `deleted_at` | `timestamptz` | NULL | NULL | Soft-delete timestamp. |
| `created_at` | `timestamptz` | NOT NULL | `now()` | |
| `updated_at` | `timestamptz` | NOT NULL | `now()` | |

- **Primary key:** `id`.
- **Foreign keys:** `channel_id → channels.id` `ON DELETE CASCADE`;
  `author_id → users.id` `ON DELETE SET NULL`;
  `media_asset_id → media_assets.id` `ON DELETE SET NULL`.
- **Unique:** none.
- **Check:** `chk_channel_posts_body` — `body IS NULL OR char_length(body) <= 10000`;
  `chk_channel_posts_view_count` — `view_count >= 0`.
- **Indexes:**
  - `idx_channel_posts_channel_published` on (`channel_id`, `published_at DESC`, `id DESC`) `WHERE published_at IS NOT NULL AND deleted_at IS NULL` — the channel feed (keyset pagination, same pattern as §13.1).
  - `idx_channel_posts_author` on (`author_id`, `created_at DESC`) `WHERE deleted_at IS NULL`.

### 9.23 `calls`

**Purpose.** A voice/video call record. PostgreSQL stores the call's
metadata and history only. The media itself is handled by LiveKit;
LiveKit room IDs, tokens, and media state are **not** stored here
beyond the opaque `livekit_room_id` needed to correlate a call record
with its LiveKit room (see `ARCHITECTURE.md`).

**Soft delete:** no — calls are historical records; they are never
deleted in place. Retention is §11.2.
**Audited:** no.

| Column | Type | Null | Default | Description |
|---|---|---|---|---|
| `id` | `uuid` | NOT NULL | — (app-generated UUIDv7) | Primary key. |
| `conversation_id` | `uuid` | NULL | NULL | FK to `conversations.id` (`ON DELETE SET NULL`). The conversation the call belongs to. `NULL` for an ad-hoc call with no conversation (e.g. a direct call started from a profile). |
| `initiator_id` | `uuid` | NULL | NULL | FK to `users.id` (`ON DELETE SET NULL`). Who started the call. |
| `type` | `call_type` | NOT NULL | — | `voice` / `video`. |
| `status` | `call_status` | NOT NULL | `'ringing'` | `ringing` / `ongoing` / `ended` / `missed` / `declined` / `failed`. |
| `livekit_room_id` | `text` | NULL | NULL | Opaque LiveKit room identifier for correlation. Not a secret by itself, but not a URL — clients join via a token issued by the API, never by constructing a URL from this value. |
| `started_at` | `timestamptz` | NULL | NULL | When the call was answered / media started. `NULL` until then. |
| `ended_at` | `timestamptz` | NULL | NULL | When the call ended. `NULL` while ongoing. |
| `duration_seconds` | `int` | NULL | NULL | Call duration in seconds, computed at end. `NULL` while ongoing. Used for usage metering (`call_minutes` — §9.43). |
| `created_at` | `timestamptz` | NOT NULL | `now()` | When the call record was created (ringing started). |

- **Primary key:** `id`.
- **Foreign keys:** `conversation_id → conversations.id` `ON DELETE SET NULL`;
  `initiator_id → users.id` `ON DELETE SET NULL`.
- **Unique:** none.
- **Check:** `chk_calls_duration` — `duration_seconds IS NULL OR duration_seconds >= 0`;
  `chk_calls_ended` — `status <> 'ended' OR ended_at IS NOT NULL`.
- **Indexes:**
  - `idx_calls_conversation` on (`conversation_id`, `created_at DESC`) — call history for a conversation.
  - `idx_calls_initiator` on (`initiator_id`, `created_at DESC`) — call history for a user.
  - `idx_calls_status` on (`status`, `created_at`) `WHERE status IN ('ringing','ongoing')` — live-call lookup.

### 9.24 `call_participants`

**Purpose.** Participation of a user in a call: when they joined/left
and how. Historical record — one row per (call, user), updated in
place as the participant joins/leaves (a participant who rejoins the
same call updates the same row; a new call creates a new row).

**Soft delete:** no. **Audited:** no.

| Column | Type | Null | Default | Description |
|---|---|---|---|---|
| `id` | `uuid` | NOT NULL | — (app-generated UUIDv7) | Primary key. |
| `call_id` | `uuid` | NOT NULL | — | FK to `calls.id`. |
| `user_id` | `uuid` | NOT NULL | — | FK to `users.id`. |
| `joined_at` | `timestamptz` | NULL | NULL | When the user joined the media. `NULL` if invited but never joined. |
| `left_at` | `timestamptz` | NULL | NULL | When the user left. |
| `is_muted` | `boolean` | NOT NULL | `false` | Mute state at last update (informational; live mute is LiveKit state). |
| `is_video_enabled` | `boolean` | NOT NULL | `false` | Video state at last update (informational; live state is LiveKit's). |
| `created_at` | `timestamptz` | NOT NULL | `now()` | When the participant row was created (invited / rang). |
| `updated_at` | `timestamptz` | NOT NULL | `now()` | |

- **Primary key:** `id`.
- **Foreign keys:** `call_id → calls.id` `ON DELETE CASCADE`;
  `user_id → users.id` `ON DELETE CASCADE`.
- **Unique:** `uq_call_participants_pair` on (`call_id`, `user_id`).
- **Indexes:**
  - `idx_call_participants_user` on (`user_id`, `created_at DESC`) — "my calls".

### 9.25 `contacts`

**Purpose.** A user's contact list entry: the owner lists another user
as a contact. Directed — A listing B does not imply B lists A. A
contact entry is distinct from conversation participation: two users
can message without being contacts, subject to the product's rules in
`PRD.md`.

**Soft delete:** no — removing a contact hard-deletes the row.
**Audited:** no.

| Column | Type | Null | Default | Description |
|---|---|---|---|---|
| `id` | `uuid` | NOT NULL | — (app-generated UUIDv7) | Primary key. |
| `owner_id` | `uuid` | NOT NULL | — | FK to `users.id`. The user whose contact list this is. |
| `contact_user_id` | `uuid` | NOT NULL | — | FK to `users.id`. The user listed as a contact. |
| `nickname` | `text` | NULL | NULL | Owner's private nickname for this contact. Max 100 chars. Visible only to the owner. |
| `is_favourite` | `boolean` | NOT NULL | `false` | Owner's favourite flag. |
| `created_at` | `timestamptz` | NOT NULL | `now()` | |
| `updated_at` | `timestamptz` | NOT NULL | `now()` | |

- **Primary key:** `id`.
- **Foreign keys:** `owner_id → users.id` `ON DELETE CASCADE`;
  `contact_user_id → users.id` `ON DELETE CASCADE`.
- **Unique:** `uq_contacts_owner_contact` on (`owner_id`, `contact_user_id`).
- **Check:** `chk_contacts_not_self` — `owner_id <> contact_user_id`.
- **Indexes:**
  - `idx_contacts_owner` on (`owner_id`, `is_favourite` DESC, `created_at DESC`) — contact list, favourites first.

### 9.26 `blocks`

**Purpose.** A block: the blocker will not receive messages/calls from
the blocked user, and the blocked user cannot see the blocker's
presence/profile beyond what `PRD.md` specifies. Directed.

**Soft delete:** no — unblocking hard-deletes the row.
**Audited:** no (user action; admin blocks are a moderation action and
are recorded via `reports` / `audit_logs`).

| Column | Type | Null | Default | Description |
|---|---|---|---|---|
| `id` | `uuid` | NOT NULL | — (app-generated UUIDv7) | Primary key. |
| `blocker_id` | `uuid` | NOT NULL | — | FK to `users.id`. Who blocks. |
| `blocked_id` | `uuid` | NOT NULL | — | FK to `users.id`. Who is blocked. |
| `reason` | `text` | NULL | NULL | Optional free-text reason, visible only to the blocker (and to admins via moderation views). Max 500 chars. |
| `created_at` | `timestamptz` | NOT NULL | `now()` | |

- **Primary key:** `id`.
- **Foreign keys:** `blocker_id → users.id` `ON DELETE CASCADE`;
  `blocked_id → users.id` `ON DELETE CASCADE`.
- **Unique:** `uq_blocks_pair` on (`blocker_id`, `blocked_id`).
- **Check:** `chk_blocks_not_self` — `blocker_id <> blocked_id`.
- **Indexes:**
  - `idx_blocks_blocked` on (`blocked_id`, `blocker_id`) — "is X blocked by Y" checks in the send path (the send path checks `blocks` before delivering a message).

### 9.27 `reports`

**Purpose.** A moderation report filed by a user (or by an automated
system, in which case `reporter_id` is `NULL` and `source` says so).
The target is polymorphic: a user, a message, a group, a channel post,
or a community. The polymorphic target is recorded as a type + ID
pair — see the note below, which is a deliberate, documented trade-off.

**Soft delete:** no — reports are historical records; resolution is a
status change, not a deletion.
**Audited:** yes — status changes and resolutions.

| Column | Type | Null | Default | Description |
|---|---|---|---|---|
| `id` | `uuid` | NOT NULL | — (app-generated UUIDv7) | Primary key. |
| `reporter_id` | `uuid` | NULL | NULL | FK to `users.id` (`ON DELETE SET NULL`). `NULL` = automated/system report. |
| `target_type` | `text` | NOT NULL | — | One of: `user`, `message`, `group`, `channel`, `channel_post`, `community`. Application-validated; see note. |
| `target_id` | `uuid` | NOT NULL | — | ID of the reported entity (whose table depends on `target_type`). No FK — see note. |
| `reason` | `report_reason` | NOT NULL | — | `spam` / `harassment` / `hate_speech` / `violence` / `sexual_content` / `misinformation` / `impersonation` / `other`. |
| `details` | `text` | NULL | NULL | Free-text details from the reporter. Max 2,000 chars. |
| `status` | `report_status` | NOT NULL | `'open'` | `open` / `under_review` / `resolved` / `dismissed`. |
| `resolved_by_id` | `uuid` | NULL | NULL | FK to `users.id` (`ON DELETE SET NULL`). Admin who resolved it. |
| `resolved_at` | `timestamptz` | NULL | NULL | When resolved/dismissed. |
| `resolution_note` | `text` | NULL | NULL | Internal moderation note. Not shown to the reporter except as a summary the product defines in `PRD.md`. |
| `created_at` | `timestamptz` | NOT NULL | `now()` | |
| `updated_at` | `timestamptz` | NOT NULL | `now()` | |

- **Primary key:** `id`.
- **Foreign keys:** `reporter_id → users.id` `ON DELETE SET NULL`;
  `resolved_by_id → users.id` `ON DELETE SET NULL`. There is **no**
  foreign key on `target_id` (polymorphic target — see note).
- **Unique:** none (the same user may report the same target more than
  once; deduplication is an application/moderation concern).
- **Check:** `chk_reports_target_type` — `target_type IN ('user','message','group','channel','channel_post','community')`;
  `chk_reports_resolved` — `status IN ('open','under_review') OR resolved_at IS NOT NULL`.
- **Indexes:**
  - `idx_reports_status_created` on (`status`, `created_at DESC`) — moderation queue, oldest-open-first is the application ordering.
  - `idx_reports_target` on (`target_type`, `target_id`, `created_at DESC`) — "reports about this entity".
  - `idx_reports_reporter` on (`reporter_id`, `created_at DESC`) — reports filed by a user.
- **Notes — polymorphic target trade-off.** A single `target_id` + `target_type`
  pair cannot be a real FK. The alternatives considered were: (a) one
  nullable FK column per target type (six columns, five always `NULL`);
  (b) a separate report table per target type. This specification chooses
  the polymorphic pair because reports are read mostly by status/queue,
  not by joining to the target, and because the moderation UI resolves
  the target in application code. The cost is that referential integrity
  for the target is application-enforced: deleting a reported entity
  must not break the report row (the row stays, the target is shown as
  "deleted"). If a future phase needs joinable integrity, migrate to
  option (a) and record the decision in §14.

### 9.28 `ai_providers`

**Purpose.** An AI provider configured for the platform (e.g. OpenAI,
Anthropic, Google Gemini, or a compatible endpoint). Provider credentials
(API keys) are **not** stored in this table — see the note below.

**Soft delete:** yes. **Audited:** yes — provider add/remove/status change.

| Column | Type | Null | Default | Description |
|---|---|---|---|---|
| `id` | `uuid` | NOT NULL | — (app-generated UUIDv7) | Primary key. |
| `name` | `text` | NOT NULL | — | Human name, e.g. `OpenAI`. Max 100 chars. |
| `slug` | `text` | NOT NULL | — | Machine slug, e.g. `openai`. Unique among non-deleted providers. |
| `base_url` | `text` | NULL | NULL | Override base URL for compatible endpoints. `NULL` = provider default. |
| `status` | `ai_provider_status` | NOT NULL | `'active'` | `active` / `disabled` / `degraded`. |
| `credential_ref` | `text` | NULL | NULL | **Reference** to the credential in the secret store (e.g. a vault key ID), never the key itself. The actual API key lives in the secret manager defined in `SECURITY.md`. `NULL` = no credential configured (provider cannot be used for live calls). |
| `config` | `jsonb` | NOT NULL | `'{}'::jsonb` | Non-secret provider configuration (timeouts, default headers, retry policy). Must not contain secrets. |
| `deleted_at` | `timestamptz` | NULL | NULL | Soft-delete timestamp. |
| `created_at` | `timestamptz` | NOT NULL | `now()` | |
| `updated_at` | `timestamptz` | NOT NULL | `now()` | |

- **Primary key:** `id`.
- **Foreign keys:** none.
- **Unique:** `uq_ai_providers_slug` on (`slug`) `WHERE deleted_at IS NULL`.
- **Check:** `chk_ai_providers_name` — `char_length(name) BETWEEN 1 AND 100`.
- **Indexes:** `idx_ai_providers_status` on (`status`) `WHERE deleted_at IS NULL`.

### 9.29 `ai_models`

**Purpose.** An AI model offered by a provider and available for chat /
agents (e.g. a chat model, an embedding model). Capabilities and limits
are data, so that adding a model does not require a code change.

**Soft delete:** yes — retiring a model soft-deletes it; existing
`ai_messages` that reference it keep their FK (`ON DELETE SET NULL`
is **not** used here — see below).
**Audited:** yes — model add/retire.

| Column | Type | Null | Default | Description |
|---|---|---|---|---|
| `id` | `uuid` | NOT NULL | — (app-generated UUIDv7) | Primary key. |
| `provider_id` | `uuid` | NOT NULL | — | FK to `ai_providers.id`. |
| `name` | `text` | NOT NULL | — | Human name. Max 100 chars. |
| `slug` | `text` | NOT NULL | — | Machine slug, e.g. `gpt-5-mini`. Unique per provider among non-deleted models. |
| `model_id_external` | `text` | NOT NULL | — | The model identifier sent to the provider's API (may differ from `slug`). |
| `capabilities` | `jsonb` | NOT NULL | `'{}'::jsonb` | Capability flags, e.g. `{"chat": true, "vision": true, "tools": true, "streaming": true}`. Shape is application-defined; the keys in use must be documented in `API_SPEC.md`. |
| `context_window_tokens` | `int` | NULL | NULL | Context window in tokens, if known. |
| `max_output_tokens` | `int` | NULL | NULL | Max output tokens, if known. |
| `is_default` | `boolean` | NOT NULL | `false` | Whether this is the default model for its provider / for new AI conversations. At most one default per provider is an application invariant (not a DB constraint in v0.1 — see OQ-10). |
| `deleted_at` | `timestamptz` | NULL | NULL | Soft-delete timestamp (retired). |
| `created_at` | `timestamptz` | NOT NULL | `now()` | |
| `updated_at` | `timestamptz` | NOT NULL | `now()` | |

- **Primary key:** `id`.
- **Foreign keys:** `fk_ai_models_provider` — `provider_id → ai_providers.id`
  `ON DELETE RESTRICT` (a provider with models cannot be deleted; retire
  the models first).
- **Unique:** `uq_ai_models_provider_slug` on (`provider_id`, `slug`) `WHERE deleted_at IS NULL`.
- **Check:** `chk_ai_models_tokens` — `(context_window_tokens IS NULL OR context_window_tokens > 0) AND (max_output_tokens IS NULL OR max_output_tokens > 0)`.
- **Indexes:**
  - `idx_ai_models_provider` on (`provider_id`, `is_default`) `WHERE deleted_at IS NULL` — models for a provider, default first.
- **Notes.** `ai_messages.model_id` is `ON DELETE SET NULL` (§9.31) so
  that retiring a model does not delete message history; the FK here is
  `RESTRICT` on the provider side for the opposite reason (a provider
  must not disappear while its models exist).

### 9.30 `ai_conversations`

**Purpose.** An AI chat conversation (a user chatting with an AI model),
distinct from a user-to-user `conversations` row. One row per chat
session/thread with the AI.

**Soft delete:** yes. **Audited:** no.

| Column | Type | Null | Default | Description |
|---|---|---|---|---|
| `id` | `uuid` | NOT NULL | — (app-generated UUIDv7) | Primary key. |
| `user_id` | `uuid` | NOT NULL | — | FK to `users.id`. Owner of the AI conversation. |
| `title` | `text` | NULL | NULL | Conversation title (user-set or auto-generated from the first message — the generation is application behaviour, not a DB default). Max 200 chars. |
| `model_id` | `uuid` | NULL | NULL | FK to `ai_models.id` (`ON DELETE SET NULL`). The model this conversation uses (may change between messages; the per-message model is on `ai_messages`). |
| `system_prompt` | `text` | NULL | NULL | Custom system prompt for this conversation, if the user set one. |
| `deleted_at` | `timestamptz` | NULL | NULL | Soft-delete timestamp. |
| `created_at` | `timestamptz` | NOT NULL | `now()` | |
| `updated_at` | `timestamptz` | NOT NULL | `now()` | |

- **Primary key:** `id`.
- **Foreign keys:** `user_id → users.id` `ON DELETE CASCADE`;
  `model_id → ai_models.id` `ON DELETE SET NULL`.
- **Unique:** none.
- **Indexes:**
  - `idx_ai_conversations_user` on (`user_id`, `updated_at DESC`) `WHERE deleted_at IS NULL` — "my AI chats", most-recently-active first.

### 9.31 `ai_messages`

**Purpose.** A single message in an AI conversation: a user prompt, an
assistant reply, a system message, or a tool result. Token usage for
metering is recorded here per message (see also `usage_records`, §9.43).

**Soft delete:** yes. **Audited:** no.

| Column | Type | Null | Default | Description |
|---|---|---|---|---|
| `id` | `uuid` | NOT NULL | — (app-generated UUIDv7) | Primary key. |
| `ai_conversation_id` | `uuid` | NOT NULL | — | FK to `ai_conversations.id`. |
| `role` | `ai_message_role` | NOT NULL | — | `user` / `assistant` / `system` / `tool`. |
| `model_id` | `uuid` | NULL | NULL | FK to `ai_models.id` (`ON DELETE SET NULL`). The model that produced this message. `NULL` for `user`/`system` messages. |
| `content` | `text` | NULL | NULL | Message content (plaintext). For assistant messages this is the model's reply text. `NULL` for tool-only messages whose payload is in `tool_calls` / `tool_results`. Max 100,000 chars. |
| `tool_calls` | `jsonb` | NOT NULL | `'[]'::jsonb` | Tool calls requested by the assistant in this message (array of `{name, arguments}`). Empty array when none. |
| `tool_results` | `jsonb` | NOT NULL | `'[]'::jsonb` | Results returned for tool calls (array). Empty array when none. |
| `prompt_tokens` | `int` | NULL | NULL | Prompt tokens consumed, as reported by the provider. `NULL` if not reported. |
| `completion_tokens` | `int` | NULL | NULL | Completion tokens consumed, as reported by the provider. |
| `total_tokens` | `int` | NULL | NULL | Total tokens, as reported by the provider (or `prompt + completion` when the provider reports only the parts). |
| `finish_reason` | `text` | NULL | NULL | Provider-reported finish reason, e.g. `stop`, `length`, `tool_calls`. |
| `deleted_at` | `timestamptz` | NULL | NULL | Soft-delete timestamp. |
| `created_at` | `timestamptz` | NOT NULL | `now()` | |
| `updated_at` | `timestamptz` | NOT NULL | `now()` | |

- **Primary key:** `id`.
- **Foreign keys:** `ai_conversation_id → ai_conversations.id` `ON DELETE CASCADE`;
  `model_id → ai_models.id` `ON DELETE SET NULL`.
- **Unique:** none.
- **Check:** `chk_ai_messages_tokens` — `(prompt_tokens IS NULL OR prompt_tokens >= 0) AND (completion_tokens IS NULL OR completion_tokens >= 0) AND (total_tokens IS NULL OR total_tokens >= 0)`.
- **Indexes:**
  - `idx_ai_messages_conversation` on (`ai_conversation_id`, `created_at ASC`, `id ASC`) — the AI conversation timeline (chronological, unlike the reverse-chronological user-message timeline).
  - `idx_ai_messages_user_tokens` — not a separate index: token aggregation per user per month is done via `usage_records` (§9.43) and the example query in §13.4; do not aggregate `ai_messages` directly for billing.

### 9.32 `agents`

**Purpose.** An AI agent: a user-created (or admin-provided) agent with
a system prompt, a model, and tool bindings, which can be run on demand
or by a workflow. Agents are distinct from ad-hoc AI chat
(`ai_conversations`): an agent has persistent configuration and memory.

**Soft delete:** yes. **Audited:** yes — creation, deletion, and
configuration changes by an admin on a shared agent.

| Column | Type | Null | Default | Description |
|---|---|---|---|---|
| `id` | `uuid` | NOT NULL | — (app-generated UUIDv7) | Primary key. |
| `owner_id` | `uuid` | NOT NULL | — | FK to `users.id`. Creator/owner. |
| `name` | `text` | NOT NULL | — | Agent name. Max 100 chars. |
| `description` | `text` | NULL | NULL | Optional description. Max 1,000 chars. |
| `system_prompt` | `text` | NOT NULL | — | The agent's system prompt. Max 20,000 chars. |
| `model_id` | `uuid` | NULL | NULL | FK to `ai_models.id` (`ON DELETE SET NULL`). Default model for runs. |
| `status` | `agent_status` | NOT NULL | `'draft'` | `draft` / `active` / `paused` / `archived`. Only `active` agents can be run. |
| `config` | `jsonb` | NOT NULL | `'{}'::jsonb` | Agent configuration (temperature, max steps, timeout, memory policy). Keys must be documented in `API_SPEC.md` before use. |
| `is_public` | `boolean` | NOT NULL | `false` | Whether the agent is shared / discoverable by other users (marketplace-style). Shared-agent execution and its billing are Open Question OQ-11. |
| `deleted_at` | `timestamptz` | NULL | NULL | Soft-delete timestamp. |
| `created_at` | `timestamptz` | NOT NULL | `now()` | |
| `updated_at` | `timestamptz` | NOT NULL | `now()` | |

- **Primary key:** `id`.
- **Foreign keys:** `owner_id → users.id` `ON DELETE CASCADE`;
  `model_id → ai_models.id` `ON DELETE SET NULL`.
- **Unique:** none (two users may have agents with the same name).
- **Check:** `chk_agents_name` — `char_length(name) BETWEEN 1 AND 100`;
  `chk_agents_system_prompt` — `char_length(system_prompt) BETWEEN 1 AND 20000`.
- **Indexes:**
  - `idx_agents_owner` on (`owner_id`, `updated_at DESC`) `WHERE deleted_at IS NULL` — "my agents".
  - `idx_agents_public` on (`is_public`, `updated_at DESC`) `WHERE is_public = true AND status = 'active' AND deleted_at IS NULL` — public agent discovery.

### 9.33 `agent_tools`

**Purpose.** A tool binding for an agent: which tool the agent may call,
and with what configuration. A tool is identified by name; the tool
implementation itself lives in application code (see `ARCHITECTURE.md`
and `API_SPEC.md`). This table records the binding, not the code.

**Soft delete:** yes — unbinding a tool soft-deletes the row.
**Audited:** no.

| Column | Type | Null | Default | Description |
|---|---|---|---|---|
| `id` | `uuid` | NOT NULL | — (app-generated UUIDv7) | Primary key. |
| `agent_id` | `uuid` | NOT NULL | — | FK to `agents.id`. |
| `tool_name` | `text` | NOT NULL | — | Tool identifier, e.g. `web_search`, `calendar_read`, `send_message`. Must match a tool the application knows; unknown names are rejected by the application, not the DB. |
| `display_name` | `text` | NULL | NULL | Human label for the tool in the agent UI. |
| `config` | `jsonb` | NOT NULL | `'{}'::jsonb` | Tool-specific configuration (allowed scopes, limits). Must not contain secrets. |
| `is_enabled` | `boolean` | NOT NULL | `true` | Whether this binding is currently enabled. |
| `deleted_at` | `timestamptz` | NULL | NULL | Soft-delete timestamp. |
| `created_at` | `timestamptz` | NOT NULL | `now()` | |
| `updated_at` | `timestamptz` | NOT NULL | `now()` | |

- **Primary key:** `id`.
- **Foreign keys:** `agent_id → agents.id` `ON DELETE CASCADE`.
- **Unique:** `uq_agent_tools_agent_tool` on (`agent_id`, `tool_name`) `WHERE deleted_at IS NULL`.
- **Indexes:**
  - `idx_agent_tools_agent` on (`agent_id`, `tool_name`) `WHERE deleted_at IS NULL` — tools for an agent (covered in part by the unique index).

### 9.34 `agent_runs`

**Purpose.** A single execution (run) of an agent: one invocation, with
its input, status, output, and token/cost accounting. Runs are the
unit of agent billing and the unit of the run-history query (§13.3).

**Soft delete:** no — runs are historical records; they are never
deleted in place. Retention is §11.2.
**Audited:** no (runs are ordinary user actions; admin inspection of a
run is not an audit event unless it changes data).

| Column | Type | Null | Default | Description |
|---|---|---|---|---|
| `id` | `uuid` | NOT NULL | — (app-generated UUIDv7) | Primary key. |
| `agent_id` | `uuid` | NOT NULL | — | FK to `agents.id`. |
| `triggered_by_id` | `uuid` | NULL | NULL | FK to `users.id` (`ON DELETE SET NULL`). Who triggered the run (user, or `NULL` for a scheduled/workflow trigger — the workflow is then in `workflow_id`). |
| `workflow_id` | `uuid` | NULL | NULL | FK to `workflows.id` (`ON DELETE SET NULL`). The workflow that triggered this run, if any. |
| `ai_conversation_id` | `uuid` | NULL | NULL | FK to `ai_conversations.id` (`ON DELETE SET NULL`). The AI conversation this run belongs to, if the run was started from a chat. |
| `status` | `agent_run_status` | NOT NULL | `'queued'` | `queued` / `running` / `succeeded` / `failed` / `cancelled` / `timed_out`. |
| `input` | `jsonb` | NOT NULL | `'{}'::jsonb` | Run input (prompt / parameters). May contain user text. |
| `output` | `jsonb` | NULL | NULL | Run output (result payload). `NULL` until the run finishes. |
| `error_message` | `text` | NULL | NULL | Error message on failure, if any. Must not contain secrets or credentials. |
| `total_tokens` | `int` | NULL | NULL | Total tokens consumed by the run (sum of its steps, as reported). `NULL` until the run finishes. |
| `started_at` | `timestamptz` | NULL | NULL | When execution started (leaves `queued`). |
| `finished_at` | `timestamptz` | NULL | NULL | When the run reached a terminal status. |
| `created_at` | `timestamptz` | NOT NULL | `now()` | When the run was queued. |
| `updated_at` | `timestamptz` | NOT NULL | `now()` | |

- **Primary key:** `id`.
- **Foreign keys:** `agent_id → agents.id` `ON DELETE CASCADE`;
  `triggered_by_id → users.id` `ON DELETE SET NULL`;
  `workflow_id → workflows.id` `ON DELETE SET NULL`;
  `ai_conversation_id → ai_conversations.id` `ON DELETE SET NULL`.
- **Unique:** none.
- **Check:** `chk_agent_runs_terminal` — `status NOT IN ('succeeded','failed','cancelled','timed_out') OR finished_at IS NOT NULL`;
  `chk_agent_runs_tokens` — `total_tokens IS NULL OR total_tokens >= 0`.
- **Indexes:**
  - `idx_agent_runs_agent_created` on (`agent_id`, `created_at DESC`) — run history for an agent (§13.3).
  - `idx_agent_runs_user_created` on (`triggered_by_id`, `created_at DESC`) — runs triggered by a user.
  - `idx_agent_runs_status` on (`status`, `created_at`) `WHERE status IN ('queued','running')` — the run worker's queue / stuck-run sweeper.
  - `idx_agent_runs_workflow` on (`workflow_id`, `created_at DESC`) — runs for a workflow.

### 9.35 `agent_run_steps`

**Purpose.** Append-only step log for an agent run: each LLM call, tool
call, memory read/write, and system event in order. This is the audit
trail for "what did the agent do, in what order".

**Soft delete:** no (append-only). **Audited:** no.

| Column | Type | Null | Default | Description |
|---|---|---|---|---|
| `id` | `uuid` | NOT NULL | — (app-generated UUIDv7) | Primary key. |
| `agent_run_id` | `uuid` | NOT NULL | — | FK to `agent_runs.id`. |
| `step_index` | `int` | NOT NULL | — | 0-based order within the run. Unique per run. |
| `step_type` | `agent_run_step_type` | NOT NULL | — | `llm_call` / `tool_call` / `memory_read` / `memory_write` / `user_message` / `system_event`. |
| `name` | `text` | NULL | NULL | Step name (tool name for `tool_call`, model slug for `llm_call`). |
| `input` | `jsonb` | NOT NULL | `'{}'::jsonb` | Step input. |
| `output` | `jsonb` | NULL | NULL | Step output. `NULL` while the step is in progress. |
| `tokens_used` | `int` | NULL | NULL | Tokens consumed by this step, if applicable. |
| `started_at` | `timestamptz` | NOT NULL | `now()` | |
| `finished_at` | `timestamptz` | NULL | NULL | `NULL` while the step is in progress. |
| `created_at` | `timestamptz` | NOT NULL | `now()` | |

- **Primary key:** `id`.
- **Foreign keys:** `agent_run_id → agent_runs.id` `ON DELETE CASCADE`.
- **Unique:** `uq_agent_run_steps_run_index` on (`agent_run_id`, `step_index`).
- **Check:** `chk_run_steps_index` — `step_index >= 0`;
  `chk_run_steps_tokens` — `tokens_used IS NULL OR tokens_used >= 0`.
- **Indexes:**
  - `idx_run_steps_run_order` on (`agent_run_id`, `step_index ASC`) — steps in order for a run (covered by the unique index; listed for the read path).

### 9.36 `agent_memories`

**Purpose.** Long-term memory entries for an agent, scoped to a user:
facts/preferences the agent has learned and may recall in future runs.
Memory content is user data and is subject to the same deletion rules
as other user data (§11).

**Soft delete:** yes. **Audited:** no.

| Column | Type | Null | Default | Description |
|---|---|---|---|---|
| `id` | `uuid` | NOT NULL | — (app-generated UUIDv7) | Primary key. |
| `agent_id` | `uuid` | NOT NULL | — | FK to `agents.id`. |
| `user_id` | `uuid` | NOT NULL | — | FK to `users.id`. The user this memory is about / belongs to. An agent's memory for user A must never be served to user B — enforced by always filtering on both `agent_id` and `user_id`. |
| `memory_type` | `text` | NOT NULL | `'fact'` | Memory kind, e.g. `fact`, `preference`, `summary`. Application-defined; the values in use must be documented in `API_SPEC.md`. (Kept as `text`, not an enum, because the set is expected to grow — see §3.4.) |
| `content` | `text` | NOT NULL | — | The memory text. Max 5,000 chars. |
| `importance_score` | `int` | NOT NULL | `0` | 0–100, used for recall ranking. Application-defined. |
| `source_run_id` | `uuid` | NULL | NULL | FK to `agent_runs.id` (`ON DELETE SET NULL`). The run that created this memory, if any. |
| `deleted_at` | `timestamptz` | NULL | NULL | Soft-delete timestamp. |
| `created_at` | `timestamptz` | NOT NULL | `now()` | |
| `updated_at` | `timestamptz` | NOT NULL | `now()` | |

- **Primary key:** `id`.
- **Foreign keys:** `agent_id → agents.id` `ON DELETE CASCADE`;
  `user_id → users.id` `ON DELETE CASCADE`;
  `source_run_id → agent_runs.id` `ON DELETE SET NULL`.
- **Unique:** none.
- **Check:** `chk_memories_importance` — `importance_score BETWEEN 0 AND 100`;
  `chk_memories_content` — `char_length(content) BETWEEN 1 AND 5000`.
- **Indexes:**
  - `idx_memories_agent_user` on (`agent_id`, `user_id`, `importance_score DESC`, `updated_at DESC`) `WHERE deleted_at IS NULL` — recall: top memories for (agent, user).
  - `idx_memories_user` on (`user_id`, `created_at DESC`) `WHERE deleted_at IS NULL` — "all memories about me" (for export / erasure, §11).

### 9.37 `workflows` (automations)

**Purpose.** A workflow/automation: a trigger + an agent (or a direct
action) that runs when the trigger fires. The table is named `workflows`
(the domain term); "automations" is the product synonym used in the
task and in `PRD.md`.

**Soft delete:** yes. **Audited:** yes — creation, deletion, status changes.

| Column | Type | Null | Default | Description |
|---|---|---|---|---|
| `id` | `uuid` | NOT NULL | — (app-generated UUIDv7) | Primary key. |
| `owner_id` | `uuid` | NOT NULL | — | FK to `users.id`. Owner. |
| `agent_id` | `uuid` | NULL | NULL | FK to `agents.id` (`ON DELETE SET NULL`). The agent to run. `NULL` for trigger-only workflows whose action is defined in `action` (see OQ-12). |
| `name` | `text` | NOT NULL | — | Workflow name. Max 100 chars. |
| `description` | `text` | NULL | NULL | Optional description. Max 1,000 chars. |
| `trigger_type` | `workflow_trigger_type` | NOT NULL | — | `schedule` / `message_received` / `keyword` / `manual` / `webhook`. |
| `trigger_config` | `jsonb` | NOT NULL | `'{}'::jsonb` | Trigger configuration: cron expression for `schedule`, conversation/keyword for `message_received`/`keyword`, webhook secret reference for `webhook` (a reference, never the secret itself). Shape per `trigger_type` must be documented in `API_SPEC.md`. |
| `action` | `jsonb` | NOT NULL | `'{}'::jsonb` | What to do when triggered (agent input template, message template, target conversation). Shape must be documented in `API_SPEC.md`. |
| `status` | `workflow_status` | NOT NULL | `'active'` | `active` / `paused` / `archived`. Only `active` workflows fire. |
| `last_run_at` | `timestamptz` | NULL | NULL | Last time the workflow fired (denormalised from `agent_runs`). |
| `next_run_at` | `timestamptz` | NULL | NULL | Next scheduled fire time, for `schedule` triggers. Maintained by the scheduler. |
| `deleted_at` | `timestamptz` | NULL | NULL | Soft-delete timestamp. |
| `created_at` | `timestamptz` | NOT NULL | `now()` | |
| `updated_at` | `timestamptz` | NOT NULL | `now()` | |

- **Primary key:** `id`.
- **Foreign keys:** `owner_id → users.id` `ON DELETE CASCADE`;
  `agent_id → agents.id` `ON DELETE SET NULL`.
- **Unique:** none.
- **Check:** `chk_workflows_name` — `char_length(name) BETWEEN 1 AND 100`.
- **Indexes:**
  - `idx_workflows_owner` on (`owner_id`, `updated_at DESC`) `WHERE deleted_at IS NULL` — "my workflows".
  - `idx_workflows_next_run` on (`next_run_at`) `WHERE status = 'active' AND trigger_type = 'schedule' AND deleted_at IS NULL` — the scheduler's due-work query.
  - `idx_workflows_agent` on (`agent_id`) `WHERE deleted_at IS NULL` — workflows using an agent.

### 9.38 `subscriptions`

**Purpose.** A user's subscription to a plan: the current and historical
record of which plan a user is on, its status, and its billing-period
boundaries. Payment itself is external — see §9.42 and the note below.

**Soft delete:** no — subscriptions are status-driven history; a
cancelled subscription stays as a row with `status = 'cancelled'`.
**Audited:** yes — plan changes, cancellation, and status changes.

| Column | Type | Null | Default | Description |
|---|---|---|---|---|
| `id` | `uuid` | NOT NULL | — (app-generated UUIDv7) | Primary key. |
| `user_id` | `uuid` | NOT NULL | — | FK to `users.id`. |
| `plan_id` | `uuid` | NOT NULL | — | FK to `plans.id`. |
| `status` | `subscription_status` | NOT NULL | `'active'` | `active` / `trialing` / `past_due` / `cancelled` / `expired` / `paused`. |
| `provider_subscription_id` | `text` | NULL | NULL | The payment provider's subscription identifier (e.g. Stripe subscription ID). Opaque reference only. Unique when present. |
| `current_period_start` | `timestamptz` | NULL | NULL | Start of the current billing period, as reported by the provider. |
| `current_period_end` | `timestamptz` | NULL | NULL | End of the current billing period. |
| `trial_ends_at` | `timestamptz` | NULL | NULL | Trial end, if trialing. |
| `cancelled_at` | `timestamptz` | NULL | NULL | When cancelled, if cancelled. |
| `cancel_at_period_end` | `boolean` | NOT NULL | `false` | Whether the subscription cancels at the end of the current period (rather than immediately). |
| `created_at` | `timestamptz` | NOT NULL | `now()` | |
| `updated_at` | `timestamptz` | NOT NULL | `now()` | |

- **Primary key:** `id`.
- **Foreign keys:** `user_id → users.id` `ON DELETE CASCADE`;
  `plan_id → plans.id` `ON DELETE RESTRICT` (a plan with subscriptions cannot be deleted; retire it — §9.39).
- **Unique:** `uq_subscriptions_provider_id` on (`provider_subscription_id`) `WHERE provider_subscription_id IS NOT NULL`;
  `uq_subscriptions_user_active` on (`user_id`) `WHERE status IN ('active','trialing','past_due','paused')` — at most one live subscription per user (partial unique index; the application must also enforce this on plan change, because a race between two inserts is possible without a lock — see OQ-13).
- **Check:** `chk_subscriptions_period` — `current_period_start IS NULL OR current_period_end IS NULL OR current_period_start < current_period_end`;
  `chk_subscriptions_cancelled` — `status <> 'cancelled' OR cancelled_at IS NOT NULL`.
- **Indexes:**
  - `idx_subscriptions_user` on (`user_id`, `created_at DESC`) — subscription history for a user.
  - `idx_subscriptions_period_end` on (`current_period_end`) `WHERE status IN ('active','trialing')` — renewal/expiry sweeper.
- **Notes — payment provider is external.** This table stores a
  provider subscription *reference* only. Card numbers, bank details,
  and provider secrets are never stored in PostgreSQL. Invoices
  (§9.41) and payments (§9.42) likewise store references and amounts,
  not payment instruments. The provider of record, webhook handling,
  and reconciliation are specified in `ARCHITECTURE.md` / `PRD.md`,
  not here.

### 9.39 `plans`

**Purpose.** A subscription plan: Free / Plus / Pro / Business /
Enterprise. Plans are data, not code: adding or retiring a plan is a
data change (admin action), not a release. **No prices are hardcoded
in this document and none are stored as literals in this table** —
see the note below.

**Soft delete:** yes — retiring a plan soft-deletes it.
**Audited:** yes — plan creation, retirement, and changes.

| Column | Type | Null | Default | Description |
|---|---|---|---|---|
| `id` | `uuid` | NOT NULL | — (app-generated UUIDv7) | Primary key. |
| `slug` | `plan_slug` | NOT NULL | — | `free` / `plus` / `pro` / `business` / `enterprise`. Unique among non-deleted plans. |
| `name` | `text` | NOT NULL | — | Display name, e.g. `Plus`. Max 100 chars. |
| `description` | `text` | NULL | NULL | Optional description. Max 1,000 chars. |
| `is_active` | `boolean` | NOT NULL | `true` | Whether the plan is offered to new subscribers. Retired plans have `is_active = false` and eventually `deleted_at` set. |
| `provider_price_ref` | `text` | NULL | NULL | **Reference** to the price in the payment provider (e.g. a Stripe Price ID), if the plan is paid. `NULL` for Free. This is a reference, not an amount: the amount of money is provider-side data. No amount column exists on this table by design. |
| `sort_order` | `int` | NOT NULL | `0` | Display order in plan listings. |
| `deleted_at` | `timestamptz` | NULL | NULL | Soft-delete timestamp. |
| `created_at` | `timestamptz` | NOT NULL | `now()` | |
| `updated_at` | `timestamptz` | NOT NULL | `now()` | |

- **Primary key:** `id`.
- **Foreign keys:** none.
- **Unique:** `uq_plans_slug` on (`slug`) `WHERE deleted_at IS NULL`.
- **Check:** `chk_plans_name` — `char_length(name) BETWEEN 1 AND 100`.
- **Indexes:** `idx_plans_active_order` on (`is_active`, `sort_order`) `WHERE deleted_at IS NULL` — plan listing.
- **Notes — no hardcoded prices.** The product's plans are Free / Plus /
  Pro / Business / Enterprise, but this specification deliberately
  contains no price values. Prices live with the payment provider and
  are referenced by `provider_price_ref`; changing a price is a
  provider-side / admin action, not a schema change. Any document that
  lists a price for a plan is stating product/pricing information, not
  schema, and must be kept in `PRD.md` or the provider dashboard —
  not in this file and not in a migration.

### 9.40 `plan_features`

**Purpose.** Feature and quota definitions for a plan: which features a
plan includes and what its limits are. Quotas are **admin-configurable**
— changing a limit is a row update here (or in `quotas`, §9.44), not a
code change.

**Soft delete:** no — follows the plan (a feature row is deleted when
its plan version is superseded; history is kept via `plans` /
`subscriptions`, not via soft-deleted feature rows).
**Audited:** yes — feature/quota changes.

| Column | Type | Null | Default | Description |
|---|---|---|---|---|
| `id` | `uuid` | NOT NULL | — (app-generated UUIDv7) | Primary key. |
| `plan_id` | `uuid` | NOT NULL | — | FK to `plans.id`. |
| `feature_key` | `text` | NOT NULL | — | Machine key, e.g. `ai_messages_per_month`, `max_group_members`, `storage_gb`, `agent_runs_per_month`, `max_agents`. The keys in use and their units must be documented in `PRD.md` before a new key is introduced. |
| `feature_name` | `text` | NULL | NULL | Human label for admin display. |
| `value_text` | `text` | NULL | NULL | Value when the feature is a flag or a string (e.g. `'true'`, `'unlimited'`). |
| `value_int` | `bigint` | NULL | NULL | Value when the feature is a numeric limit. `NULL` means "not a numeric limit". A conventional value for "unlimited" is `-1` — see the check below; the convention must be documented in `PRD.md` and applied consistently. |
| `unit` | `text` | NULL | NULL | Unit of `value_int`, e.g. `messages`, `tokens`, `gb`, `members`, `runs`. |
| `created_at` | `timestamptz` | NOT NULL | `now()` | |
| `updated_at` | `timestamptz` | NOT NULL | `now()` | |

- **Primary key:** `id`.
- **Foreign keys:** `plan_id → plans.id` `ON DELETE CASCADE`.
- **Unique:** `uq_plan_features_plan_key` on (`plan_id`, `feature_key`).
- **Check:** `chk_plan_features_value` — `value_text IS NOT NULL OR value_int IS NOT NULL`
  (a feature row must carry a value in at least one form);
  `chk_plan_features_int` — `value_int IS NULL OR value_int >= -1`.
- **Indexes:**
  - `idx_plan_features_plan` on (`plan_id`, `feature_key`) — features for a plan (covered by the unique index; listed for the read path).

### 9.41 `invoices`

**Purpose.** A billing invoice for a subscription: the provider's
invoice, mirrored in PostgreSQL for display and reconciliation.
Financial record — never deleted in place (see §11.3).

**Soft delete:** no. **Audited:** yes — status changes.

| Column | Type | Null | Default | Description |
|---|---|---|---|---|
| `id` | `uuid` | NOT NULL | — (app-generated UUIDv7) | Primary key. |
| `subscription_id` | `uuid` | NOT NULL | — | FK to `subscriptions.id`. |
| `user_id` | `uuid` | NOT NULL | — | FK to `users.id`. Denormalised for "my invoices" without joining subscriptions. |
| `provider_invoice_id` | `text` | NULL | NULL | The payment provider's invoice identifier. Unique when present. |
| `status` | `invoice_status` | NOT NULL | `'draft'` | `draft` / `open` / `paid` / `void` / `uncollectible`. |
| `amount_due_minor` | `bigint` | NOT NULL | — | Amount due in minor units (e.g. cents). See §3.9 — money is integer minor units, never float. |
| `amount_paid_minor` | `bigint` | NOT NULL | `0` | Amount paid in minor units. |
| `currency` | `char(3)` | NOT NULL | `'USD'` | ISO 4217 currency code. The default `USD` is a schema default only; the product's actual currencies are a `PRD.md` matter (see OQ-14). |
| `period_start` | `timestamptz` | NULL | NULL | Billing period covered, start. |
| `period_end` | `timestamptz` | NULL | NULL | Billing period covered, end. |
| `due_at` | `timestamptz` | NULL | NULL | Due date, if any. |
| `paid_at` | `timestamptz` | NULL | NULL | When paid, if paid. |
| `created_at` | `timestamptz` | NOT NULL | `now()` | |
| `updated_at` | `timestamptz` | NOT NULL | `now()` | |

- **Primary key:** `id`.
- **Foreign keys:** `subscription_id → subscriptions.id` `ON DELETE RESTRICT`
  (an invoice must not disappear with its subscription);
  `user_id → users.id` `ON DELETE RESTRICT`.
- **Unique:** `uq_invoices_provider_id` on (`provider_invoice_id`) `WHERE provider_invoice_id IS NOT NULL`.
- **Check:** `chk_invoices_amounts` — `amount_due_minor >= 0 AND amount_paid_minor >= 0 AND amount_paid_minor <= amount_due_minor`;
  `chk_invoices_paid` — `status <> 'paid' OR paid_at IS NOT NULL`.
- **Indexes:**
  - `idx_invoices_user` on (`user_id`, `created_at DESC`) — "my invoices".
  - `idx_invoices_subscription` on (`subscription_id`, `created_at DESC`).
  - `idx_invoices_status_due` on (`status`, `due_at`) `WHERE status = 'open'` — overdue-invoice sweeper.

### 9.42 `payments`

**Purpose.** A payment attempt against an invoice. One invoice may have
several payments (retry, partial, refund). **Reference only — the
payment provider is external; never store full card data.**
See §9.38 note.

**Soft delete:** no — financial record. **Audited:** yes — status changes.

| Column | Type | Null | Default | Description |
|---|---|---|---|---|
| `id` | `uuid` | NOT NULL | — (app-generated UUIDv7) | Primary key. |
| `invoice_id` | `uuid` | NOT NULL | — | FK to `invoices.id`. |
| `user_id` | `uuid` | NOT NULL | — | FK to `users.id`. Denormalised for "my payments". |
| `provider_payment_id` | `text` | NULL | NULL | The payment provider's payment/charge identifier. Unique when present. |
| `provider_payment_method_ref` | `text` | NULL | NULL | Opaque provider reference to the payment method used (e.g. a Stripe PaymentMethod ID or a last-4 + brand display string supplied by the provider). **Never a full card number, never a CVV, never a full bank account number.** |
| `status` | `payment_status` | NOT NULL | `'pending'` | `succeeded` / `failed` / `pending` / `refunded` / `cancelled`. |
| `amount_minor` | `bigint` | NOT NULL | — | Amount in minor units. |
| `currency` | `char(3)` | NOT NULL | `'USD'` | ISO 4217 code (see §9.41 note on currency). |
| `failure_reason` | `text` | NULL | NULL | Provider-reported failure reason, if any. Must not contain card data. |
| `created_at` | `timestamptz` | NOT NULL | `now()` | |
| `updated_at` | `timestamptz` | NOT NULL | `now()` | |

- **Primary key:** `id`.
- **Foreign keys:** `invoice_id → invoices.id` `ON DELETE RESTRICT`;
  `user_id → users.id` `ON DELETE RESTRICT`.
- **Unique:** `uq_payments_provider_id` on (`provider_payment_id`) `WHERE provider_payment_id IS NOT NULL`.
- **Check:** `chk_payments_amount` — `amount_minor >= 0`;
  `chk_payments_failure` — `status <> 'failed' OR failure_reason IS NOT NULL OR true`
  — intentionally permissive in v0.1 (a failed payment without a
  provider reason is possible); tighten only by a recorded decision.
- **Indexes:**
  - `idx_payments_invoice` on (`invoice_id`, `created_at DESC`) — payment attempts for an invoice.
  - `idx_payments_user` on (`user_id`, `created_at DESC`) — "my payments".

### 9.43 `usage_records`

**Purpose.** Append-only metering events: one row per metered unit of
consumption (AI message, tokens, agent run, media bytes, storage,
call minutes, message sent). This is the table billing and quota
enforcement read; `ai_messages.prompt_tokens` and `calls.duration_seconds`
are the sources, not the billing record (see §13.4).

**Soft delete:** no (append-only). Partitioned by time — §10.
**Audited:** no.

| Column | Type | Null | Default | Description |
|---|---|---|---|---|
| `id` | `uuid` | NOT NULL | — (app-generated UUIDv7) | Primary key. |
| `user_id` | `uuid` | NOT NULL | — | FK to `users.id`. Whose usage this is. |
| `subscription_id` | `uuid` | NULL | NULL | FK to `subscriptions.id` (`ON DELETE SET NULL`). The subscription in effect at the time, if any. `NULL` for Free-plan usage without a subscription row. |
| `event_type` | `usage_event_type` | NOT NULL | — | `ai_message` / `ai_tokens` / `agent_run` / `media_upload_bytes` / `storage_bytes` / `call_minutes` / `message_sent`. |
| `quantity` | `bigint` | NOT NULL | — | Amount consumed in the event's unit (tokens, bytes, minutes, count = 1). Must be `>= 0`. |
| `unit` | `text` | NOT NULL | — | Unit label, e.g. `tokens`, `bytes`, `minutes`, `count`. Must agree with `event_type`; enforced in application code. |
| `reference_id` | `uuid` | NULL | NULL | ID of the source row, if any (e.g. the `ai_messages.id` or `agent_runs.id` that caused this usage). No FK — the reference may point at different tables depending on `event_type` (see §9.27 note pattern). |
| `reference_type` | `text` | NULL | NULL | What `reference_id` points at, e.g. `ai_message`, `agent_run`, `call`, `media_asset`. |
| `recorded_at` | `timestamptz` | NOT NULL | `now()` | When the usage happened. The partitioning key companion — see §10. (Distinct from `created_at` so that a late-arriving record can be recorded with its true event time.) |
| `created_at` | `timestamptz` | NOT NULL | `now()` | When the row was written. |

- **Primary key:** `id`. (With partitioning — §10 — the PK becomes `(id, recorded_at)`.)
- **Foreign keys:** `user_id → users.id` `ON DELETE CASCADE`;
  `subscription_id → subscriptions.id` `ON DELETE SET NULL`.
- **Unique:** none. (Idempotency for a usage event is by
  (`event_type`, `reference_id`, `reference_type`) in application code
  with a unique index — see OQ-15; the v0.1 schema does not impose it
  because a single source event may legitimately produce more than one
  usage row, e.g. both `ai_message` and `ai_tokens` for one AI message.)
- **Check:** `chk_usage_quantity` — `quantity >= 0`.
- **Indexes:**
  - `idx_usage_user_month` on (`user_id`, `event_type`, `recorded_at DESC`) — usage per user per month (§13.4). This is the billing read path.
  - `idx_usage_subscription` on (`subscription_id`, `recorded_at DESC`) `WHERE subscription_id IS NOT NULL`.
  - `idx_usage_reference` on (`reference_type`, `reference_id`) — "usage caused by this source row" (deduplication / audit support).
- **Notes.** Usage rows are written in the same transaction as (or
  immediately after) the metered action, and must never be written
  twice for the same action. Where the metered action and the usage
  write live in different services, the write must be idempotent on
  (`event_type`, `reference_id`) — see OQ-15. Usage is the enforcement
  input for quotas (§9.44): the quota check reads the sum for the
  current period and compares it with the applicable limit; the limit
  itself is admin-configurable (§9.40, §9.44).

### 9.44 `quotas`

**Purpose.** Quota limits: plan-default limits and per-user overrides.
The effective limit for a user is: per-user override if one exists,
otherwise the plan-default for the user's current plan, otherwise the
`plan_features` value for that plan (§9.40). The precedence rule is
application logic and must be implemented in exactly one place
(the quota service) — not re-implemented per caller.

**Soft delete:** no — a quota row is deleted when the override/default
is removed. **Audited:** yes — quota changes.

| Column | Type | Null | Default | Description |
|---|---|---|---|---|
| `id` | `uuid` | NOT NULL | — (app-generated UUIDv7) | Primary key. |
| `scope` | `quota_scope` | NOT NULL | — | `plan` (default for a plan) or `user` (override for one user). |
| `plan_id` | `uuid` | NULL | NULL | FK to `plans.id` (`ON DELETE CASCADE`). Set when `scope = 'plan'`. |
| `user_id` | `uuid` | NULL | NULL | FK to `users.id` (`ON DELETE CASCADE`). Set when `scope = 'user'`. |
| `feature_key` | `text` | NOT NULL | — | Same key space as `plan_features.feature_key` (§9.40). |
| `limit_value` | `bigint` | NOT NULL | — | The limit. `-1` = unlimited, by the same convention as §9.40. |
| `period` | `text` | NOT NULL | `'monthly'` | The period the limit applies over: `monthly`, `daily`, or `total` (lifetime). Application-validated; the values in use must be documented in `PRD.md`. |
| `created_at` | `timestamptz` | NOT NULL | `now()` | |
| `updated_at` | `timestamptz` | NOT NULL | `now()` | |

- **Primary key:** `id`.
- **Foreign keys:** `plan_id → plans.id` `ON DELETE CASCADE`;
  `user_id → users.id` `ON DELETE CASCADE`.
- **Unique:** `uq_quotas_plan_feature_period` on (`plan_id`, `feature_key`, `period`) `WHERE scope = 'plan'`;
  `uq_quotas_user_feature_period` on (`user_id`, `feature_key`, `period`) `WHERE scope = 'user'`.
- **Check:** `chk_quotas_scope` — `(scope = 'plan') = (plan_id IS NOT NULL AND user_id IS NULL)` AND `(scope = 'user') = (user_id IS NOT NULL AND plan_id IS NULL)`
  (exactly one of `plan_id` / `user_id` is set, matching `scope`);
  `chk_quotas_limit` — `limit_value >= -1`;
  `chk_quotas_period` — `period IN ('monthly','daily','total')`.
- **Indexes:**
  - `idx_quotas_user_feature` on (`user_id`, `feature_key`, `period`) `WHERE scope = 'user'` — per-user override lookup.
  - `idx_quotas_plan_feature` on (`plan_id`, `feature_key`, `period`) `WHERE scope = 'plan'` — plan-default lookup.

### 9.45 `audit_logs`

**Purpose.** Append-only audit record for administrative and sensitive
actions: who did what, to what, when, and from where. This is the
system's audit trail. It is **never** updated or deleted in place
(see §11.3).

**Soft delete:** no (append-only). Partitioned by time — §10.
**Audited:** n/a — this table *is* the audit.

| Column | Type | Null | Default | Description |
|---|---|---|---|---|
| `id` | `uuid` | NOT NULL | — (app-generated UUIDv7) | Primary key. |
| `actor_user_id` | `uuid` | NULL | NULL | FK to `users.id` (`ON DELETE SET NULL`). Who performed the action. `NULL` = system/automated action (in which case `actor_type = 'system'`). |
| `actor_type` | `text` | NOT NULL | `'user'` | `user`, `admin`, or `system`. Application-validated. |
| `action` | `text` | NOT NULL | — | Action identifier, e.g. `user.suspend`, `plan.update`, `group.delete`, `quota.update`, `auth.password_change`. Recorded as `text`, not an enum, because the action set is open-ended (§5). The values in use must be documented in `API_SPEC.md` / `SECURITY.md`. |
| `target_type` | `text` | NOT NULL | — | Type of the affected entity, e.g. `user`, `group`, `plan`, `subscription`. |
| `target_id` | `uuid` | NULL | NULL | ID of the affected entity. No FK (polymorphic target — same trade-off as §9.27). `NULL` when the action has no single target (e.g. a bulk operation). |
| `details` | `jsonb` | NOT NULL | `'{}'::jsonb` | Structured details (before/after values for the fields that changed, where relevant). **Must not contain secrets, passwords, tokens, or full card data.** See §11.4 on anonymisation. |
| `ip_address` | `inet` | NULL | NULL | Source IP, if known. |
| `user_agent` | `text` | NULL | NULL | User-Agent, if known. |
| `created_at` | `timestamptz` | NOT NULL | `now()` | When the action happened. Partitioning key companion — §10. |

- **Primary key:** `id`. (With partitioning — §10 — the PK becomes `(id, created_at)`.)
- **Foreign keys:** `actor_user_id → users.id` `ON DELETE SET NULL`
  (audit rows survive the actor's deletion — the actor is then shown as
  a tombstone; see §11.4).
- **Unique:** none.
- **Check:** `chk_audit_actor` — `actor_type <> 'system' OR actor_user_id IS NULL OR true`
  — intentionally permissive in v0.1; a system action *may* still record
  the user it acted on behalf of in `details`.
- **Indexes:**
  - `idx_audit_actor_time` on (`actor_user_id`, `created_at DESC`) — "actions by this admin/user".
  - `idx_audit_target` on (`target_type`, `target_id`, `created_at DESC`) — "history of this entity".
  - `idx_audit_action_time` on (`action`, `created_at DESC`) — "all occurrences of this action".
  - `idx_audit_created` on (`created_at DESC`) — chronological audit review.
- **Notes.**
  - Writes to `audit_logs` must be in the same transaction as the action
    they record, wherever the action and the audit write share a database
    transaction. Where they cannot share a transaction, the audit write
    must be best-effort with a retry, and the gap must be visible in
    monitoring — an action without its audit row is a defect, not an
    optimisation.
  - `audit_logs` has no `updated_at` and no `deleted_at` by design.
    Correction of a wrong audit row is a new row (a compensating entry),
    never an update.

### 9.46 `admin_roles`

**Purpose.** An administrative role (e.g. `super_admin`, `moderator`,
`support`, `billing_admin`). Roles are data, so new roles can be added
without a code change; what a role *can do* is defined by its
permissions list.

**Soft delete:** yes. **Audited:** yes — role creation/deletion/permission changes.

| Column | Type | Null | Default | Description |
|---|---|---|---|---|
| `id` | `uuid` | NOT NULL | — (app-generated UUIDv7) | Primary key. |
| `name` | `text` | NOT NULL | — | Human name, e.g. `Moderator`. Max 100 chars. |
| `slug` | `text` | NOT NULL | — | Machine slug, e.g. `moderator`. Unique among non-deleted roles. |
| `description` | `text` | NULL | NULL | Optional description. |
| `permissions` | `jsonb` | NOT NULL | `'[]'::jsonb` | Array of permission strings, e.g. `["users.suspend", "reports.resolve", "plans.update"]`. The permission strings in use are the authorisation contract and must be documented in `SECURITY.md` / `API_SPEC.md` before a new one is introduced. The database does not validate them. |
| `is_system` | `boolean` | NOT NULL | `false` | Whether the role is built-in (cannot be deleted by an admin, only by a migration). |
| `deleted_at` | `timestamptz` | NULL | NULL | Soft-delete timestamp. |
| `created_at` | `timestamptz` | NOT NULL | `now()` | |
| `updated_at` | `timestamptz` | NOT NULL | `now()` | |

- **Primary key:** `id`.
- **Foreign keys:** none.
- **Unique:** `uq_admin_roles_slug` on (`slug`) `WHERE deleted_at IS NULL`.
- **Indexes:** `idx_admin_roles_system` on (`is_system`) `WHERE deleted_at IS NULL`.

### 9.47 `admin_role_assignments`

**Purpose.** Assignment of an admin role to a user: who holds which role,
granted by whom, and when it was revoked. Revocation is `revoked_at`,
not deletion, so role history is preserved.

**Soft delete:** no — revocation is `revoked_at`. **Audited:** yes —
grant and revoke are audit events.

| Column | Type | Null | Default | Description |
|---|---|---|---|---|
| `id` | `uuid` | NOT NULL | — (app-generated UUIDv7) | Primary key. |
| `user_id` | `uuid` | NOT NULL | — | FK to `users.id`. The user receiving the role. |
| `role_id` | `uuid` | NOT NULL | — | FK to `admin_roles.id`. |
| `granted_by_id` | `uuid` | NULL | NULL | FK to `users.id` (`ON DELETE SET NULL`). Who granted it. |
| `granted_at` | `timestamptz` | NOT NULL | `now()` | |
| `revoked_at` | `timestamptz` | NULL | NULL | When revoked, if revoked. `NULL` = currently held. |
| `revoked_by_id` | `uuid` | NULL | NULL | FK to `users.id` (`ON DELETE SET NULL`). Who revoked it. |
| `created_at` | `timestamptz` | NOT NULL | `now()` | |
| `updated_at` | `timestamptz` | NOT NULL | `now()` | |

- **Primary key:** `id`.
- **Foreign keys:** `user_id → users.id` `ON DELETE CASCADE`;
  `role_id → admin_roles.id` `ON DELETE CASCADE`;
  `granted_by_id → users.id` `ON DELETE SET NULL`;
  `revoked_by_id → users.id` `ON DELETE SET NULL`.
- **Unique:** `uq_role_assignments_active` on (`user_id`, `role_id`) `WHERE revoked_at IS NULL` — a user holds a given role at most once at a time.
- **Check:** `chk_assignments_revoked` — `revoked_at IS NULL OR revoked_by_id IS NOT NULL OR true`
  — intentionally permissive in v0.1 (system revocation may have no
  human revoker); tighten only by a recorded decision.
- **Indexes:**
  - `idx_assignments_user` on (`user_id`, `revoked_at`) — roles held (and held historically) by a user.
  - `idx_assignments_role` on (`role_id`, `revoked_at`) — holders of a role.
- **Notes.** `users.is_admin` (§9.1) is derived from this table: it is
  `true` iff the user has at least one assignment with `revoked_at IS NULL`.
  The application must keep the flag in sync on grant/revoke.

### 9.48 `feature_flags`

**Purpose.** A feature flag: a named switch that can be enabled for all
users, for a percentage, or for a targeted set, without a release.
Targeting lives in `jsonb` (not as FKs) by design — see the note below.

**Soft delete:** yes. **Audited:** yes — flag creation, enable/disable, targeting changes.

| Column | Type | Null | Default | Description |
|---|---|---|---|---|
| `id` | `uuid` | NOT NULL | — (app-generated UUIDv7) | Primary key. |
| `key` | `text` | NOT NULL | — | Machine key, e.g. `ai_agents_v2`, `channel_reactions`. Unique among non-deleted flags. |
| `name` | `text` | NOT NULL | — | Human name. Max 100 chars. |
| `description` | `text` | NULL | NULL | What the flag controls. |
| `is_enabled` | `boolean` | NOT NULL | `false` | Global on/off. Targeting (below) only applies when this is `true`. |
| `targeting` | `jsonb` | NOT NULL | `'{}'::jsonb` | Targeting rules, e.g. `{"percentage": 10, "user_ids": ["…"], "plan_slugs": ["pro"]}`. Shape is application-defined; the keys in use must be documented in `ARCHITECTURE.md` / `API_SPEC.md` before use. |
| `deleted_at` | `timestamptz` | NULL | NULL | Soft-delete timestamp. |
| `created_at` | `timestamptz` | NOT NULL | `now()` | |
| `updated_at` | `timestamptz` | NOT NULL | `now()` | |

- **Primary key:** `id`.
- **Foreign keys:** none. Targeting references user IDs / plan slugs
  inside `jsonb` and is **not** referentially enforced — a targeted user
  who is deleted simply never matches again. This is deliberate:
  flag targeting must never block user deletion.
- **Unique:** `uq_feature_flags_key` on (`key`) `WHERE deleted_at IS NULL`.
- **Indexes:** `idx_feature_flags_enabled` on (`is_enabled`) `WHERE deleted_at IS NULL` — flag evaluation cache rebuild.

### 9.49 `notifications`

**Purpose.** A notification for a user: an in-app notification record
(message, mention, reaction, invite, missed call, subscription event,
system notice, AI run finished). Delivery to the device is via
`push_tokens` (§9.50) and/or a realtime channel; this table is the
durable, listable record the user sees in their notification centre.

**Soft delete:** no — notifications are status-driven (`is_read`,
`is_archived`); old rows are pruned by retention (§11.2).
**Audited:** no.

| Column | Type | Null | Default | Description |
|---|---|---|---|---|
| `id` | `uuid` | NOT NULL | — (app-generated UUIDv7) | Primary key. |
| `recipient_id` | `uuid` | NOT NULL | — | FK to `users.id`. Who the notification is for. |
| `actor_id` | `uuid` | NULL | NULL | FK to `users.id` (`ON DELETE SET NULL`). Who caused it (e.g. the message sender). `NULL` for system notifications. |
| `type` | `notification_type` | NOT NULL | — | `message` / `mention` / `reaction` / `group_invite` / `call_missed` / `subscription` / `system` / `ai_run_finished`. |
| `title` | `text` | NOT NULL | — | Notification title. Max 200 chars. |
| `body` | `text` | NULL | NULL | Notification body. Max 500 chars. For E2EE messages the body must be a generic placeholder (e.g. "New message"), never message content — see `SECURITY.md`. |
| `reference_type` | `text` | NULL | NULL | What the notification refers to, e.g. `message`, `conversation`, `group`, `agent_run`, `subscription`. |
| `reference_id` | `uuid` | NULL | NULL | ID of the referenced entity. No FK (polymorphic — same trade-off as §9.27). |
| `is_read` | `boolean` | NOT NULL | `false` | Whether the recipient has read it. |
| `read_at` | `timestamptz` | NULL | NULL | When read. |
| `is_archived` | `boolean` | NOT NULL | `false` | Whether the recipient archived/dismissed it. |
| `created_at` | `timestamptz` | NOT NULL | `now()` | |

- **Primary key:** `id`.
- **Foreign keys:** `recipient_id → users.id` `ON DELETE CASCADE`;
  `actor_id → users.id` `ON DELETE SET NULL`.
- **Unique:** none.
- **Check:** `chk_notifications_read` — `is_read = false OR read_at IS NOT NULL`.
- **Indexes:**
  - `idx_notifications_recipient_unread` on (`recipient_id`, `created_at DESC`) `WHERE is_read = false AND is_archived = false` — unread notification list + badge count.
  - `idx_notifications_recipient_all` on (`recipient_id`, `created_at DESC`) `WHERE is_archived = false` — notification centre list.
  - `idx_notifications_reference` on (`reference_type`, `reference_id`) — notifications about an entity (deduplication support).

### 9.50 `push_tokens`

**Purpose.** A push-notification token for a user's device (FCM/APNs
token or equivalent). One row per (user, device, token). Tokens are
revocable and expire; a token that the push provider reports as
invalid is deleted by the application.

**Soft delete:** no — revocation is `revoked_at`; invalid tokens are
hard-deleted. **Audited:** no.

| Column | Type | Null | Default | Description |
|---|---|---|---|---|
| `id` | `uuid` | NOT NULL | — (app-generated UUIDv7) | Primary key. |
| `user_id` | `uuid` | NOT NULL | — | FK to `users.id`. |
| `device_id` | `uuid` | NULL | NULL | FK to `devices.id` (`ON DELETE SET NULL`). |
| `token` | `text` | NOT NULL | — | The push token as issued by FCM/APNs. Treated as a credential-equivalent: never logged, never returned by the API. Unique. |
| `platform` | `device_platform` | NOT NULL | — | Which push provider this token belongs to (derived from the device platform). |
| `revoked_at` | `timestamptz` | NULL | NULL | When revoked, if revoked. |
| `last_used_at` | `timestamptz` | NULL | NULL | Last successful push delivery via this token. |
| `created_at` | `timestamptz` | NOT NULL | `now()` | |
| `updated_at` | `timestamptz` | NOT NULL | `now()` | |

- **Primary key:** `id`.
- **Foreign keys:** `user_id → users.id` `ON DELETE CASCADE`;
  `device_id → devices.id` `ON DELETE SET NULL`.
- **Unique:** `uq_push_tokens_token` on (`token`).
- **Indexes:**
  - `idx_push_tokens_user_active` on (`user_id`, `platform`) `WHERE revoked_at IS NULL` — tokens to push to for a user.

### 9.51 `identity_keys` (E2EE)

**Purpose.** The long-term public identity key for a device, for the
Signal Protocol. One row per device. See §8 for what is and is not stored.

**Soft delete:** no. **Audited:** yes — identity-key registration and
replacement (a replacement is a security-relevant event).

| Column | Type | Null | Default | Description |
|---|---|---|---|---|
| `id` | `uuid` | NOT NULL | — (app-generated UUIDv7) | Primary key. |
| `user_id` | `uuid` | NOT NULL | — | FK to `users.id`. Denormalised for key lookup by user without joining devices. |
| `device_id` | `uuid` | NOT NULL | — | FK to `devices.id`. One identity key per device. |
| `public_key` | `bytea` | NOT NULL | — | Public identity key bytes (Curve25519, 32 bytes, as defined by libsignal). **Public only — never a private key.** |
| `fingerprint` | `text` | NOT NULL | — | Fingerprint (hash) of the public key, for safety-number / verification display. Computed by the application from `public_key`. |
| `created_at` | `timestamptz` | NOT NULL | `now()` | |
| `updated_at` | `timestamptz` | NOT NULL | `now()` | Updated when the identity key is replaced (re-install / key rotation). |

- **Primary key:** `id`.
- **Foreign keys:** `user_id → users.id` `ON DELETE CASCADE`;
  `device_id → devices.id` `ON DELETE CASCADE`.
- **Unique:** `uq_identity_keys_device` on (`device_id`).
- **Check:** `chk_identity_key_length` — `octet_length(public_key) = 32`.
- **Indexes:**
  - `idx_identity_keys_user` on (`user_id`, `device_id`) — "identity keys for this user" (key-bundle fetch at conversation start).
- **Notes.** Replacing an identity key (new install) updates this row
  in place; the old public key is not retained here. Whether clients
  must be warned on identity change is a `SECURITY.md` / `PRD.md`
  matter, not a schema matter.

### 9.52 `signed_prekeys` (E2EE)

**Purpose.** Signed prekey public keys for a device: the medium-term
prekey that the identity key signs, used in the X3DH handshake. A
device has a current signed prekey and, during rotation, a previous one.

**Soft delete:** no. **Audited:** no (rotation is routine).

| Column | Type | Null | Default | Description |
|---|---|---|---|---|
| `id` | `uuid` | NOT NULL | — (app-generated UUIDv7) | Primary key. |
| `user_id` | `uuid` | NOT NULL | — | FK to `users.id`. Denormalised for lookup. |
| `device_id` | `uuid` | NOT NULL | — | FK to `devices.id`. |
| `key_id` | `int` | NOT NULL | — | Client-assigned key ID (monotonic per device). Unique per device. |
| `public_key` | `bytea` | NOT NULL | — | Signed prekey public key bytes. **Public only.** |
| `signature` | `bytea` | NOT NULL | — | Signature of `public_key` by the identity key, verifiable by any party holding the identity key. |
| `is_current` | `boolean` | NOT NULL | `true` | Whether this is the device's current signed prekey. |
| `superseded_at` | `timestamptz` | NULL | NULL | When this prekey stopped being current, if superseded. |
| `created_at` | `timestamptz` | NOT NULL | `now()` | |
| `updated_at` | `timestamptz` | NOT NULL | `now()` | |

- **Primary key:** `id`.
- **Foreign keys:** `user_id → users.id` `ON DELETE CASCADE`;
  `device_id → devices.id` `ON DELETE CASCADE`.
- **Unique:** `uq_signed_prekeys_device_key` on (`device_id`, `key_id`).
- **Check:** `chk_signed_prekey_length` — `octet_length(public_key) = 32 AND octet_length(signature) = 64`.
- **Indexes:**
  - `idx_signed_prekeys_current` on (`device_id`) `WHERE is_current = true` — current signed prekey for a device (key-bundle fetch).

### 9.53 `one_time_prekeys` (E2EE)

**Purpose.** One-time prekey public keys for a device: single-use
prekeys consumed by the first X3DH handshake with that device.
Claiming one deletes it — see §8.3.

**Soft delete:** no — consumption is a hard `DELETE`.
**Audited:** no.

| Column | Type | Null | Default | Description |
|---|---|---|---|---|
| `id` | `uuid` | NOT NULL | — (app-generated UUIDv7) | Primary key. |
| `user_id` | `uuid` | NOT NULL | — | FK to `users.id`. Denormalised for lookup. |
| `device_id` | `uuid` | NOT NULL | — | FK to `devices.id`. |
| `key_id` | `int` | NOT NULL | — | Client-assigned key ID. Unique per device. |
| `public_key` | `bytea` | NOT NULL | — | One-time prekey public key bytes. **Public only.** |
| `created_at` | `timestamptz` | NOT NULL | `now()` | |

- **Primary key:** `id`.
- **Foreign keys:** `user_id → users.id` `ON DELETE CASCADE`;
  `device_id → devices.id` `ON DELETE CASCADE`.
- **Unique:** `uq_one_time_prekeys_device_key` on (`device_id`, `key_id`).
- **Check:** `chk_one_time_prekey_length` — `octet_length(public_key) = 32`.
- **Indexes:**
  - `idx_one_time_prekeys_device` on (`device_id`, `created_at ASC`) — claim the oldest available prekey; `COUNT(*)` on this index is the remaining-prekey count the client uses to decide when to top up.
- **Notes.** The claim operation must be atomic: `DELETE … WHERE device_id = ? ORDER BY created_at ASC LIMIT 1 RETURNING *`
  (or an equivalent row-locking select-then-delete in one transaction).
  Two concurrent claims must never return the same prekey. The exact
  SQL is an implementation detail; the atomicity requirement is not.

### 9.54 `sender_keys` (E2EE — groups)

**Purpose.** Group Sender Key material for the Signal Protocol's group
messaging (Sender Keys). One row per (conversation, sender device).
The server stores the sender-key *distribution message* so that a new
group member can fetch it; the server cannot use it to decrypt group
messages.

**Soft delete:** no — replaced on membership change (old row deleted,
new row created). **Audited:** no.

| Column | Type | Null | Default | Description |
|---|---|---|---|---|
| `id` | `uuid` | NOT NULL | — (app-generated UUIDv7) | Primary key. |
| `conversation_id` | `uuid` | NOT NULL | — | FK to `conversations.id`. The group conversation. |
| `sender_user_id` | `uuid` | NOT NULL | — | FK to `users.id`. The sender. |
| `sender_device_id` | `uuid` | NOT NULL | — | FK to `devices.id`. The sender's device. |
| `distribution_message` | `bytea` | NOT NULL | — | Opaque sender-key distribution message bytes, as produced by libsignal on the client. The server stores and forwards these bytes; it does not parse or decrypt them, and they contain no private key material in a form the server can use (see `SECURITY.md`). |
| `created_at` | `timestamptz` | NOT NULL | `now()` | |
| `updated_at` | `timestamptz` | NOT NULL | `now()` | Updated when the sender key is rotated. |

- **Primary key:** `id`.
- **Foreign keys:** `conversation_id → conversations.id` `ON DELETE CASCADE`;
  `sender_user_id → users.id` `ON DELETE CASCADE`;
  `sender_device_id → devices.id` `ON DELETE CASCADE`.
- **Unique:** `uq_sender_keys_conversation_sender_device` on (`conversation_id`, `sender_user_id`, `sender_device_id`).
- **Indexes:**
  - `idx_sender_keys_conversation` on (`conversation_id`, `sender_user_id`) — sender keys for a group (new-member fetch).
- **Notes.** When a member is added to or removed from a group, every
  sender's key for that conversation is rotated (new distribution
  message, new row or in-place update — the implementation chooses, but
  the old distribution message must not remain fetchable after rotation).
  Sender keys exist only for `conversations.type = 'group'` (and for
  `channel` discussion conversations where E2EE group messaging applies);
  1:1 conversations use pairwise Double Ratchet sessions and have no
  `sender_keys` rows.

## 10. Partitioning and growth strategy

### 10.1 What is partitioned (design intent)

Partitioning is a **design intent for a future implementation phase**,
not a deployed configuration. No partitioned table exists in Phase 1,
and no partition count, size, or retention number in this section has
been measured against real load.

| Table | Partition by | Intended scheme |
|---|---|---|
| `messages` | `created_at` (monthly) | Range partitions, one per calendar month. The PK on the partitioned table becomes `(id, created_at)`; all queries must include the partition key or accept a scan across partitions. |
| `message_deliveries` | `created_at` (monthly, aligned with `messages`) | Same monthly boundaries as `messages`, so a month's messages and their deliveries can be dropped/archived together. |
| `usage_records` | `recorded_at` (monthly) | Range partitions, one per calendar month. Billing queries are per-month, so they touch one partition. |
| `audit_logs` | `created_at` (monthly) | Range partitions, one per calendar month. Audit review is usually recent; older partitions can be moved to cold storage (see §11.3). |

Tables **not** partitioned in v0.1: everything else. In particular,
`ai_messages` and `notifications` are expected to grow but are not
partitioned until their volume justifies it — adding partitioning later
is a migration, not a redesign, because their access pattern is
already keyed by a timestamp.

Rules for the partitioned tables (to be enforced by the future migration):

1. Every query against a partitioned table must be partition-prunable
   where possible: include a `created_at` / `recorded_at` range, or accept
   the cost explicitly and document why.
2. The application must never assume a row's partition from its `id`
   alone — `id` (UUIDv7) is time-ordered but is not the partition key.
3. Dropping a partition is a data-destruction operation: it requires
   the retention decision in §11 and an `audit_logs` entry by the
   operator, not a silent cron.
4. Prisma 6 support for native PostgreSQL partitioning must be verified
   before the partitioning migration is written (see OQ-16). If Prisma
   cannot model the partitioned table cleanly, the migration is written
   as raw SQL inside a Prisma migration (allowed — §12.1) and the Prisma
   model is kept in sync by hand.

### 10.2 Hot queries and their indexes

These are the queries the schema is optimised for. Each one names the
index that serves it; if a future query cannot use one of these
indexes, that is a reason to add an index (with a rationale, §3.7),
not to add a denormalised column silently.

**Conversation timeline** — `idx_messages_conversation_timeline`
(`conversation_id`, `created_at DESC`, `id DESC`). Keyset pagination
(see §13.1). No `OFFSET`.

**Conversation list** — `conversation_participants` joined to
`conversations` on `last_message_at DESC`, filtered by
`conversation_participants.user_id` and `deleted_at IS NULL`, using
`idx_participants_user_conversations` + `idx_conversations_last_message_at`.
The denormalised `last_message_id` / `last_message_at` on
`conversations` exist so the list does not need a per-conversation
`MAX(created_at)` over `messages`.

**Unread counts** — computed, not stored, in v0.1:
`COUNT(*)` of `messages` in a conversation with
`created_at > (the participant's last-read message's created_at)`
and `sender_id <> :user_id` and `deleted_at IS NULL`, or equivalently
`COUNT(*)` of `message_deliveries` for the user with
`status IN ('sent','delivered')` — see `idx_deliveries_recipient_unread`.
Which of the two is authoritative is Open Question OQ-17: the delivery
table is exact but costs a row per recipient; the last-read-pointer
method is cheap but approximate when messages are deleted or when a
user joins mid-conversation. The example query in §13.2 uses the
last-read-pointer method; do not treat it as the final decision.

**Search** — GIN index on `messages.search_vector` (§9.9), non-E2EE
messages only. E2EE messages are not searchable server-side (see §8.2).
Search is by conversation (or by user across their conversations);
a global search across all messages is not a v0.1 query and must not
be built without a design review (it would scan the GIN index without
a conversation filter).

**Agent run history** — `idx_agent_runs_agent_created`
(`agent_id`, `created_at DESC`) + `idx_agent_runs_user_created`
(§9.34, §13.3).

**Usage per user per month** — `idx_usage_user_month`
(`user_id`, `event_type`, `recorded_at DESC`) (§9.43, §13.4).

**Key-bundle fetch** — `idx_identity_keys_user`, `idx_signed_prekeys_current`,
`idx_one_time_prekeys_device` (§9.51–9.53). This is a latency-sensitive
read (it gates starting a conversation); it must be a small number of
indexed lookups, never a scan.

### 10.3 Search strategy

- Full-text search over message bodies uses PostgreSQL `tsvector` /
  `tsquery` (`to_tsvector` / `plainto_tsquery` or `websearch_to_tsquery`,
  language `english` by default — see OQ-18 for multilingual handling).
- `messages.search_vector` is populated by the application on insert
  and on edit (for non-E2EE messages). A generated column
  (`GENERATED ALWAYS AS (to_tsvector('english', coalesce(body,''))) STORED`)
  is an alternative for a future migration; it is **not** specified for
  v0.1 because it couples the search language to the column definition.
- No separate search engine (e.g. Elasticsearch) is specified for v0.1.
  If message search volume or multilingual requirements outgrow
  PostgreSQL FTS, that is a new architecture decision (see §14), not a
  schema tweak.
- Media is not searchable by content in v0.1. File names (`media_assets.file_name`)
  are searchable only via a `LIKE` / trigram query if the product asks
  for it — no trigram index is specified for v0.1.

### 10.4 Counters and denormalisation — what is stored, what is computed

| Value | Stored or computed | Where / how |
|---|---|---|
| Conversation `last_message_id` / `last_message_at` | Stored (denormalised) | `conversations` (§9.7). Application-maintained. |
| Unread count per conversation | Computed | From `message_deliveries` or the last-read pointer (§10.2, OQ-17). **Not** a stored counter in v0.1. |
| Group / channel member count | Computed | `COUNT(*)` on the member table `WHERE deleted_at IS NULL`. No stored counter in v0.1; add one only with a measured need. |
| Channel post `view_count` | Stored (denormalised) | `channel_posts.view_count` (§9.22). Informational, not exact. |
| Reaction counts per message | Computed | `GROUP BY emoji` on `message_reactions`. No stored counter. |
| Usage totals per user per month | Computed | `SUM(quantity)` on `usage_records` (§13.4). No stored monthly rollup in v0.1; a rollup table is a future optimisation, not a v0.1 table. |
| User storage used | Computed | `SUM(file_size_bytes)` on `media_assets` `WHERE owner_id = ? AND deleted_at IS NULL`. No stored counter. |

The rule: a denormalised value is added only when a measured query
needs it, and its maintenance (which transaction updates it, what
happens on failure) is specified at that time. None of the values
above is cached in Redis as the system of record — Redis may cache a
computed value, but the database remains authoritative (§2).

## 11. Data retention, deletion, and anonymisation

### 11.1 Principles

- Soft delete (§3.5) hides data from ordinary queries. It is **not**
  erasure. Erasure is a separate, explicit process in this section.
- Every retention period in this section is a **design proposal for a
  future decision**, not a legal conclusion. The product's actual
  retention periods must be set with legal advice and recorded in
  `PRD.md` / `SECURITY.md` (see OQ-19). No period stated here has been
  approved.
- Deletion jobs must be idempotent, logged (to `audit_logs` where they
  act on user data), and safe to re-run. A job that deletes the wrong
  rows is worse than a job that deletes nothing.

### 11.2 Retention outline (proposed, not approved)

| Data | Proposed retention | After retention |
|---|---|---|
| Soft-deleted messages | Retained until the conversation is deleted or the account is erased, unless a disappearing-message / retention rule applies (see OQ-5) | Hard delete of the row + its delivery/reaction/edit rows (via FK cascade where specified) + S3 object removal for owned attachments |
| Soft-deleted users (`deleted_at` set, status `pending_deletion`) | A grace window (length to be decided — OQ-19) during which the user may restore the account | Anonymisation / hard delete per §11.4 |
| Expired sessions / refresh tokens | Expiry + a short grace period (e.g. 30 days, to be decided) | Hard delete by sweeper |
| Expired / revoked group invites | Expiry/revocation + a short grace period | Hard delete by sweeper |
| One-time prekeys | Until consumed or superseded | Hard delete on consumption (§9.53); superseded signed prekeys hard-deleted after their rotation window |
| Notifications (read/archived) | A bounded window (e.g. 90 days, to be decided) | Hard delete by sweeper |
| Calls (historical) | Retained as history; no v0.1 deletion rule | Review in a future phase |
| Agent runs / run steps | Retained as history; no v0.1 deletion rule | Review in a future phase |
| `usage_records` | Retained for billing reconciliation; partitions older than the billing-retention window are archived, not silently dropped | Archive to cold storage, then drop the partition (operator action, audited) |
| `audit_logs` | Retained per the audit-retention decision (to be decided — OQ-19); never deleted in place before that decision | Archive to cold storage, then drop the partition (operator action, audited) |
| Invoices / payments | Financial records — retained per the applicable financial-record retention rules (jurisdiction-dependent, to be decided) | Never hard-deleted in the ordinary course of business; anonymisation, if any, is a legal decision, not a schema default |

### 11.3 Backup and restore — outline (see also §12.3)

- Backups are a platform concern (see `ARCHITECTURE.md`), not a schema
  concern. This document records only the schema-level requirements a
  backup/restore plan must satisfy:
  1. A restore must restore **referential integrity**: restore the whole
     database (or a consistent snapshot), not individual tables.
  2. Partitioned tables (§10) must be restored with their partitions.
  3. A restore must not resurrect hard-deleted data that was deleted
     for a legal reason (erasure). The restore point must be chosen
     with the erasure request in mind — restoring a backup taken before
     an erasure, after the erasure, would reintroduce the erased data.
     The procedure for this is an operational decision (see OQ-19).
  4. `audit_logs` partitions that were archived to cold storage are
     part of the audit trail and must be restorable on the same terms
     as the live partitions.

### 11.4 Account deletion / GDPR-style erasure

Account deletion proceeds in stages. The stages below are a design
specification; the exact grace periods and the legal basis are
Open Questions (OQ-19) and must be recorded in `PRD.md` / `SECURITY.md`
before implementation.

1. **Request.** The user requests deletion (or an admin deletes the
   account). `users.status` → `'pending_deletion'`, `users.deleted_at`
   is set, sessions and refresh tokens are revoked, push tokens are
   revoked, devices are soft-deleted. The user cannot sign in.
   An `audit_logs` row records the request.
2. **Grace window.** During the window the user may cancel the deletion
   (status returns to `'active'`, `deleted_at` cleared). No data is
   hard-deleted during the window.
3. **Erasure.** After the window, the account is erased:
   - **Anonymise, do not just delete, where history must survive.**
     Messages the user sent in group conversations remain (other
     participants' history), but `messages.sender_id` is set to `NULL`
     (the FK is `ON DELETE SET NULL` — §9.9) and any identifying
     content the user can still control is removed. The same applies
     to `ai_messages`, `channel_posts`, and `agent_runs` where the user
     is the actor.
   - **Hard-delete** the user's own data: `user_profiles`, `devices`,
     `sessions`, `refresh_tokens`, `two_factor`, `push_tokens`,
     `contacts`, `blocks` (rows where the user is either side, where
     the other side's privacy allows), `agent_memories`,
     `notifications` (as recipient), and the user's E2EE key material
     (`identity_keys`, `signed_prekeys`, `one_time_prekeys`,
     `sender_keys` where the user is the sender).
   - **Anonymise `audit_logs`.** Audit rows survive erasure (they are
     the audit trail), but `audit_logs.actor_user_id` is set to `NULL`
     and any identifying values inside `audit_logs.details` are removed
     or replaced with a tombstone marker (e.g. `"[erased user]"`).
     The FK on `actor_user_id` is `ON DELETE SET NULL` (§9.45) so that
     this happens automatically if the user row is hard-deleted — but
     the `details` anonymisation is an application step and must not
     be forgotten. An audit row must never contain an email, a phone
     number, or a username after erasure.
   - **Financial records are the exception.** `subscriptions`,
     `invoices`, and `payments` are retained per §11.2 (financial-record
     retention). The `user_id` on those rows is replaced with a
     tombstone reference where the retention rule allows it, or the
     rows are retained as-is where the law requires it. Which of the
     two applies is a legal decision (OQ-19), not a schema default.
   - **Media.** S3 objects owned solely by the user are deleted by the
     sweeper after the `media_assets` rows are hard-deleted. Objects
     shared with others (e.g. a group avatar) are not deleted.
4. **Confirmation.** The erasure is recorded in `audit_logs` as a
   system action (`actor_type = 'system'`, `action = 'user.erased'`),
   with the user ID replaced by a tombstone in `details` after the
   fact (the audit row itself must not become a copy of the erased data).

What erasure does **not** do: it does not rewrite other users' message
history to remove the fact that a conversation happened, it does not
delete a group's history because one member left, and it does not
delete `audit_logs` rows.

## 12. Migrations, seeding, and backup/restore

### 12.1 Migration strategy (Prisma 6)

- **Tool.** Prisma 6 migrations (`prisma migrate`). The migration
  directory is the source of truth for the deployed schema; this
  document is the human-readable specification that the migrations
  must implement. If a migration and this document disagree, the
  disagreement is a defect: fix the migration or fix this document
  and record the change.
- **Append-only.** Migrations are never edited after they have been
  applied to any shared environment (dev shared DB, staging, production).
  A mistake is fixed by a new migration.
- **Expand / contract.** Destructive changes go in two steps:
  1. *Expand:* add the new column/table/index, start dual-writing
     (write both old and new), backfill existing rows.
  2. *Contract (a later release):* stop writing the old shape, remove
     the old column/table/index.
  Renames are done as add-new + backfill + remove-old, not as a
  `RENAME` that breaks running code.
- **Raw SQL inside Prisma migrations is allowed** where Prisma cannot
  express the change: native partitioning (§10), partial unique indexes,
  `citext` / extension setup, GIN indexes on `tsvector`, and
  `CHECK` constraints that Prisma's schema language does not model.
  Such SQL lives inside a Prisma migration file (so it is versioned
  and applied in order), not as an out-of-band script.
- **Backfills.** A migration that adds a `NOT NULL` column to a table
  with existing rows must either supply a `DEFAULT` or backfill in the
  same migration (or in a follow-up data migration). Backfills on
  `messages` or other large tables must be batched and must not lock
  the table for the whole backfill.
- **Enum changes.** Adding a value: `ALTER TYPE … ADD VALUE` in a
  migration (note: in PostgreSQL, `ADD VALUE` cannot run inside a
  transaction block with other statements in older versions — the
  migration must account for this). Removing/renaming a value: do not
  do it in place; deprecate and stop writing the value (§3.4).
- **Pre-production note.** In Phase 1 there is no deployed database and
  no migration has been applied. The first migration generated from
  this specification will be the baseline (`0001_init` or equivalent);
  its content has not been written or verified as part of this document.

### 12.2 Seeding (development only)

- Seed data is **development-only**. It must never contain real user
  data, real email addresses of real people, real credentials, or real
  payment data.
- The seed (to be written in a future phase — it does not exist in
  Phase 1) should create:
  - the five plans (`free`, `plus`, `pro`, `business`, `enterprise`)
    with their `plan_features` / `quotas` rows (values from `PRD.md`,
    not invented here);
  - a small set of admin roles (`super_admin`, `moderator`, `support`);
  - a small set of AI providers/models for local development (pointing
    at test endpoints, with `credential_ref` unset or pointing at a
    dev-only secret);
  - a handful of test users / groups / conversations, clearly marked
    as fixtures (e.g. emails in `example.com` / `example.test`).
- Seeds must be idempotent (safe to re-run) and must be runnable with
  `prisma db seed` or the project's documented equivalent.
- **No seed may be run against a production database.** The seed script
  must refuse to run when the environment is production (or must not
  be deployed to production at all).

### 12.3 Backup / restore outline

This is an outline only. The backup schedule, tooling (e.g. `pg_dump` /
PITR / managed-service backups), retention, and restore runbook are
platform decisions in `ARCHITECTURE.md`, not schema decisions.

1. **What is backed up:** the whole PostgreSQL database (all tables,
   including partitioned tables and their partitions), plus the
   migration history table (`_prisma_migrations`), so a restore can
   prove which migrations were applied.
2. **What is not backed up in PostgreSQL:** S3 objects (backed up /
   versioned by the object-storage policy), Redis (rebuildable from
   PostgreSQL — §2), and secrets (in the secret manager — `SECURITY.md`).
   A PostgreSQL backup that contains a secret (e.g. a TOTP secret
   ciphertext, a token hash) is handled with the same care as the live
   database: access-controlled, encrypted at rest, and never shared.
3. **Restore test:** restores must be tested on a schedule (the schedule
   is an operational decision). An untested backup is not a backup.
4. **Point-in-time recovery (PITR):** if the platform offers PITR, the
   restore point must be chosen with §11.3 point 3 in mind (do not
   resurrect erased data).
5. **Migration-history consistency:** after a restore, the applied
   migrations must match the application's Prisma schema. A mismatch
   is a deployment blocker, not a warning to ignore.

## 13. Example queries (read-only)

All queries below are **read-only examples** (`SELECT` only). They
illustrate the intended access patterns and the indexes that serve
them (§10.2). They have not been run against a database (no database
exists in Phase 1) and their performance has not been measured.
Parameter placeholders use `$1`, `$2`, … (PostgreSQL style). Replace
them with the application's parameter binding.

### 13.1 Conversation timeline (keyset pagination)

The most important query in the system. Keyset pagination on
`(created_at, id)` — never `OFFSET`. `$1` = conversation ID,
`$2` = page size, `$3`/`$4` = the last seen `(created_at, id)` on
subsequent pages (omit the second predicate on the first page).

```sql
-- Timeline for one conversation, newest first.
-- Index: idx_messages_conversation_timeline
--   (conversation_id, created_at DESC, id DESC)
SELECT id, conversation_id, sender_id, type, body, body_ciphertext,
       reply_to_message_id, is_edited, edited_at, metadata, created_at
  FROM messages
 WHERE conversation_id = $1
   AND deleted_at IS NULL
   AND (created_at, id) < ($3, $4)   -- keyset cursor; omit on first page
 ORDER BY created_at DESC, id DESC
 LIMIT $2;
```

Notes: `body_ciphertext` is returned as bytes for the client to decrypt;
the server does not interpret it. For a non-E2EE conversation the
client reads `body` instead. The application must enforce that the
requesting user is a participant of `$1` before running this query.

### 13.2 Unread count (last-read-pointer method)

Per-conversation unread count for one user, using the participant's
`last_read_message_id`. `$1` = user ID. This is the method used in
the example; whether it is the final authoritative method is
Open Question OQ-17 (the `message_deliveries` alternative is also
specified in §9.10 / §10.2).

```sql
-- Unread counts per conversation for one user.
SELECT p.conversation_id,
       COUNT(m.id) AS unread_count
  FROM conversation_participants p
  JOIN conversations c
    ON c.id = p.conversation_id
  JOIN messages m
    ON m.conversation_id = p.conversation_id
   AND m.deleted_at IS NULL
   AND m.sender_id IS DISTINCT FROM p.user_id
  LEFT JOIN messages lr
    ON lr.id = p.last_read_message_id
 WHERE p.user_id = $1
   AND p.deleted_at IS NULL
   AND c.deleted_at IS NULL
   AND (p.last_read_message_id IS NULL
        OR (m.created_at, m.id) > (lr.created_at, lr.id))
 GROUP BY p.conversation_id;
```

Notes: when `last_read_message_id IS NULL` the user has read nothing
in that conversation and every message from others counts as unread.
The `sender_id IS DISTINCT FROM` predicate excludes the user's own
messages. A total badge count is `SUM(unread_count)` over this result
in application code (or a wrapping `SELECT SUM(...)`).

### 13.3 Agent run history

Run history for one agent, newest first, with a per-run step count.
`$1` = agent ID, `$2` = page size, `$3` = keyset cursor (`created_at`
of the last row on the previous page — omit on the first page).

```sql
-- Run history for an agent, with step counts.
-- Index: idx_agent_runs_agent_created (agent_id, created_at DESC)
SELECT r.id, r.agent_id, r.triggered_by_id, r.workflow_id,
       r.status, r.total_tokens, r.started_at, r.finished_at,
       r.created_at,
       (SELECT COUNT(*) FROM agent_run_steps s
         WHERE s.agent_run_id = r.id) AS step_count
  FROM agent_runs r
 WHERE r.agent_id = $1
   AND ($3::timestamptz IS NULL OR r.created_at < $3)
 ORDER BY r.created_at DESC
 LIMIT $2;
```

To fetch the steps of one run (in order), use
`idx_run_steps_run_order` (`agent_run_id`, `step_index ASC`):

```sql
SELECT id, step_index, step_type, name, input, output,
       tokens_used, started_at, finished_at
  FROM agent_run_steps
 WHERE agent_run_id = $1
 ORDER BY step_index ASC;
```

### 13.4 Usage per user per month

Total usage per event type for one user in one calendar month.
`$1` = user ID, `$2` = month start (inclusive), `$3` = next month start
(exclusive). This is the billing read path; it reads `usage_records`,
not `ai_messages` directly (§9.43).

```sql
-- Usage per user per month, by event type.
-- Index: idx_usage_user_month (user_id, event_type, recorded_at DESC)
SELECT event_type,
       unit,
       SUM(quantity) AS total_quantity,
       COUNT(*) AS event_count
  FROM usage_records
 WHERE user_id = $1
   AND recorded_at >= $2
   AND recorded_at < $3
 GROUP BY event_type, unit
 ORDER BY event_type;
```

To compare against the user's quota, the application joins this result
(in code) with the effective limit from `quotas` / `plan_features`
(§9.44): the limit lookup is a separate indexed read, not part of
this aggregation, because the limit depends on the user's current plan
and any per-user override.

## 14. Open questions

These are genuine open questions, not placeholders for missing work.
Each one needs a decision recorded here (and, where stated, in
`PRD.md` / `ARCHITECTURE.md` / `SECURITY.md` / `API_SPEC.md`) before
the affected part of the schema is implemented. Do not implement
around an open question by guessing.

| ID | Question | Affects | Notes |
|---|---|---|---|
| OQ-1 | How is "one 1:1 conversation per pair of users" enforced? A partial unique index cannot express "one direct conversation per unordered pair" in PostgreSQL without an additional mechanism (e.g. a canonical ordering of the two user IDs in a separate table, or an application-level lock). Which mechanism? | `conversations`, `conversation_participants` | Until decided, duplicate 1:1 conversations are possible and the application must handle merging/displaying them. |
| OQ-2 | "Delete for me" (per-user message hide) — where is it recorded? Options: a `message_hides` table (`message_id`, `user_id`), or a per-user flag on `message_deliveries`. Which, and does it affect unread counts? | `messages`, `message_deliveries` | v0.1 specifies only "delete for everyone" (§9.9). |
| OQ-3 | Which OAuth / external auth providers are supported, and does `users.auth_provider` need more values (or a separate linked-accounts table for users with several providers)? | `users` | `auth_provider` is a single value in v0.1. A user who signs in with two providers needs a decision. |
| OQ-4 | Is `citext` available in the target PostgreSQL environment, or should `users.email` / `username` be `text` with application-level lower-casing? | `users` | See §9.1 note. Affects the first migration. |
| OQ-5 | Disappearing messages / per-conversation retention: is there a disappearing-message timer, where is it stored (`conversations.metadata` vs a dedicated column), and does it hard-delete messages or only hide them? | `conversations`, `messages` | Also affects §11.2 retention. |
| OQ-6 | Threading and forwarding: are threaded replies (`thread_parent_id`) and forward-source links part of v0.1, or are `thread_parent_id` / a forward-source column deferred? `messages.thread_parent_id` exists in the spec but its behaviour is not defined in `PRD.md` yet. | `messages` | If deferred, the column stays nullable and unused; do not build UI on it. |
| OQ-7 | (Merged into OQ-4 — retained as a pointer so question numbers stay stable.) | — | See OQ-4. |
| OQ-8 | Delivery/read receipts for very large channels: does a broadcast post or a channel message create a `message_deliveries` row per member? If not, what replaces it (reads-only table, no receipts, sampled receipts)? | `message_deliveries`, `channels`, `channel_posts` | The fan-out cost is noted in §9.10. The decision changes the write path for large channels. |
| OQ-9 | Are channel posts E2EE, and can a post carry multiple attachments? v0.1 specifies a single `media_asset_id` on `channel_posts` and plaintext `body`. Both need a product decision. | `channel_posts`, `attachments` | If posts become E2EE, `body` must become ciphertext like `messages.body_ciphertext`. |
| OQ-10 | "At most one default model per provider" (`ai_models.is_default`) — enforce in the database (partial unique index on `(provider_id) WHERE is_default`) or in application code? | `ai_models` | A partial unique index is the safer option and is recommended, but it is not specified as a constraint until decided. |
| OQ-11 | Shared/public agents: who pays for a run of another user's public agent (the owner or the runner), and does a run of a public agent create a `usage_records` row for the runner, the owner, or both? | `agents`, `agent_runs`, `usage_records` | Billing consequence; needs a `PRD.md` decision before public agents are enabled. |
| OQ-12 | Workflows without an agent: what actions can a trigger-only workflow perform, and is the `action` jsonb shape sufficient, or does it need its own table? | `workflows` | `workflows.agent_id` is nullable in v0.1; the non-agent action set is undefined. |
| OQ-13 | "At most one live subscription per user" — is the partial unique index in §9.38 sufficient, or is a serialisable transaction / advisory lock needed on plan change to close the race? | `subscriptions` | The index prevents two *committed* live rows; the race window is in the application. |
| OQ-14 | Which currencies are supported, and is `USD` the correct schema default for `invoices.currency` / `payments.currency`? | `invoices`, `payments` | A product/pricing decision; the schema default is not a product decision. |
| OQ-15 | Usage idempotency: is (`event_type`, `reference_id`, `reference_type`) unique per source event, and should that be a database unique index on `usage_records`? | `usage_records` | v0.1 does not impose the index because one source event may legitimately produce two usage rows (§9.43). Decide the exact rule before enabling billing enforcement. |
| OQ-16 | Does Prisma 6 model native PostgreSQL partitioning cleanly for `messages` / `message_deliveries` / `usage_records` / `audit_logs`, or must partitioning be raw SQL inside a Prisma migration? | §10, §12.1 | Verify against the Prisma 6 version actually used, before writing the partitioning migration. |
| OQ-17 | Unread counts: is the authoritative source `message_deliveries` (exact, expensive fan-out) or the last-read pointer on `conversation_participants` (cheap, approximate)? | `conversation_participants`, `message_deliveries`, §10.2 | The example query in §13.2 uses the pointer method; it is an example, not the decision. |
| OQ-18 | Full-text search language: is `english` the right default for `messages.search_vector`, and how are Arabic and other languages handled (per-message language detection, a separate vector column, or a different search approach)? | `messages`, §10.3 | The product is expected to serve Arabic-speaking users; this needs a decision before search is built. |
| OQ-19 | Retention periods and the legal basis for erasure: what are the actual grace/retention periods in §11.2, which jurisdiction's rules govern financial-record retention, and what is the restore-point rule for backups taken before an erasure? | §11 | Needs legal input. No period in §11.2 is approved until this is answered. |
| OQ-20 | Multi-tenancy / Enterprise isolation: does an Enterprise customer need row-level isolation beyond `users` / `subscriptions` (e.g. a `tenant_id` / `organisation_id` on conversations, groups, and agents), or is the current single-tenant-per-user model sufficient for v0.1? | All tables (if yes) | If the answer is yes, it is a cross-cutting schema change and must be decided before the baseline migration, not retrofitted. |

## 15. Cross-references and document status

| Document | What it owns | Relationship to this document |
|---|---|---|
| `PRD.md` | Product requirements, plan definitions and quota values, user-facing behaviour (blocking, discovery, disappearing messages, currencies, retention periods) | This schema implements the data the PRD requires. Where the PRD and this schema disagree on a field or a rule, the disagreement is a defect to be resolved — neither document silently overrides the other. |
| `ARCHITECTURE.md` | Services, Redis usage, LiveKit, S3, background jobs, backup tooling | Owns the runtime topology this schema runs in. The partitioning, backup, and scheduler notes in §10–§12 are outlines; the runbooks live there. |
| `API_SPEC.md` | Endpoints, request/response shapes, `jsonb` shapes, permission strings, audit action names | Every `jsonb` column in §9 whose shape is "application-defined" must have its shape documented there before it is written. Every `audit_logs.action` value in use must be listed there. |
| `SECURITY.md` | Authentication, password hashing, TOTP secret encryption, token hashing/rotation, E2EE protocol, secret management, authorisation (admin roles/permissions) | Owns every cryptographic and secret-handling decision this schema refers to. In particular: `users.password_hash`, `two_factor.secret_encrypted`, `refresh_tokens.token_hash`, `ai_providers.credential_ref`, and all of §8. |

**Document status — restated.** This is v0.1, Phase 1, dated 2026-12-01.
It is a specification. No database has been created from it, no
migration has been generated or applied from it, no seed has been
written from it, and no query in §13 has been run or measured. All
runtime features described here are **Not implemented** in Phase 1.
The next step for this document is review against `PRD.md`,
`ARCHITECTURE.md`, `API_SPEC.md`, and `SECURITY.md` (once those exist
in their v0.1 forms), resolution of the open questions in §14 that
block the baseline migration, and only then generation of the first
Prisma migration.

---

*End of `DATABASE_SCHEMA.md` — v0.1, Phase 1, 2026-12-01.*
