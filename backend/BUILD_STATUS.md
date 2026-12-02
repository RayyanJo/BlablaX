# BlablaX Backend — Build Status (Phase 1 skeleton)

Date: 2026-12-01 (UTC) · Node v24.22.1 · npm 10.9.4

## Phase 9–10 — Security & Realtime: WS tests, hardening, 2FA, E2EE scaffolding, calls, push, observability (2026-12-01, this update)

### 0. Verification (exact, this run)
- `npm test` — **PASSED: 25 suites passed, 2 skipped, 138 tests passed, 6 skipped, 0 failures** (was 17 passed / 77 passed before this wave; +8 suites, +61 tests). The 2 skipped suites / 6 skipped tests are the pre-existing live-DB/Redis integration suites, unchanged.
- `npm run build` — **SUCCEEDED** (exit 0).
- Boot smoke test (`node dist/main`, then killed): `GET /api/v1/health` → 200 (`db: unreachable, redis: not_configured` — no live DB/Redis on this VM, unchanged); `GET /api/v1/health/live` → 200; `GET /api/v1/health/ready` → 200 `ready`; `GET /api/v1/admin/metrics` without a token → 401; `POST /api/v1/auth/register` → 200 with user + tokens.
- `node scripts/verify-libsignal.mjs` — **PASSED** (see §3): libsignal loads, 32-byte private / 33-byte public key, `PublicKey.deserialize` round-trip OK.
- `npm audit` (both `--omit=dev` and full) — **BLOCKED, not run**: the registry proxy denies the audit endpoint (`403 Forbidden - POST https://registry.npmjs.org/-/npm/v1/security/audits/quick - policy_denied`, policy `zz_managed_internal_spaces_package_registries`). Installs work; the audit endpoint does not. No vulnerability counts are available from this VM, and none are claimed. Retry on a host whose registry policy permits audits.
- No live Postgres/Redis/Docker/S3/LiveKit/FCM/APNs/AI provider on this VM (unchanged). No live provider calls, no keys, no hardcoded secrets.

### 1. What was implemented (genuinely works, with test evidence)

**WebSocket gateway tests (2 suites, 16 tests):** `src/realtime/realtime.gateway.spec.ts` (class + stores, fake sockets: no/bad token → disconnect, valid token → presence + one-time offline-queue drain, room join, typing broadcast, last-socket disconnect, store-failure tolerance) and `src/realtime/realtime.gateway.e2e.spec.ts` (real app on an ephemeral port + real `socket.io-client`: handshake rejection, room join + typing over the wire, offline queue delivered on reconnect exactly once). **Real bug found and fixed by the e2e test:** the gateway previously only disconnected unauthenticated sockets *after* they connected (client briefly saw `connect`). It now verifies the JWT in a Socket.IO handshake middleware (`afterInit` → `server.use(...)`), so bad handshakes get `connect_error` and never connect; `handleConnection` re-verifies as defence-in-depth. WS CORS changed from `origin: true` (any origin) to the `CORS_ORIGINS` allow-list.

**Security hardening:** `src/config/app-setup.ts` (new, shared by `main.ts` and the security spec so prod == tested): `x-powered-by` disabled, helmet headers, CORS allow-list from `CORS_ORIGINS`, JSON/URL-encoded body limits (1 MB), global ValidationPipe (unchanged, now verified by test), global exception filter, LoggingInterceptor + metrics, global rate-limit backstop (600 req/min/IP). `src/common/security/rate-limit.guard.ts`: in-memory sliding-window guards — global (600/min/IP), `AuthRateLimitGuard` (30/min per IP+account, on `AuthController`), `AiRateLimitGuard` (60/min per user, on `AiController`). `src/common/security/security-audit.service.ts`: auth failures (wrong password, unknown account, bad TOTP/recovery code) recorded as metadata-only entries (never a password/code) and merged into `GET /admin/audit-log` as `source: 'security'`. `AllExceptionsFilter` now maps body-parser errors properly — this fixed a real bug the tests caught (oversized body returned 500; now 413, malformed JSON now 400). `src/common/security/security.spec.ts` (9 tests): helmet headers present, `x-powered-by` absent, CORS allow/deny, ValidationPipe 400s, 413 over 1 MB, health split, audit-log entry for a failed login, guard unit tests (429 + `Retry-After`, per-account buckets, non-HTTP contexts exempt).

**2FA — implemented (no longer a stub):** `src/auth/two-factor.service.ts` using `otplib` v13 (functional API: `generateSecret` / `generateURI` / `verify` with `epochTolerance: 30` = the ±1 step window; RFC 6238, 6 digits, 30 s step): setup returns secret + `otpauth://` URI + 10 recovery codes (shown once), confirm-with-code enables, verify, disable-with-step-up-code, 5 failures → 15-min lockout with a generic error message. Recovery codes are bcrypt-hashed (single-use); TOTP secrets are AES-256-GCM-encrypted at rest with `TWO_FACTOR_ENCRYPTION_KEY` (64 hex chars from env) or an ephemeral per-process key when unset (logged warning — secrets then unrecoverable after restart). `AuthService.login` on a 2FA account returns **401 `TWO_FACTOR_REQUIRED` with no tokens** (API_SPEC §8.5); `POST /auth/2fa/verify` completes the login with a TOTP code or a recovery code; `POST /auth/2fa/setup|confirm|disable`, `GET /auth/2fa/status` added. `src/auth/two-factor.spec.ts` (9 tests) + updated `auth.service.spec.ts` stub test. **Two real bugs found by these tests:** recovery codes were hashed with the dash but verified without it (fixed: hash the normalised form), and `otplib` v13 is ESM-only — Jest needed `transformIgnorePatterns` for `@scure|@otplib|@noble` in `package.json` (documented there). Storage honesty: 2FA state is in-memory only (no `user_two_factor` table yet; proposed DDL is in the service file header) and there is no KMS on this VM — the env key is the stand-in, not a KMS.

**Observability:** `src/common/observability/` — `MetricsService` (in-process counters: requests by status, errors, messages sent, AI calls, uptime) + `GET /admin/metrics` (admin-only; there is deliberately no unauthenticated `/metrics`). Wired: `LoggingInterceptor` counts requests/errors, `MessagesService.send` counts messages, `UsageService.recordUsage` counts AI calls (all best-effort, never fail the request). `GET /health/live` (process up, no dependency checks) and `GET /health/ready` (200 `ready` in in-memory mode; 503 `not_ready` when a *configured* dependency is unreachable) added to `HealthController`. `src/common/observability/metrics.spec.ts` (4 tests: counter unit + HTTP guard + messagesSent growth). `backend/BACKUP_RECOVERY.md` (new): pg_dump/pg_restore + WAL, Redis AOF/RDB, S3/MinIO versioning/replication, restore procedure, RPO/RTO as **targets not guarantees** (never rehearsed on this VM), and what is still missing (no scheduled job, no monitoring, no off-site copy).

### 2. What is design-only / interface-only (NOT working — read before claiming otherwise)

**E2EE (design + key-distribution scaffolding only; messages are NOT end-to-end encrypted):** `src/e2ee/` — `E2eeService` + `InMemoryE2eeKeyBundleStore` + `E2eeController` (`POST/GET /e2ee/keys`, JWT-authenticated) + `E2EE_DESIGN.md`. The server stores and distributes **only public key material** (identity key, signed prekey + signature, one-time prekeys); one-time prekeys are consumed exactly once. Validation is **shape-only** (33 bytes, `0x05`-prefixed, non-zero; 64-byte signatures) — full point validation happens in libsignal on the client. **libsignal status, exactly:** `@signalapp/libsignal-client` v0.108.7 is installed and verified by `node scripts/verify-libsignal.mjs` (plain Node ESM: loads OK, 32-byte private / 33-byte public, deserialize round-trip OK). It is **NOT imported by the Nest app**: the package is ESM-only and uses `import.meta` in its native loader, which this repo's Jest setup (ts-jest, CommonJS) cannot load — a static import breaks every suite that boots `AppModule` (`SyntaxError: Cannot use 'import.meta' outside a module`). No message encryption, sessions, ratchets, Sender Keys, safety numbers, or key backup exist server-side; no client here performs Signal encryption. `src/e2ee/e2ee.spec.ts` (10 tests) covers store logic + shape validation with shape-valid fixtures.

**Calls / LiveKit (signalling state machine works; media is design-only):** `src/calls/` — `CallsService` + `CallsController` matching API_SPEC §16 (`POST /calls`, `GET /calls/:id`, `GET /calls?conversation_id=`, `POST /calls/:id/join|leave|end`): create (ringing), get, list, leave (last participant ends the call), end; participant-only (non-participants get 404). `src/calls/calls.spec.ts` (7 tests). **Join is the honest boundary:** `LiveKitTokenIssuer` has only an `UnconfiguredLiveKitTokenIssuer` implementation — `POST /calls/:id/join` returns **503 `LIVEKIT_NOT_CONFIGURED`** and does not mark the caller joined. `livekit-server-sdk` is deliberately NOT installed (no LiveKit server or credentials on this VM to verify it against); the SDK implementation is the documented next step in `calls.service.ts`. Joining an ended call is 409. Call state is in-memory only (no `calls` table yet).

**Push notifications (in-app list/preferences work; delivery is interface-only):** `src/notifications/` — list, mark-read, device registration (upsert; only a SHA-256 hash of the token is stored, the token is never echoed or logged), preferences get/update, all per API_SPEC §17. `src/notifications/notifications.spec.ts` (6 tests). **Send is blocked:** `PushProvider` has only unconfigured FCM/APNs implementations — `POST /notifications/send-test` returns **503 `PUSH_NOT_CONFIGURED`**. No `firebase-admin` / APNs SDK is installed (no credentials on this VM); no fake send is ever claimed. Notification state is in-memory only.

### 3. Files created / changed (this wave)
- New: `src/realtime/realtime.gateway.spec.ts`, `src/realtime/realtime.gateway.e2e.spec.ts`, `src/auth/two-factor.service.ts`, `src/auth/two-factor.spec.ts`, `src/common/security/{security-audit.service,rate-limit.guard,security.module,security.spec}.ts`, `src/common/observability/{metrics.service,metrics.controller,observability.module,metrics.spec}.ts`, `src/config/app-setup.ts`, `src/e2ee/{key-bundle.store,e2ee.service,e2ee.controller,e2ee.module,e2ee.spec,E2EE_DESIGN.md}.ts`, `src/calls/{calls.service,calls.controller,calls.module,calls.spec}.ts`, `src/notifications/{notifications.service,notifications.controller,notifications.module,notifications.spec}.ts`, `scripts/verify-libsignal.mjs`, `backend/BACKUP_RECOVERY.md`.
- Changed: `src/main.ts` (uses `applyAppSetup`, adds LiveKit/push/2FA boot warnings), `src/app.module.ts` (new modules), `src/config/configuration.ts` (livekit/push/twoFactorEncryptionKey, all empty by default), `src/auth/{auth.service,auth.controller,auth.module,dto}.ts` (2FA wiring, login gating, audit, rate-limit guard), `src/auth/auth.service.spec.ts` (stub test replaced), `src/ai/ai.controller.ts` (AiRateLimitGuard), `src/ai/ai.module.ts` + `src/ai/usage.service.ts` (metrics), `src/messages/{messages.service,messages.module}.ts` (metrics), `src/common/interceptors/logging.interceptor.ts` (metrics + error counting), `src/common/filters/http-exception.filter.ts` (413/400 body-parser mapping), `src/admin/{admin.controller,admin.module}.ts` (security audit merged into audit-log), `src/health/health.controller.ts` (live/ready), `src/realtime/realtime.gateway.ts` (handshake middleware, CORS allow-list), `package.json` + `package-lock.json` (new deps below).
- New dependencies: `otplib@13.6.0`, `@signalapp/libsignal-client@0.108.7`, dev `socket.io-client@4.8.1` (WS e2e test). No other dependency changes.

### 4. Remaining gaps (honest)
- `npm audit` is blocked by the registry proxy on this VM (see §0) — dependency vulnerabilities are **unknown**, not zero.
- 2FA, E2EE key bundles, call state, notification state, security audit entries: all in-memory only; their Postgres tables do not exist yet (DDL proposed in `two-factor.service.ts` header / `MIGRATION_NOTE_002.md` / `E2EE_DESIGN.md`). Data is lost on restart; the audit log is not a durable compliance record.
- No KMS: the TOTP encryption key is an env var, not a KMS key (SECURITY.md §7.4).
- E2EE: no client-side libsignal integration exists; nothing is end-to-end encrypted, and the UI must never claim otherwise (SECURITY.md §8.9).
- LiveKit: no SDK, no server, no credentials — no call can carry media.
- Push: no FCM/APNs SDK or credentials — no push can be delivered.
- Metrics are in-process counters (no Prometheus exposition, no persistence); rate limiting is per-process in-memory (not Redis-backed, so not consistent across instances).
- Pre-existing gaps unchanged: no live Postgres/Redis/Docker on this VM (Pg/Redis paths still untested live), RAG design-only, WebSocket presence leak on crash, no billing, no clients.

## Phase 5–8 — AI auth, communities, search/receipts, media complete, admin, plans/quota, agent API (2026-12-01, this update)

### 0. Verification (exact, this run)
- `npm test` — **PASSED: 17 suites passed, 2 skipped, 77 tests passed, 6 skipped, 0 failures** (was 9 passed / 48 passed before this wave; +8 suites, +29 tests). The 2 skipped suites / 6 skipped tests are the pre-existing live-DB/Redis integration suites, unchanged.
- `npm run build` — **SUCCEEDED** (exit 0).
- No live Postgres/Redis/Docker/S3/AI provider on this VM (unchanged from Phase 3–4): all new Pg code paths are implemented but untested against a live database here; all provider calls fail honestly without keys.

### 1. What was implemented
**AI auth (replaces the placeholder):** `src/ai/auth-placeholder.guard.ts` deleted. New `src/ai/ai-auth.guard.ts` composes the real `JwtAuthGuard` (verifies the JWT; 401 when missing/invalid) and loads the caller's plan per request from the users repository via `PlanService` (JWT carries `{sub, email, role}` — no `id`, no `plan`), attaching `req.user = { id: sub, email, role, plan }`. `GET /ai/usage` now returns `UsageService.getUsageSummary` (userId, plan, days, totals). Quota errors now map to **429** (was 402) with the gateway's clear reason; `ProviderKeyMissingError` is surfaced as 502 with its (secret-free) message instead of the generic "AI gateway error."

**Subscriptions/quota:** `src/subscriptions/plans.ts` defines Free/Plus/Pro/Business/Enterprise as quota dimensions only (daily/monthly/per-request token limits) — **no prices anywhere**; unknown plan names resolve to `free` (fail-closed). `PlanService` resolves a user's stored plan; `users.plan` added to `UserRecord` + `users` table in `001_init.sql` (fresh-DB only) + `UserRepository.setPlan` (Pg + in-memory). `DEFAULT_QUOTA_POLICIES` in `usage.service.ts` now derives from `PLANS` (single source of truth). The gateway already enforced `ctx.plan`; the guard now supplies the real plan, so quota is enforced against the user's actual plan.

**Communities/channels:** new `src/communities/` module (registered in `AppModule`): community create/list, member add (owner/admin only), channel create/list inside a community, channel membership/roles (reusing conversation participants), posting to a channel reusing `MessagesService`. A channel is backed by a real `channel`-type conversation, so messages, search, receipts and the offline queue work unchanged. Joining a community adds the user to its existing channel conversations. Community/channel metadata is **in-memory only** (labelled store) — no tables in 001; DDL proposed in `migrations/MIGRATION_NOTE_002.md`.

**Message search + read receipts:** `MessageRepository.search(query, conversationIds, limit)` — Pg uses parameterised `content ILIKE '%q%'` scoped by `conversation_id = ANY(...)`; in-memory uses a case-insensitive substring filter (labelled in `repositories.ts`). `MessagesService.search` resolves the caller's conversation ids first, so a user can never search conversations they are not in. `GET /messages/search?q=...`. Receipts: new `src/messages/delivery.store.ts` (`message_deliveries` concept: sent → delivered → read per participant, in-memory store — **no table in 001**, DDL in `MIGRATION_NOTE_002.md`); `send` records `sent` rows for other participants, `markRead`/`markDelivered` advance them, `GET /conversations/:id/messages/:messageId/receipts` returns deliveries + the durable `readBy` list (participant-only, 403 otherwise).

**Media upload-complete:** `POST /media/:id/complete` → `MediaService.completeUpload` (404 unknown, 403 other owner, 400 failed/deleted, idempotent when already `ready`). `POST /media/presign` now returns the asset **id** as `mediaId` (was the S3 key — the key is now returned separately as `s3Key`) so the client can call complete. Flow documented in `backend/README.md` ("Media upload flow"). No fake signed URLs when S3 is unconfigured (unchanged).

**Admin dashboard backend:** `GET /admin/users?q=` (search by email/displayName — Pg ILIKE, in-memory filter), `POST /admin/users/:id/plan`, `POST /admin/reports/:id/resolve` (reviewed/actioned), `GET /admin/health` (live `SELECT 1` / `PING`, same honesty rules as `/health`), `GET /admin/audit-log` (merged admin-action + agent-runtime entries, labelled in-memory). All mutating admin actions append to the new `AdminAuditService` (in-memory, metadata only). Existing routes (ban/unban, reports, AI usage totals, stats) unchanged. All routes remain `JwtAuthGuard + RolesGuard (admin/moderator)`; RBAC is now tested (non-admin → 403).

**Agent CRUD API:** `src/ai/agents/agents.controller.ts` — create/list/get/update/enable/disable/delete (owner-scoped, other users get 404), `POST /agents/:id/run` (single-step: scope/E2EE checks → one gateway chat → at most one tool call), `POST /agents/:id/approvals/:approvalId/approve|deny`, `GET /agents/:id/audit`. New `AgentRuntimeService.runAgent` (gateway injected optionally; without a gateway it fails with a clear reason, never a fake reply). Approval flow is the pre-existing single-use 15-min design; unwired tools refuse clearly (`executeTool` stub unchanged — no fake results).

**RAG — design only:** `src/ai/RAG_DESIGN.md` states RAG needs an embeddings provider + pgvector and that no RAG code exists. `docs/AI_GATEWAY.md` already had a RAG §9, so `docs/` was **not** edited.

**Schema/migration notes:** `users.plan` column added to `001_init.sql` (fresh DBs only; already-provisioned DBs need it added manually). `migrations/MIGRATION_NOTE_002.md` proposes DDL for `communities`, `community_members`, `channels`, `message_deliveries`, `audit_logs` and states explicitly it is NOT applied by `npm run migrate`.

### 2. Tests added (29 new tests, 8 new suites)
- `src/ai/ai.controller.spec.ts` — no token → 401; valid AuthService JWT → 200 on `/ai/models`; `/ai/usage` returns real totals + plan; exhausted free quota → 429; same usage on Plus → not quota-blocked (502, no key).
- `src/ai/quota-enforcement.spec.ts` — five plans, no prices, unknown → free; `PlanService` loads stored plan; gateway throws `QuotaExceededError` for exhausted free plan, `ProviderKeyMissingError` for enterprise.
- `src/communities/communities.spec.ts` — service + HTTP: community/channel lifecycle, member rules, channel posting, non-member 403s.
- `src/messages/messages-search-receipts.spec.ts` — search scoping (u2 sees only conv A, u3 only conv B, u9 nothing), sent → delivered → read, receipts 403 for non-participants.
- `src/media/media-complete.spec.ts` — complete happy path + idempotency, 404/403/400 cases, presign without S3 → 400 (no fake URL).
- `src/admin/admin-rbac.spec.ts` — 401 unauthenticated, 403 non-admin, admin list/search/ban/unban/plan/resolve/audit-log/health, moderator allowed.
- `src/ai/agents/agent-runtime.spec.ts` — run refusals (disabled/wrong owner/wrong conversation/E2EE/no gateway), stub-gateway run → approval_required → resume refuses clearly (no fake result) → single-use, deny path.
- `src/ai/agents/agents.controller.spec.ts` — HTTP CRUD owner-scoping, disable/run-refused, run-without-keys fails honestly, unknown tool → 400.
- Two bugs were found and fixed by these tests, not by inspection: (a) joining a community did not add the user to existing channel conversations (now it does); (b) `AiController` swallowed the provider-config reason behind "AI gateway error" (now surfaced as 502 for `ProviderKeyMissingError`).

### 3. Remaining gaps (honest)
- No live Postgres/Redis/Docker on this VM: Pg `search`/`setPlan`/`resolveReport`, the `users.plan` column, and `npm run migrate` against a real DB are implemented but **untested against a live database** here. Run on a machine with Postgres (or `docker compose up`).
- `message_deliveries`, `communities`/`channels`, and `audit_logs` have no tables yet — in-memory stores only (see `MIGRATION_NOTE_002.md`). Data is lost on restart; the audit log is not a durable compliance record.
- Agent runs are single-step (one model call, at most one tool call per run); multi-step tool loops, real tool executors (web search, calendar, messaging), and agent-to-agent delivery are still unimplemented — tools refuse clearly rather than faking results.
- Message search is substring ILIKE, not ranked FTS (no trigram/FTS index); a query containing `%`/`_` acts as a LIKE wildcard.
- RAG is design-only: no embeddings provider, no pgvector, no ingestion/retrieval code.
- WebSocket gateway still has no automated test; 2FA still a stub; no E2EE, push, WebRTC, billing, or clients.

## Phase 3–4 — Persistence: Postgres repositories + Redis presence/queue (2026-12-01, this update)

### 1. DB/Redis availability on this VM (exact, verified)

- **Postgres: NOT installed, NOT running, NOT reachable.** `which psql postgres`
  found nothing; `pg_isready` is not installed; no `DATABASE_URL` in env.
- **Redis: NOT installed, NOT running, NOT reachable.** `which redis-server`
  found nothing; no `REDIS_URL` in env.
- **Docker: NOT installed** (`which docker` found nothing), so the compose
  stack (postgres:16, redis:7, minio) could not be run either.
- **Install attempt: BLOCKED, not completed.** One bounded attempt was made
  (`apt-get update` on Ubuntu 24.04, as root — it exited 0). The follow-up
  install step required a user approval that **timed out unanswered**, so
  per instructions the unapproved part was NOT performed and NOT retried.
  `apt-get install postgresql redis-server` was never run. If a live
  Postgres/Redis is wanted on this VM, that approval still needs a decision
  from the user/parent agent — it was not re-attempted here.
- Consequence: everything below was implemented and unit-tested, but the
  Postgres and Redis paths were **never exercised against a live server on
  this VM**. The integration suites that cover them skip cleanly (see §4).
  Nothing in this phase claims a live DB/Redis connection.

### 2. What was implemented

**Repository layer (`src/database/`, new) — one interface, two implementations each:**
- `repositories.ts` — interfaces + DI tokens: `USER_REPOSITORY`,
  `CONVERSATION_REPOSITORY`, `MESSAGE_REPOSITORY`, `SESSION_REPOSITORY`,
  `MEDIA_REPOSITORY` (plus `PRESENCE_STORE` / `OFFLINE_QUEUE_STORE` tokens).
- `pg-repositories.ts` — real Postgres implementations against
  `migrations/001_init.sql` (parameterised SQL throughout; `PgUsageStore`
  for `ai_usage`). Constructing one opens no connection; an unreachable DB
  throws a real driver error (unit-tested — no fabricated data).
- `in-memory-repositories.ts` — the previous Map-based stores, moved out of
  the services unchanged in behaviour, clearly labelled as the fallback.
- `redis-client.ts` / `presence-store.ts` / `offline-queue-store.ts` —
  ioredis client (lazy, fail-fast: `retryStrategy: () => null`,
  `maxRetriesPerRequest: 1`, 2 s connect timeout) plus `RedisPresenceStore`
  (one hash `blablax:presence:sockets`, HINCRBY socket counts — atomic across
  instances) and `RedisOfflineQueueStore` (one list per recipient
  `blablax:offline-queue:<userId>`, LPUSH/RPOP = FIFO, drain pops atomically
  one at a time so a message is never lost between read and delete).
  In-memory counterparts (`InMemoryPresenceStore`,
  `InMemoryOfflineQueueStore`) are the labelled fallbacks.
- `database.module.ts` — selection happens once at boot from env:
  `DATABASE_URL` set → Pg repositories; unset → in-memory.
  `REDIS_URL` set → Redis stores; unset → in-memory. Pool is lazy
  (`connectionTimeoutMillis: 5000`, `max: 10`); `onModuleDestroy` closes
  the pool and disconnects the Redis client.

**Services now delegate (business rules + exceptions stay in the service):**
- `UsersService`, `ConversationsService`, `MessagesService` (messages +
  offline queue), `AuthService` (refresh sessions via `SessionRepository`),
  `MediaService` (records `media_assets` metadata, status `uploading`, on
  every successful presign — a metadata-write failure fails the presign
  rather than handing out an untracked upload URL). All service methods
  that touch a repository are now `async`; controllers, the admin
  controller and the realtime gateway were updated to `await` them.
- `RealtimeGateway` — presence via the injected `PresenceStore`; offline
  queue drained via `MessagesService` on connect (unchanged behaviour in
  the fallback, Redis-backed when configured). Presence failures are
  logged, never faked; the socket still connects/disconnects.
- `AiModule` — `UsageService` now uses `PgUsageStore` when `DATABASE_URL`
  is set, `InMemoryUsageStore` otherwise. **No adapter behaviour changed.**
- `HealthController` — `db: "ok"` ONLY when a real `SELECT 1` succeeds
  (no `DATABASE_URL` → `"unreachable"`, no query attempted); new `redis`
  field: `"ok"` only on a real `PONG`, `"not_configured"` when `REDIS_URL`
  is unset, `"unreachable"` when Redis does not answer.
- `main.ts` — loud boot warnings when `DATABASE_URL` / `REDIS_URL` are
  unset (in-memory = data lost on restart), info lines when they are set.
- `config/configuration.ts` — `redisUrl` default changed from
  `redis://localhost:6379` to `''`: the old default made "Redis configured"
  indistinguishable from "not configured" and could have claimed Redis
  where there was none. Nothing read `redisUrl` before this phase.
- `tsconfig.json` — `scripts/` excluded from the app build (see §5).

**Migrations (`migrations/001_init.sql` + `scripts/migrate.ts` + `npm run migrate`):**
- `npm run migrate` (`ts-node --transpile-only scripts/migrate.ts`) applies
  001 via `pg` when `DATABASE_URL` is set and prints the resulting tables;
  it exits 1 with a clear message when `DATABASE_URL` is unset (verified)
  or Postgres is unreachable (verified against `127.0.0.1:1`:
  `ERROR: migration failed: connect ECONNREFUSED 127.0.0.1:1`).
- 001 fixes/additions in this phase: `CREATE EXTENSION IF NOT EXISTS citext`
  (the file already used `CITEXT` for `users.email` but never created the
  extension — the migration would have failed on a fresh Postgres);
  `ai_usage.agent_id` / `conversation_id` / `request_id` nullable columns
  (so `PgUsageStore` is lossless); `media_assets` + `attachments` tables
  with `media_type` / `media_status` enums (idempotent `DO` blocks),
  matching `DATABASE_SCHEMA.md` §9.13/§9.14. `agent_id` deliberately has
  NO foreign key (no agents table in 001; agent ids are not user ids).
- 001 is idempotent for fresh databases only; it is NOT a versioned
  migration for already-provisioned ones — a DB that already had 001
  applied needs the new tables/columns added manually or a re-provision
  (documented in the file header).

### 3. Schema divergence: 001_init.sql vs docs/DATABASE_SCHEMA.md

001 is the **Phase 1 subset**, not the full production schema. What 001
covers matches the schema doc for those tables (users, sessions,
conversations + participants, messages, blocks, reports, ai_usage,
media_assets, attachments). Known divergences (by design, Phase 1 scope):
- **Not in 001 at all:** `devices`, `refresh_tokens`, `groups`,
  `communities`, `channels`, `message_deliveries`, `sender_keys`,
  `user_profiles`, `usage_records` (billing), `audit_logs`, `subscriptions`,
  and the rest of the §9 tables. No repository implements them.
- **`sessions` (001) ≠ `sessions` (§9.4).** 001's `sessions` stores
  refresh-token hashes (`device TEXT`, `refresh_token_hash`) — it is the
  auth session store `AuthService` uses. The schema doc splits this into
  web `sessions` (§9.4, with `status`/`expires_at`) and `refresh_tokens`
  (§9.5, with token families/reuse detection). 001 implements neither
  split; refresh-token family/reuse detection is NOT implemented.
- **`messages.media_id TEXT` (001)** still carries the S3 key directly;
  the schema doc (§9.14) links messages to assets via `attachments`.
  Both now exist: `media_id` is unchanged (no behaviour change to send),
  and `attachments` is available via `MediaRepository.attachToMessage` /
  `listAttachments` (no caller records attachments yet).
- **`ai_usage` (001) ≠ `usage_records` (§9.43).** 001's table is the Phase 1
  simplification (per-request token counts + cost); the doc's billing
  table is append-only, partitioned monthly, with `event_type`/`quantity`.
  `totalTokens` is derived (prompt + completion), not stored.
- **`users.email` is CITEXT in 001** → `findByEmail` is case-insensitive
  on Postgres but case-sensitive in the in-memory fallback (documented
  divergence, not a bug fix target for this phase).
- **IDs are `gen_random_uuid()` (v4)**; the schema doc specifies UUIDv7.
  Harmless for Phase 1; revisit if time-ordered IDs are needed.

### 4. Verified on this VM (Phase 3–4)

- `npm run build` — **SUCCEEDED** (exit 0). Note: adding `scripts/` first
  changed the build layout to `dist/src/main.js` (TypeScript inferred the
  project root from `src/` + `scripts/`), which broke `npm run start:prod`
  (`node dist/main`). Fixed by excluding `scripts/` from `tsconfig.json`;
  `dist/main.js` is back and the app boots from it.
- `npm test` — **PASSED: 9 suites passed, 2 skipped, 48 tests passed,
  6 skipped, 0 failures** (Phase 2: 8 suites / 37 tests. Net: +3 suites —
  `repositories.spec.ts` (11 tests) plus the 2 integration suites, which
  skip; +11 tests total, 6 of which are the skipped integration tests).
  - `src/database/repositories.spec.ts` (11 tests, no DB needed): selection
    logic both ways (env set/unset), in-memory repo round-trips, in-memory
    presence/queue, and Pg repos rejecting with real driver errors against
    an unreachable DB instead of faking data.
  - `src/database/persistence.integration.spec.ts` + `redis.integration.spec.ts`:
    **SKIPPED** on this VM (no `DATABASE_URL` / `REDIS_URL` → whole suites
    skipped via `describe.skip`; they also skip per-test with a log line if
    the env is set but the service is unreachable). Run with
    `DATABASE_URL=... REDIS_URL=... npm test` on a live stack.
- `npm run migrate` — exit 1 + clear error with no `DATABASE_URL`
  (verified); exit 1 + `connect ECONNREFUSED` with an unreachable
  `DATABASE_URL` (verified). **Never run successfully** — no live Postgres
  exists here to apply it to.
- Boot smoke test (`node dist/main`, then killed): both loud `PERSISTENCE
  WARNING` lines logged; `GET /api/v1/health` → 200
  `{"status":"ok","service":"blablax-backend","version":"0.1.0","db":"unreachable","redis":"not_configured"}`;
  `POST /api/v1/auth/register` → 200 with user + tokens (in-memory);
  `GET /api/v1/auth/sessions` → 200 listing the 2 sessions (register +
  login) — the session repository path works end-to-end in fallback mode.
- No live provider calls, no keys, no hardcoded secrets. No changes to
  `docs/`, `mobile/`, or `src/ai/` provider adapters (only `ai.module.ts`
  wiring + `PgUsageStore`, which changes no adapter behaviour).

### 5. Remaining gaps (Phase 3–4 — not fixed here)

- **Live Postgres/Redis verification is still missing.** Repositories,
  `npm run migrate`, and the integration suites are implemented but have
  never run against a real Postgres/Redis. First live run:
  `docker compose up --build`, then `npm run migrate` (or rely on compose
  first-start), then `DATABASE_URL=... REDIS_URL=... npm test`, then check
  `/health` reports `db: ok, redis: ok`. The install approval for this VM
  (see §1) still needs a decision if a live stack is wanted here.
- **No caller records `attachments` yet** (`messages.media_id` is still the
  send path); `MediaRepository.attachToMessage` exists but is unused by any
  controller. Wire it when the upload-complete flow lands.
- **No upload-complete callback**: presigned assets stay `uploading`
  forever (no endpoint marks them `ready`); `markAssetReady` exists on
  `MediaService` but has no route. The stuck-upload sweeper
  (`idx_media_status`) has no job behind it.
- **Presence leak on crash**: Redis presence counts are per live socket;
  a crashed instance leaves a stale count (no TTL/reaper yet), so a user
  could show online until a disconnect is processed. In-memory presence
  has the same property within one process.
- **Refresh-token family/reuse detection** (§9.5 / SECURITY.md) is not
  implemented; rotation is single-use delete, same as Phase 1.
- **001 is not versioned** for already-provisioned databases (see §2).
- Pre-existing Phase 2 gaps unchanged: AI auth placeholder guard, `GET
  /ai/usage` placeholder note, Docker stack untested, mobile uncompiled.

## Phase 2 — Foundations (2026-12-01, this update)

### 1. Duplicate AI modules resolved — thin `src/ai-gateway/` merged into `src/ai/`

There were two modules registering the same routes (`POST /ai/chat`,
`GET /ai/usage`) and two classes named `AiGatewayService`:

- **Deleted (recoverable trash, id `20261201-123742-8c86af9931044256b0704c65df7d7551`):**
  `backend/src/ai-gateway/` — `ai-gateway.module.ts`, `ai-gateway.controller.ts`,
  `ai-gateway.service.ts`, `dto.ts`, `ai-gateway.service.spec.ts`.
  This was the thin Phase 1 interface: provider registry + usage counters
  whose `chat()` always threw "adapters are not implemented".
- **Canonical module kept:** `backend/src/ai/` (`AiModule`, `AiGatewayService`,
  `AiController`, provider adapters, model registry, quota, rate limiting,
  usage tracking, agent runtime), now wired into `AppModule`
  (`src/app.module.ts`: `AiGatewayModule` → `AiModule`). One controller,
  one service, one route set: `POST /ai/chat`, `POST /ai/stream` (SSE),
  `GET /ai/models`, `GET /ai/usage`, `GET /ai/health` (all under the global
  `/api/v1` prefix).
- **Admin rewired:** `src/admin/admin.module.ts` now imports `AiModule`
  (was `AiGatewayModule`); `src/admin/admin.controller.ts` uses the full
  `AiGatewayService` + `UsageService`. To preserve the admin endpoints,
  two small admin-facing additions were made to the full module (no
  behaviour change to chat):
  - `AiGatewayService.providers()` — `{ name, configured, models }[]`
    from the static model catalogues + per-adapter `healthCheck()`.
    `configured` means "adapter reports healthy" (key present; for
    adapters whose health check probes the API, reachable too) — see the
    method comment. A cheap `isConfigured()` on `IAiProvider` is a
    follow-up so this listing never needs a network probe.
  - `UsageStore.sumAll()` / `listAll()` (+ `InMemoryUsageStore`
    implementations) and `UsageService.getTotalUsageThisMonth()` /
    `listUsage()` — admin totals across all users.
- **Spec replaced:** the deleted thin spec (1 test) is replaced by
  `src/ai/ai-gateway.service.spec.ts` (6 tests) asserting the real gateway:
  lists models from static catalogues with no keys, refuses E2EE chat
  without authorisation, refuses to fake a reply with no key configured
  (`ProviderKeyMissingError`), admin `providers()` / `health()` report all
  four adapters unconfigured, and `UsageService` admin totals.
- **DI bug found and fixed while wiring:** `AgentService` and
  `AgentRuntimeService` declared interface-typed constructor parameters
  (`AgentStore`, `AgentAuditStore`) with `new InMemory…()` defaults.
  NestJS cannot resolve interface types as constructor dependencies, so
  the app crashed at boot (`InstanceLoader` error on `AgentService`,
  dependencies `[null]`) the first time `AiModule` was actually
  instantiated. Fix: the stores are now field initializers with a comment
  explaining why (same pattern as before, swappable when the Postgres
  store lands). No caller constructed these services with an explicit
  store, so nothing else changed.

### 2. Repo hygiene (repo root)

- `README.md` — project overview, layout, how to run backend/mobile,
  honest Phase 1–2 status, links to `docs/` and per-area build status.
- `.gitignore` — `node_modules`, `dist`, `build`, `.env`, secrets, logs,
  Flutter/Dart build outputs.
- `.github/workflows/ci.yml` — Node 22, `npm ci`, `npm test`,
  `npm run build` for backend. The Flutter job is explicitly a **skip**
  (no Flutter/Dart SDK in this environment); it does not claim CI runs
  Flutter. `backend/README.md` was also updated minimally (AI bullet +
  layout) because the merge made it stale.

### 3. Verified on this VM (Phase 2)

- `npm test` — **PASSED: 8 suites, 37 tests, 0 failures.**
  (Phase 1: 8 suites / 32 tests. Net +5: −1 deleted thin spec, +6 new
  full-gateway spec tests.)
- `npm run build` — **SUCCEEDED** (exit 0). First build after the merge
  failed with `TS2300: Duplicate identifier 'usage'` in
  `admin.controller.ts` (injected `UsageService` property collided with
  the `usage()` route method); fixed by renaming the property to
  `usageService`. Rebuilt green.
- Boot smoke test (`node dist/main`, ~15 s):
  - `GET /api/v1/health` → 200 `{"status":"ok",...,"db":"unreachable"}`.
  - `GET /api/v1/ai/models` (no auth) → 401 `Authentication required
    for AI endpoints.` — the full `AiController` is live behind the
    placeholder guard.
  - `GET /api/v1/admin/ai/providers` (no auth) → 401 `Missing access
    token` — real `JwtAuthGuard`.
  - `GET /api/docs` (Swagger) → 200.
- No live provider calls were made; no keys exist on this VM.

### 4. Remaining gaps (Phase 2 — not fixed here)

- **AI auth is still a placeholder, NOT real auth.**
  `AiAuthGuardPlaceholder` (`src/ai/auth-placeholder.guard.ts`, clearly
  labelled) only rejects requests with no `req.user` attached — it does
  not validate any token, and nothing in the app populates `req.user`
  for AI routes, so `/ai/*` currently returns 401 for **every**
  request, including requests bearing a valid JWT. Follow-up: replace
  the placeholder with the real `JwtAuthGuard`
  (`src/common/guards/jwt-auth.guard.ts`, already used by auth/admin
  routes) in `AiController`, map the JWT payload's `sub` → `id`
  (the token carries `{ sub, email, role }` — no `id`, no `plan`),
  and load the user's plan. Until that lands, do not present AI
  endpoints as authenticated or usable.
- `GET /ai/usage` returns a placeholder note, not real data — it is not
  yet wired to `UsageService.getUsageSummary`. (Pre-existing; the
  controller comment says so.)
- Usage data is in-memory only (lost on restart, not billing data).
  Postgres `ai_usage` implementation still pending.
- `providers()` `configured` flag conflates "key present" with "API
  reachable" for adapters whose health check probes the API; add a
  cheap `isConfigured()` to `IAiProvider` if admin needs the distinction.
- Docker compose stack still untested on this VM (no Docker installed).
- Mobile still uncompiled (no Flutter SDK here); CI does not run Flutter.

## Phase 1 record (unchanged, kept below)

## Verified on this VM
- `npm install` — SUCCEEDED. 712 packages added in ~11 min. Only deprecation warnings (inflight, glob 7, uuid 10). No errors.
- `npm test` — **PASSED: 8 suites, 32 tests, 0 failures.**
  - My 6 suites: auth (register/login/refresh-rotation/logout, 2FA stub), users, conversations, messages, media validation, ai-gateway interface.
  - 2 further suites under `src/ai/__tests__/` (routing, quota) belong to the parallel AI-gateway agent working in the same tree; they also pass and were not modified by me.
  - One failure was found and fixed during this run: `auth.service.spec` initially failed (3 tests) because `ConfigModule` was not global in the test module, so `UsersModule`'s `JwtModule.registerAsync` could not resolve `ConfigService`. Fixed by `isGlobal: true` in that spec; re-ran — all green.
- `npm run build` — **SUCCEEDED** (exit 0, `dist/` produced, including the parallel agent's `src/ai/` files, which compile cleanly).
- Smoke test (booted `node dist/main`, killed after ~15 s):
  - `GET /api/v1/health` → 200 `{"status":"ok","service":"blablax-backend","version":"0.1.0","db":"unreachable"}` — expected: no Postgres on this VM.
  - `GET /api/docs` (Swagger) → 200.
  - `POST /api/v1/auth/register` → 200, returned user + access/refresh JWTs (bcryptjs hashing, rotating refresh).

## NOT verified on this VM
- Docker / docker-compose stack (postgres:16, redis:7, minio, backend): **Docker is not installed here**, so the compose stack was not run and no live DB/Redis/S3 connection was tested. `docker-compose.yml` and `Dockerfile` are written but untested — run `docker compose up --build` on a machine with Docker.
- Live Postgres persistence: services use labelled in-memory stores; `migrations/001_init.sql` is the schema target only.
- Live S3 presigned URLs: `MediaService` only signs when S3 credentials are configured; no MinIO was running here, so only validation was unit-tested.
- WebSocket gateway: implemented, not covered by an automated test.
- Admin RBAC endpoints: implemented, not covered by an automated test.

## Approval note
- During the `npm install` step the runtime reported an approval request that timed out unanswered (`userConfirmationRequired: true`, `userConfirmationStatus: timed_out`). The install itself completed (see above). Per instructions the unapproved part was NOT retried. If the parent agent / user sees a pending approval card, it still needs their decision.

## Next steps (Phase 2)
1. Run `docker compose up --build` on a Docker host; verify `/health` reports `db: ok`.
2. Replace in-memory stores with Postgres repositories against `migrations/001_init.sql`.
3. Move presence/offline queue to Redis; add WS + admin e2e tests.
4. ~~Wire the parallel agent's `src/ai/` adapters into `ai-gateway` (thin interface is ready).~~ **DONE in Phase 2** — see the Phase 2 section above: the thin module was deleted and the full `src/ai/` module is wired in.
