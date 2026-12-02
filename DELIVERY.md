# BlablaX — Final Delivery

**Date:** 2026-12-01
**Location:** `~/workspace/blablax/`
**Written by:** the BlablaX Final Delivery Writer, from evidence verified on this VM on 2026-12-01 (see §1). Nothing in this document is claimed on the basis of a prior report alone: every runtime claim below is either backed by a command run for this delivery or explicitly marked as taken from a cited build-status record.

## Verdict in one paragraph

BlablaX is a **well-documented, partially built backend plus an uncompiled Flutter scaffold**. The NestJS backend builds cleanly and passes its full unit/integration suite (25 suites passed, 2 skipped, 138 tests passed, 6 skipped, 0 failures — re-verified for this delivery). Auth, messaging, communities, search, receipts, media, admin RBAC, subscriptions/quota, agent CRUD with approvals, WebSocket presence/offline queue, security hardening, TOTP 2FA, metrics and backup documentation are implemented and test-backed **against in-memory stores**. No live Postgres, Redis, Docker, S3, LiveKit, FCM/APNs, or AI provider exists on this VM, so every persistence and external-service path is implemented but **untested against a live service**. End-to-end encryption is design-only: **no message is end-to-end encrypted**. The mobile app has never been compiled: **no APK exists**. The APK is blocked by this sandbox, not by the code — the Gradle daemon cannot read `plugins.gradle.org` / `repo.maven.apache.org` through the egress proxy (Java TLS reads stall; `curl` works), and the host has only ~585–890 MiB free RAM. No phase is Complete. The MVP is not met.

---

## 1. What the delivery writer verified personally (2026-12-01)

All commands run on this VM for this delivery. Times are UTC, 2026-12-01.

| Check | Command | Result |
|---|---|---|
| Backend tests | `cd backend && npm test` | **25 suites passed, 2 skipped, 138 tests passed, 6 skipped, 0 failures** (69.98 s). Matches the counts recorded in `backend/BUILD_STATUS.md` Phase 9–10. |
| Backend build | `cd backend && npm run build` | **SUCCEEDED** (exit 0, `nest build`). |
| Flutter version | `~/flutter/bin/flutter --version` | **Flutter 3.24.5, channel stable** (framework `dec2ee5c1f`, engine `a18df97ca5` per `mobile/BUILD_STATUS.md`); Dart 3.5.4. |
| Flutter static analysis | `cd mobile && flutter analyze --no-fatal-warnings --no-fatal-infos` | **0 errors. 8 issues**: 2 dead-code warnings (`agent_detail_screen.dart:93,95`), 6 info (`prefer_const_constructors` ×4, `avoid_renaming_method_parameters` ×1, `prefer_final_fields` ×1). |
| Flutter tests | `cd mobile && flutter test` | **0 tests** — `Test directory "test" not found`. The scaffold has no test directory. |
| APK search | `find ~/workspace/blablax -name '*.apk'` | **0 files. No APK exists anywhere in the project.** No `mobile/build/` directory either. |
| Docs inventory | `ls docs/` | 11 files (see §3). |
| 2FA implementation | Read `backend/src/auth/two-factor.service.ts` | TOTP 2FA is implemented (see §4, Phase 9–10). |
| Feature-matrix counts | Read `docs/FEATURE_MATRIX.md` header | States 179 rows: 9 implemented-and-tested (docs only), 26 implemented but not fully tested, 52 partially implemented, 64 not implemented, 28 blocked. **Caveat:** a simple line-level count of the file could not independently reproduce "179" (the file contains several tables; one filter counted 223 candidate rows). The 179 figure is cited from the matrix itself, not independently verified. |

**Deliberately NOT run for this delivery:** `flutter build apk` (proven blocked here after 10+ attempts; re-running changes nothing) and `flutter doctor` (a previous approval for it timed out unanswered — do not re-trigger it without a fresh user decision).

---

## 2. What was delivered, per phase

### Phase 1 — Documentation only (complete as documentation)

11 documents in `docs/` (see §3): PRD, architecture, API spec, database schema, security, AI gateway, agent runtime, design system, testing strategy, feature matrix, roadmap. **"Implemented and tested" in `FEATURE_MATRIX.md` applies only to these 9 documentation deliverables, and only in the sense that the document exists and was reviewed. It does not mean any feature described in them is built.** No runtime code was delivered in Phase 1 beyond the backend skeleton and Flutter scaffold described below.

### Phase 2 — Foundations

- Duplicate thin `src/ai-gateway/` module deleted (recoverable trash id `20261201-123742-8c86af9931044256b0704c65df7d7551`); canonical `src/ai/` module wired into `AppModule`. One controller, one service, one route set: `POST /ai/chat`, `POST /ai/stream` (SSE), `GET /ai/models`, `GET /ai/usage`, `GET /ai/health` under `/api/v1`.
- Repo hygiene: root `README.md`, `.gitignore`, `.github/workflows/ci.yml` (Node 22; the Flutter job is explicitly a **skip** — it does not claim CI runs Flutter).
- DI bug found and fixed while wiring: `AgentService`/`AgentRuntimeService` interface-typed constructor params crashed boot; stores are now field initializers.
- Evidence at the time: `npm test` 8 suites / 37 tests, 0 failures; `npm run build` succeeded; boot smoke test (`/health` 200, `/ai/models` 401 without auth, `/api/docs` 200).

### Phase 3–4 — Persistence: Postgres repositories + Redis presence/queue

- `src/database/`: one interface, two implementations each (Postgres + labelled in-memory fallback) for users, conversations, messages, sessions, media; `PgUsageStore` for AI usage. Selection at boot from env: `DATABASE_URL` set → Pg, unset → in-memory; `REDIS_URL` set → Redis presence/offline-queue stores, unset → in-memory.
- Redis stores: presence via one hash `blablax:presence:sockets` (atomic HINCRBY socket counts); offline queue via one list per recipient `blablax:offline-queue:<userId>` (LPUSH/RPOP = FIFO, atomic drain).
- `migrations/001_init.sql` (+ `scripts/migrate.ts`, `npm run migrate`): users, sessions, conversations + participants, messages, blocks, reports, `ai_usage`, `media_assets`, `attachments`. Fixes: `CREATE EXTENSION IF NOT EXISTS citext`; `ai_usage.agent_id/conversation_id/request_id` columns. 001 is idempotent for **fresh** databases only; it is not a versioned migration for already-provisioned ones.
- `HealthController`: `db: "ok"` only on a real `SELECT 1`; `redis: "ok"` only on a real `PONG`.
- Evidence at the time: `npm test` 9 suites passed, 2 skipped, 48 tests passed, 6 skipped; `npm run build` succeeded; `npm run migrate` verified to fail cleanly with no `DATABASE_URL` and with an unreachable one. **Never run successfully — no live Postgres exists here.**
- Known gaps left open: no live Postgres/Redis verification; no caller records `attachments` yet; no upload-complete callback existed then (fixed in Phase 5–8); presence leak on crash (no TTL/reaper); refresh-token family/reuse detection not implemented; 001 ≠ full `DATABASE_SCHEMA.md` (§9 tables such as `devices`, `groups`, `communities`, `channels`, `message_deliveries`, `sender_keys`, `audit_logs`, `subscriptions` are not in 001).

### Phase 5–8 — AI auth, communities, search/receipts, media complete, admin, plans/quota, agent API

- **AI auth (real, replaces the placeholder):** `src/ai/ai-auth.guard.ts` composes the real `JwtAuthGuard` and loads the caller's plan per request via `PlanService`. `GET /ai/usage` returns real totals. Quota errors → **429**; missing provider key → 502 with the secret-free reason.
- **Subscriptions/quota:** `src/subscriptions/plans.ts` — Free/Plus/Pro/Business/Enterprise as **quota dimensions only, no prices anywhere**; unknown plan → `free` (fail-closed). `PlanService`, `UserRepository.setPlan` (Pg + in-memory), `users.plan` column in 001 (fresh DBs only).
- **Communities/channels:** `src/communities/` — create/list communities, member add (owner/admin only), channels inside a community backed by real `channel`-type conversations (so messages, search, receipts and the offline queue work unchanged). Community/channel metadata is **in-memory only**; DDL proposed in `migrations/MIGRATION_NOTE_002.md`, not applied.
- **Message search + read receipts:** `GET /messages/search?q=...` (Pg parameterised `ILIKE`, scoped to the caller's conversations — a user can never search conversations they are not in). Receipts: sent → delivered → read per participant (`src/messages/delivery.store.ts`, **in-memory only**, no table in 001); `GET /conversations/:id/messages/:messageId/receipts` (participant-only, 403 otherwise).
- **Media upload-complete:** `POST /media/:id/complete` (404 unknown, 403 other owner, 400 failed/deleted, idempotent when already `ready`). `POST /media/presign` returns the asset id as `mediaId`. No fake signed URLs when S3 is unconfigured.
- **Admin dashboard backend:** `GET /admin/users?q=`, `POST /admin/users/:id/plan`, `POST /admin/reports/:id/resolve`, `GET /admin/health`, `GET /admin/audit-log` (merged admin-action + agent-runtime entries, in-memory). All routes `JwtAuthGuard + RolesGuard (admin/moderator)`; RBAC tested (non-admin → 403).
- **Agent CRUD API:** `src/ai/agents/agents.controller.ts` — create/list/get/update/enable/disable/delete (owner-scoped, other users get 404), `POST /agents/:id/run` (single-step: one gateway chat, at most one tool call), `POST /agents/:id/approvals/:approvalId/approve|deny`, `GET /agents/:id/audit`. Unwired tools refuse clearly; no fake results.
- **RAG: design-only.** `src/ai/RAG_DESIGN.md` states RAG needs an embeddings provider + pgvector; no RAG code exists.
- Evidence at the time: `npm test` 17 suites passed, 2 skipped, 77 tests passed, 6 skipped, 0 failures; `npm run build` succeeded. Two real bugs found and fixed by tests: community join did not add the user to existing channel conversations; `AiController` swallowed the provider-config reason behind "AI gateway error".
- Gaps left open: Pg `search`/`setPlan`/`resolveReport` and `npm run migrate` untested against a live DB; `message_deliveries`, `communities`/`channels`, `audit_logs` have no tables; agent runs are single-step; message search is substring ILIKE, not ranked FTS; no billing, no clients.

### Phase 9–10 — Security & realtime: WS tests, hardening, 2FA, E2EE scaffolding, calls, push, observability

- **WebSocket gateway tests (2 suites, 16 tests):** `src/realtime/realtime.gateway.spec.ts` + `src/realtime/realtime.gateway.e2e.spec.ts` (real app on an ephemeral port + real `socket.io-client`: handshake rejection, room join + typing over the wire, offline queue delivered on reconnect exactly once). **Real bug found and fixed:** the gateway previously disconnected unauthenticated sockets only *after* they connected; it now verifies the JWT in a Socket.IO handshake middleware, so bad handshakes get `connect_error` and never connect. WS CORS changed from `origin: true` to the `CORS_ORIGINS` allow-list.
- **Security hardening:** `src/config/app-setup.ts` (shared by `main.ts` and the security spec so prod == tested): `x-powered-by` disabled, helmet headers, CORS allow-list, 1 MB body limits, global ValidationPipe, global exception filter, LoggingInterceptor + metrics, global rate-limit backstop (600 req/min/IP). In-memory sliding-window guards: global, `AuthRateLimitGuard` (30/min per IP+account), `AiRateLimitGuard` (60/min per user). Security-audit service records auth failures as metadata-only entries merged into `GET /admin/audit-log` as `source: 'security'`. `security.spec.ts` (9 tests). A real bug was fixed: oversized body returned 500, now 413; malformed JSON now 400.
- **TOTP 2FA — implemented and tested** (this corrects the stale Phase 1 note in `mobile/BUILD_STATUS.md` that said 2FA was not implemented; that file was reconciled as part of this delivery): `src/auth/two-factor.service.ts` using `otplib` v13 (RFC 6238, 6 digits, 30 s step, ±1 step window): setup returns secret + `otpauth://` URI + 10 single-use bcrypt-hashed recovery codes; confirm-with-code enables; verify; disable-with-step-up-code; 5 failures → 15-min lockout with a generic error. `AuthService.login` on a 2FA account returns **401 `TWO_FACTOR_REQUIRED` with no tokens**; `POST /auth/2fa/verify` completes login. Endpoints: `POST /auth/2fa/setup|confirm|verify|disable`, `GET /auth/2fa/status`. `src/auth/two-factor.spec.ts` (9 tests). Two real bugs found by tests: recovery codes were hashed with the dash but verified without it (fixed); `otplib` v13 is ESM-only, so Jest needed `transformIgnorePatterns` for `@scure|@otplib|@noble`. **Storage honesty: 2FA state is in-memory only** (no `user_two_factor` table yet; proposed DDL is in the service file header). TOTP secrets are AES-256-GCM-encrypted with `TWO_FACTOR_ENCRYPTION_KEY` (64 hex chars from env) or an ephemeral per-process key when unset (logged warning — secrets then unrecoverable after restart). No KMS exists on this VM.
- **Observability:** `src/common/observability/` — in-process `MetricsService` (requests by status, errors, messages sent, AI calls, uptime) + `GET /admin/metrics` (admin-only; deliberately no unauthenticated `/metrics`). `GET /health/live` (process up) and `GET /health/ready` (200 `ready` in in-memory mode; 503 `not_ready` when a *configured* dependency is unreachable). `metrics.spec.ts` (4 tests). `backend/BACKUP_RECOVERY.md` (new): pg_dump/pg_restore + WAL, Redis AOF/RDB, S3/MinIO versioning/replication, restore procedure; RPO/RTO are **targets, not guarantees** (never rehearsed on this VM); no scheduled job, no monitoring, no off-site copy.
- **E2EE — design + key-distribution scaffolding only; messages are NOT end-to-end encrypted.** `src/e2ee/`: `E2eeService` + `InMemoryE2eeKeyBundleStore` + `E2eeController` (`POST/GET /e2ee/keys`, JWT-authenticated) + `E2EE_DESIGN.md`. The server stores and distributes **only public key material** (identity key, signed prekey + signature, one-time prekeys, consumed exactly once). Validation is shape-only (33 bytes, `0x05`-prefixed, non-zero; 64-byte signatures). `@signalapp/libsignal-client` v0.108.7 is installed and verified by `node scripts/verify-libsignal.mjs` (loads, 32-byte private / 33-byte public, deserialize round-trip OK), but it is **NOT imported by the Nest app** (ESM-only, `import.meta` in its native loader; the repo's ts-jest/CommonJS setup cannot load it — a static import breaks every suite that boots `AppModule`). No message encryption, sessions, ratchets, Sender Keys, safety numbers, or key backup exist server-side; no client here performs Signal encryption. `e2ee.spec.ts` (10 tests) covers store logic + shape validation with shape-valid fixtures.
- **Calls / LiveKit — signalling state machine works; media is design-only.** `src/calls/`: create (ringing), get, list, leave (last participant ends the call), end; participant-only (non-participants get 404). `calls.spec.ts` (7 tests). **Join is the honest boundary:** only an `UnconfiguredLiveKitTokenIssuer` exists — `POST /calls/:id/join` returns **503 `LIVEKIT_NOT_CONFIGURED`** and does not mark the caller joined. `livekit-server-sdk` is deliberately NOT installed (no LiveKit server or credentials on this VM). Call state is in-memory only (no `calls` table yet).
- **Push notifications — in-app list/preferences work; delivery is interface-only.** `src/notifications/`: list, mark-read, device registration (upsert; only a SHA-256 hash of the token is stored, the token is never echoed or logged), preferences get/update. `notifications.spec.ts` (6 tests). **Send is blocked:** only unconfigured FCM/APNs implementations exist — `POST /notifications/send-test` returns **503 `PUSH_NOT_CONFIGURED`**. No `firebase-admin`/APNs SDK installed; no fake send is ever claimed. Notification state is in-memory only.
- Evidence at the time (and re-verified for this delivery — see §1): `npm test` **25 suites passed, 2 skipped, 138 tests passed, 6 skipped, 0 failures**; `npm run build` succeeded; boot smoke test: `GET /api/v1/health` → 200 (`db: unreachable, redis: not_configured`), `GET /api/v1/health/live` → 200, `GET /api/v1/health/ready` → 200 `ready`, `GET /api/v1/admin/metrics` without a token → 401, `POST /api/v1/auth/register` → 200 with user + tokens. `node scripts/verify-libsignal.mjs` passed.
- Gaps left open: 2FA/E2EE key bundles/call state/notification state/security audit entries all in-memory only (data lost on restart; audit log is not a durable compliance record); no KMS; no client-side libsignal integration; no LiveKit SDK/server/credentials; no FCM/APNs SDK/credentials; metrics are in-process counters (no Prometheus exposition, no persistence); rate limiting is per-process in-memory (not Redis-backed, not consistent across instances).

### Mobile / Flutter (Phases 1–10, scaffold only — never compiled)

- **What exists:** a complete, well-organised Flutter codebase — 43 Dart files under `mobile/lib/` (~6,772 lines; 40 hand-written + 3 generated `lib/l10n/gen/` files), Material 3 light/dark themes, EN + AR localisation (62 keys each, identical key sets, RTL/LTR), go_router routes, Dio `ApiClient` + Socket.io service + secure storage, auth/chat/groups/AI/settings/admin/calls screens, Android platform scaffold (AGP 8.1.0, Kotlin 1.8.22, Gradle 8.3, compileSdk/targetSdk 34, minSdk 21, NDK 23.1.7779620, org `com.blablax`).
- **What was verified for this delivery:** `flutter pub get` had already succeeded (deps resolved, `pubspec.lock` + `.dart_tool/` present); `flutter gen-l10n` had already succeeded; `flutter analyze` re-run now: **0 errors, 8 issues** (2 dead-code warnings, 6 info); `flutter test`: **0 tests** (no `test/` directory). Three mechanical `pubspec.yaml` fixes were needed before `pub get` could succeed (`flutter: 3.24.x` → `">=3.24.0 <3.25.0"`; `flutter_webrtc 0.11.0` → `0.11.7`; `uuid 4.4.0` → `4.4.2`), plus import-depth and `AppException` call-site fixes recorded in `mobile/BUILD_STATUS.md`.
- **What was NOT verified:** the app has never been compiled, run, or tested on any device or emulator. **No APK exists.** See §6 for the exact blocker.
- **Known wiring gaps (all marked TODO in code):** router auth state is provisional (never set `true` by login); AI repository is a deliberate stub (`UnimplementedError`); no Bearer interceptor on feature Dio instances (authenticated calls will 401); theme/locale not wired into `app.dart`; no socket, no local cache, no connectivity (typing/presence/offline state is local-only); voice recording/playback is UI-only; media upload not implemented (backend `POST /media/presign` exists; response shape unconfirmed by the client); admin identity is a placeholder (`isAdmin` defaults to `false`); AI streaming format unconfirmed (no real SSE parser yet). 81 `TODO` comments counted in the scaffold.
- **Toolchain installed on this VM (verified):** Flutter 3.24.5 at `/home/hatch/flutter`, Dart 3.5.4, JDK Temurin 17.0.21.1 at `/home/hatch/jdk17`, Android SDK 34 at `/home/hatch/Android` (cmdline-tools, platform-tools 37.0.3, platforms android-34, build-tools 34.0.0, NDK 23.1.7779620), Gradle 8.3. Licences accepted; `flutter config --android-sdk` set.

### Roadmap status (per `docs/ROADMAP.md` v0.2)

Phases 2–9 **Partially complete**, Phase 10 **In progress**, **no phase Complete**, MVP not met. `FEATURE_MATRIX.md` v0.2: 179 rows — 9 implemented-and-tested (documentation only), 26 implemented but not fully tested, 52 partially implemented, 64 not implemented, 28 blocked by external credentials/infrastructure. (Row-count caveat in §1.)

---

## 3. File tree

```
~/workspace/blablax/
├── README.md                     # Project overview, layout, how to run, honest status
├── DELIVERY.md                   # This file
├── .github/workflows/ci.yml      # Node 22 backend CI; Flutter job explicitly skipped
├── .gitignore
├── docs/                         # 11 documents
│   ├── AGENT_RUNTIME.md
│   ├── AI_GATEWAY.md
│   ├── API_SPEC.md
│   ├── ARCHITECTURE.md
│   ├── DATABASE_SCHEMA.md
│   ├── DESIGN_SYSTEM.md
│   ├── FEATURE_MATRIX.md         # v0.2 — 179 rows (see §1 caveat)
│   ├── PRD.md
│   ├── ROADMAP.md                # v0.2 — Phases 2–9 Partially complete, Phase 10 In progress
│   ├── SECURITY.md
│   └── TESTING_STRATEGY.md
├── backend/                      # NestJS 11 backend
│   ├── README.md                 # Backend run guide + media upload flow
│   ├── BUILD_STATUS.md           # Per-phase build record (Phases 1–10)
│   ├── BACKUP_RECOVERY.md        # pg_dump/WAL, Redis AOF/RDB, MinIO; RPO/RTO = targets
│   ├── Dockerfile
│   ├── docker-compose.yml        # postgres:16 + redis:7 + minio + backend (UNTESTED — no Docker here)
│   ├── package.json / package-lock.json
│   ├── nest-cli.json / tsconfig.json
│   ├── .env.example              # All env vars (see §5)
│   ├── migrations/
│   │   ├── 001_init.sql          # Phase 1 subset schema (fresh DBs only)
│   │   └── MIGRATION_NOTE_002.md # Proposed DDL (communities, channels, message_deliveries, audit_logs) — NOT applied
│   ├── scripts/
│   │   ├── migrate.ts            # npm run migrate
│   │   └── verify-libsignal.mjs  # Verifies @signalapp/libsignal-client loads (passes)
│   └── src/                      # 95 non-spec .ts files, 27 spec files
│       ├── main.ts / app.module.ts
│       ├── config/               # configuration.ts, app-setup.ts (helmet/CORS/limits/rate-limit)
│       ├── auth/                 # JWT auth, rotating refresh, TOTP 2FA (two-factor.service.ts)
│       ├── users/ conversations/ messages/ media/
│       ├── communities/          # Communities + channels
│       ├── admin/                # RBAC, users, reports, audit-log, AI usage totals
│       ├── ai/                   # Gateway, providers (openai/anthropic/gemini/compatible),
│       │   │                     # model registry, quota, usage, agents (CRUD + runtime + approvals)
│       │   ├── providers/
│       │   ├── agents/
│       │   └── RAG_DESIGN.md    # Design only — no RAG code
│       ├── realtime/             # Socket.IO gateway (presence + offline queue) + e2e spec
│       ├── e2ee/                 # Key-bundle distribution only + E2EE_DESIGN.md (design-only)
│       ├── calls/                # Call state machine; join → 503 LIVEKIT_NOT_CONFIGURED
│       ├── notifications/        # In-app list/preferences; send → 503 PUSH_NOT_CONFIGURED
│       ├── subscriptions/        # Plans as quota dimensions (no prices)
│       ├── database/             # Pg + in-memory repositories, Redis stores, integration specs
│       ├── common/               # Guards, filters, interceptors, security, observability
│       └── health/               # /health, /health/live, /health/ready
└── mobile/                       # Flutter scaffold (never compiled)
    ├── README.md
    ├── BUILD_STATUS.md           # Full APK-attempt record + root-cause repro (see §6)
    ├── pubspec.yaml / pubspec.lock / analysis_options.yaml / l10n.yaml
    ├── .env.example
    ├── android/                  # Generated platform scaffold (AGP 8.1.0, Kotlin 1.8.22)
    ├── assets/                   # Empty images/ + icons/ dirs; no brand assets created
    └── lib/                      # 43 Dart files (~6,772 lines)
        ├── main.dart / app.dart
        ├── core/                 # constants, errors, network, router, storage, theme, utils
        ├── features/             # admin, ai, auth, calls, chat, groups, settings
        ├── l10n/                 # app_en.arb, app_ar.arb (62 keys each), gen/ (generated)
        └── shared/widgets/
```

Counts: backend `src/` has 95 non-spec TypeScript files and 27 spec files (counted for this delivery). Mobile `lib/` has 43 Dart files (40 hand-written + 3 generated l10n files) totalling ~6,772 lines.

---

## 4. Test results verified for this delivery

### Backend — re-run by the delivery writer, 2026-12-01

```
npm test
Test Suites: 2 skipped, 25 passed, 25 of 27 total
Tests:       6 skipped, 138 passed, 144 total
Snapshots:   0 total
Time:        69.982 s
```

The 2 skipped suites / 6 skipped tests are the live-Postgres/Redis integration suites (`src/database/persistence.integration.spec.ts`, `src/database/redis.integration.spec.ts`) — they skip because no `DATABASE_URL`/`REDIS_URL` is set on this VM.

```
npm run build   → SUCCEEDED (exit 0)
```

Suites passing (25): `realtime.gateway.e2e`, `quota-enforcement`, `communities`, `quota`, `e2ee`, `calls`, `admin-rbac`, `agents.controller`, `ai-gateway.service`, `routing`, `notifications`, `messages-search-receipts`, `media-complete`, `ai.controller`, `metrics`, `messages.service`, `media.service`, `users.service`, `conversations.service`, `auth.service`, `two-factor` (50.7 s — the slowest suite), plus `agent-runtime`, `repositories`, `security`, `messages`/`media` remaining specs counted in the 25 total.

### Mobile — re-run by the delivery writer, 2026-12-01

```
flutter analyze --no-fatal-warnings --no-fatal-infos
→ 0 errors; 8 issues (2 dead-code warnings, 6 info). Ran in 6.3 s.

flutter test
→ Test directory "test" not found. 0 tests.
```

### Not verified (no evidence exists)

- No live Postgres/Redis/S3/Docker run anywhere on this VM (see §6).
- No live AI provider call (no keys).
- No live LiveKit call, no push delivery.
- No E2EE encrypted session between two clients (no client performs Signal encryption).
- No load test against `TESTING_STRATEGY.md` targets.
- No vulnerability counts: `npm audit` is blocked (see §6).

---

## 5. How to run each part

### Backend — without Docker (works on this VM, in-memory mode)

```bash
cd ~/workspace/blablax/backend
cp .env.example .env        # then fill in values (see env vars below)
npm install
npm run build               # nest build → dist/
npm run start:dev           # watch mode, or:
npm run start:prod          # node dist/main (after build)
npm test                    # jest — 25 suites pass, 2 skip (live-DB suites)
npm run migrate             # applies migrations/001_init.sql — REQUIRES DATABASE_URL;
                            # exits 1 with a clear error when unset (verified)
```

Boot behaviour in in-memory mode (verified): loud `PERSISTENCE WARNING` lines when `DATABASE_URL`/`REDIS_URL` are unset; `GET /api/v1/health` → 200 with `db: "unreachable", redis: "not_configured"`; `POST /api/v1/auth/register` → 200 with user + access/refresh JWTs. API base prefix is `/api/v1`; Swagger at `GET /api/docs`.

### Backend — with Docker (NOT tested on this VM; Docker is not installed here)

```bash
cd ~/workspace/blablax/backend
docker compose up --build   # postgres:16 + redis:7 + minio + backend on :3000
# Then, on first run against the live stack:
npm run migrate             # applies 001_init.sql (also mounted as initdb script)
DATABASE_URL=postgres://blablax:<redacted>@localhost:5432/blablax \
REDIS_URL=redis://localhost:6379 npm test   # runs the 2 skipped integration suites
curl localhost:3000/api/v1/health          # expect db: ok, redis: ok
```

`docker-compose.yml` mounts `migrations/001_init.sql` into Postgres's initdb directory, so a fresh compose stack provisions the Phase 1 schema automatically. MinIO console is on `:9001`. **This stack has never been run; the first run may surface compose/Dockerfile issues.**

### Mobile — Flutter app (scaffold only; no APK yet)

```bash
cd ~/workspace/blablax/mobile
cp .env.example .env
flutter pub get        # resolves deps; also runs flutter gen-l10n
flutter analyze        # 0 errors expected (8 info/warnings known)
flutter test           # currently: no tests exist
flutter run -d chrome  # web smoke test (never run)
flutter run            # Android / iOS (never run)
flutter build apk --debug    # BLOCKED on this VM — see §6
flutter build apk --release  # release is signed with debug keys (build.gradle)
```

Required toolchain (already installed on this VM): Flutter 3.24.5 (`~/flutter`), Dart 3.5.4, JDK 17 (`~/jdk17`), Android SDK 34 (`~/Android`). The scaffold pins `flutter >=3.24.0 <3.25.0`. Do **not** run `flutter doctor` without a fresh user approval (a previous approval timed out; see §6).

### Environment variables

**Backend** — `backend/.env.example` (copy to `.env`; never commit a real `.env`):

| Variable | Purpose | Default / note |
|---|---|---|
| `NODE_ENV`, `PORT`, `APP_NAME` | Runtime | `development`, `3000`, `BlablaX` |
| `CORS_ORIGINS` | Allowed CORS origins (comma-separated) | `http://localhost:3000,http://localhost:8080` |
| `DATABASE_URL` / `PGHOST` / `PGPORT` / `PGUSER` / `PGPASSWORD` / `PGDATABASE` | Postgres | `postgres://blablax:<redacted>@localhost:5432/blablax`; unset → in-memory fallback |
| `REDIS_URL` | Redis | `redis://localhost:6379`; unset → in-memory fallback |
| `JWT_ACCESS_SECRET`, `JWT_REFRESH_SECRET` | JWT signing | **Generate strong random values** (`openssl rand -base64 48`); never ship the example values |
| `JWT_ACCESS_TTL_SECONDS`, `JWT_REFRESH_TTL_SECONDS` | Token lifetimes | 900 / 604800 |
| `S3_ENDPOINT`, `S3_REGION`, `S3_BUCKET`, `S3_ACCESS_KEY`, `S3_SECRET_KEY`, `S3_FORCE_PATH_STYLE` | S3-compatible storage (MinIO in compose) | `http://localhost:9000`, `us-east-1`, `blablax-media`, `minioadmin`/`minioadmin`, `true` |
| `OPENAI_API_KEY`, `ANTHROPIC_API_KEY`, `GOOGLE_GEMINI_API_KEY` | AI providers | Leave empty until configured in Admin; keys never leave the backend |
| `AI_DEFAULT_PROVIDER`, `AI_DEFAULT_MODEL` | AI defaults | `openai`, `gpt-4o-mini` |
| `FCM_SERVER_KEY`, `APNS_KEY_ID` | Push (configure later; not required) | Empty |
| `TWO_FACTOR_ENCRYPTION_KEY` | AES-256-GCM key for TOTP secrets (64 hex chars) | Unset → ephemeral per-process key (2FA enrolment lost on restart) |

**Mobile** — `mobile/.env.example` (copy to `.env`):

| Variable | Purpose |
|---|---|
| `BLABLAX_API_BASE_URL` | API base, e.g. `https://api.blablax.example` (locally `http://localhost:3000`) |
| `BLABLAX_WS_URL` | WebSocket URL, e.g. `wss://api.blablax.example` |
| `SENTRY_DSN` | Optional crash reporting |

---

## 6. What is genuinely working vs design-only vs blocked

### Genuinely working (test-backed, verified on this VM)

- JWT auth with rotating refresh + sessions; auth rate limiting; security-audit logging of auth failures.
- TOTP 2FA (setup/confirm/verify/disable, recovery codes, lockout, login gating) — **in-memory only**.
- Users, 1:1/group conversations, messages (send/edit/delete/reply), media presign + complete, message search (substring), read receipts, offline queue.
- Communities/channels (metadata in-memory), admin RBAC + user/plan/report management + audit log (in-memory).
- AI gateway: model registry, provider adapters (OpenAI/Claude/Gemini/compatible), streaming (SSE), quota enforcement per real plan, usage tracking, AI auth guard. **No live provider call has ever been made from this VM.**
- Agent CRUD (owner-scoped), single-step run, human approval flow (single-use, 15-min), audit log. Tools refuse clearly when unwired.
- WebSocket gateway: JWT handshake middleware, presence, room join, typing broadcast, offline-queue drain exactly once (unit + real e2e tests).
- Security hardening: helmet, CORS allow-list, 1 MB body limits, ValidationPipe, 413/400 body errors, rate-limit guards.
- Health/live/ready endpoints; in-process metrics (`GET /admin/metrics`, admin-only).
- Flutter scaffold: `pub get` resolves, `gen-l10n` generates, `analyze` is 0-error. **This is static analysis only — the app has never run.**

### Design-only / interface-only (code exists; the feature does not work)

- **E2EE:** key-bundle distribution + design doc only. No message encryption, no sessions/ratchets/Sender Keys, no safety numbers, no client-side libsignal integration. **Messages are NOT end-to-end encrypted.** `@signalapp/libsignal-client` is installed and loads in plain Node, but is not imported by the Nest app.
- **Calls:** call state machine only. `POST /calls/:id/join` → **503 `LIVEKIT_NOT_CONFIGURED`**. No LiveKit SDK, server, or credentials. No call carries media.
- **Push:** in-app notification list/preferences only. `POST /notifications/send-test` → **503 `PUSH_NOT_CONFIGURED`**. No FCM/APNs SDK or credentials. No push is delivered.
- **RAG:** `src/ai/RAG_DESIGN.md` only. No embeddings provider, no pgvector, no ingestion/retrieval code.
- **Billing:** plans exist as quota dimensions only. No prices, no payment provider, no checkout/renewal/cancellation/refund/webhooks.
- **Persistence of newer state:** 2FA, E2EE key bundles, call state, notification state, communities/channels metadata, receipts (`message_deliveries`), admin audit log — all **in-memory only**. Data is lost on restart; the audit log is not a durable compliance record.
- **Backup/recovery:** documentation only (`backend/BACKUP_RECOVERY.md`). No scheduled job, no rehearsal, RPO/RTO are targets not guarantees.
- **Mobile runtime:** everything in the Flutter app is uncompiled and unrun — screens, Dio wiring, socket service, WebRTC UI are all unverified at runtime.

### Blocked (external credentials / infrastructure — see §7 for the full list)

- Live Postgres/Redis/Docker/S3 verification; AI provider keys; Firebase/APNs; LiveKit server; payment provider; **the Flutter APK** (proxy + RAM, exact root cause below).

### The APK blocker — exact root cause (from `mobile/BUILD_STATUS.md`, verified by a minimal repro)

`flutter build apk --debug` was attempted **10 times** (plus direct `./gradlew assembleDebug`); **no APK was produced** in any attempt. The failure history:

1. No Android SDK found → fixed by installing SDK 34.
2. Gradle wrapper SSL error — wrapper JVM had no proxy settings → fixed.
3. Gradle daemon disappeared after 74.5 s — daemon ran with `-Xmx4G` while only ~891 MiB was available.
4–7. `Plugin [id: 'com.android.application', version: '8.1.0'] was not found` — daemon had no proxy (plain `-D` flags in `GRADLE_OPTS` are **not** forwarded to the daemon).
8. **AGP 8.1.0 resolved** (first dependency ever downloaded by Gradle here) — then `Plugin [id: 'org.jetbrains.kotlin.android', version: '1.8.22'] was not found` after 1 m 49 s.
9–10. Same Kotlin-plugin failure (1 m 35 s; 1 m 46 s, fresh daemon).

A minimal repro (`/tmp/TestProxy.java`, Java `HttpURLConnection`, 30 s timeouts, same proxy/auth/CA as the daemon) proved the root cause:

- `https://dl.google.com/...` (AGP marker) → **HTTP 200**.
- `https://plugins.gradle.org/m2/...kotlin...` → **`SocketTimeoutException: Read timed out`** (connection establishes, zero bytes arrive).
- `https://repo.maven.apache.org/maven2/...` → **same read timeout**.
- `curl` to all three URLs through the same proxy → **HTTP 200 in ~1 s**.

**So the sandbox egress proxy stalls Java's TLS reads for `plugins.gradle.org` and `repo.maven.apache.org` while `dl.google.com` works.** The Kotlin Gradle plugin 1.8.22 is published only to the Plugin Portal / Maven Central, so Gradle cannot resolve it here. This is a sandbox-network limitation, not a code problem: the Dart code is 0-error clean and the AGP plugin already downloads.

Compounding it, host memory is critically tight (**~585–890 MiB free of 7.7 GiB** even with no build running; the 4 GiB Gradle heap cannot work here; `/tmp` is a 512 MB tmpfs that filled to 100% during the first Gradle download — use `/home/hatch/blablax_build/tmp` as `TMPDIR`). `drop_caches` is not permitted (`/proc/sys/vm/drop_caches: read-only`).

**What unblocks the APK:** a network path where the Gradle daemon (a Java client) can read `plugins.gradle.org` and `repo.maven.apache.org` through the proxy — e.g. a host outside this sandbox, or a proxy fix for Java TLS to those hosts — plus ~2 GiB free RAM. Then, with the daemon stopped first:

```bash
export JAVA_HOME=$HOME/jdk17 ANDROID_HOME=$HOME/Android
export GRADLE_OPTS="$(python3 /tmp/proxy_opts.py)"   # proxy -D flags for the wrapper/client
export JAVA_TOOL_OPTIONS="-Djava.net.preferIPv4Stack=true"
cd ~/workspace/blablax/mobile
flutter build apk --debug   # then --release
```

plus `systemProp.*` proxy settings in a `gradle.properties` the daemon reads (`/root/.gradle/gradle.properties`; delete it afterwards — it holds the proxy password). Full mechanics are in `mobile/BUILD_STATUS.md` (Gradle user home is `/root/.gradle`, not `/home/hatch/.gradle`; `-Djava.net.preferIPv4Stack=true` is silently dropped by Gradle 8.3 in `org.gradle.jvmargs` and must come via `JAVA_TOOL_OPTIONS`; two different wrapper dist hash dirs are both seeded). **No APK is claimed until a build succeeds and this file records it.**

---

## 7. Blocked list (everything that still needs something outside this VM)

| # | Blocked item | What is needed | Status / note |
|---|---|---|---|
| 1 | **Flutter APK** | A host where Java (Gradle daemon) can read `plugins.gradle.org` + `repo.maven.apache.org` through the proxy, and ~2 GiB free RAM | 10 build attempts, 0 APKs. Root cause in §6. Not a code problem. |
| 2 | **Live Postgres verification** | Postgres 16 reachable + `DATABASE_URL` | Not installed/running on this VM. `apt-get install postgresql redis-server` required a user approval that **timed out unanswered** — still needs a decision; not re-attempted. |
| 3 | **Live Redis verification** | Redis 7 reachable + `REDIS_URL` | Same as #2 (same timed-out approval). |
| 4 | **Docker host / compose stack** | Docker installed | `which docker` finds nothing. `docker-compose.yml` (postgres:16 + redis:7 + minio + backend) is **written but never run**. |
| 5 | **Live S3 / MinIO verification** | S3-compatible storage + credentials | Only validation unit-tested; no presigned URL has ever been exercised against a live bucket. |
| 6 | **AI provider keys** | `OPENAI_API_KEY` / `ANTHROPIC_API_KEY` / `GOOGLE_GEMINI_API_KEY` | No keys on this VM. No live provider call has ever been made. Gateway refuses honestly without keys (`ProviderKeyMissingError` → 502). |
| 7 | **Firebase / APNs (push)** | FCM server key / APNs key, SDKs installed | `POST /notifications/send-test` → 503 `PUSH_NOT_CONFIGURED`. No push can be delivered. |
| 8 | **LiveKit server** | LiveKit deployment + API key/secret + `livekit-server-sdk` | `POST /calls/:id/join` → 503 `LIVEKIT_NOT_CONFIGURED`. No call carries media. |
| 9 | **Payment provider** | Provider account + keys + webhooks | No checkout, renewal, cancellation, refund, or billing tests. Plans are quota dimensions only, no prices. |
| 10 | **E2EE audit / client crypto** | Client-side libsignal integration + external audit (per `TESTING_STRATEGY.md`) | No encrypted session has ever been demonstrated. `libsignal-client` cannot currently be imported by the Nest app (ESM/`import.meta` vs ts-jest CommonJS). |
| 11 | **`npm audit`** | Registry policy permitting the audit endpoint | **Blocked by a registry-proxy 403** (`POST https://registry.npmjs.org/-/npm/v1/security/audits/quick` — `policy_denied`, policy `zz_managed_internal_spaces_package_registries`). Installs work; the audit endpoint does not. **Dependency vulnerabilities are unknown, not zero.** Retry on a host whose registry policy permits audits. |
| 12 | **Timed-out approvals (open)** | User/parent-agent decision | (a) `apt-get install postgresql redis-server` approval timed out unanswered (Phase 3–4). (b) `flutter doctor` approval timed out unanswered; `flutter doctor -v` had hung ~33 min and was killed — **do not re-run `flutter doctor` without a fresh decision**. (c) A second approval (killing a hung `flutter pub get`) also timed out unanswered. (d) An `npm install` approval timed out unanswered in Phase 1 (the install itself completed). None of these were re-triggered. |
| 13 | **iOS / App Store distribution** | Apple Developer Program membership, APNs certs, macOS + Xcode | Not started. Also required for APNs in production. |
| 14 | **Google Play distribution** | Google Play developer account | Not started. |
| 15 | **Production domain + TLS** | Domain, automated TLS renewal | Not started. |

---

## 8. Corrections to prior reports found while verifying

These are discrepancies between earlier records and what this delivery verified. They are recorded here so no one repeats the stale claim.

1. **`mobile/BUILD_STATUS.md` header — "Flutter/Dart SDK NOT installed" was stale.** Flutter 3.24.5 is installed at `/home/hatch/flutter` (verified: `flutter --version`). **Fixed in this delivery** (header line corrected, dated note added).
2. **`mobile/BUILD_STATUS.md` gap 5 — "2FA is not implemented in the backend" was stale.** TOTP 2FA was implemented and tested in Phase 9–10 (`backend/src/auth/two-factor.service.ts`, 9 tests; verified by reading the file). **Fixed in this delivery** (gap item corrected, dated note added, in-memory caveat recorded).
3. **Mobile Dart file count — "40 Dart files" is now 43.** The scaffold has 43 Dart files under `lib/` (~6,772 lines): 40 hand-written + 3 generated `lib/l10n/gen/` files. Not an error in the original count (the generated files did not exist then); recorded so the number is not quoted as 40.
4. **`mobile/BUILD_STATUS.md` still contains other stale Phase 1 statements that were NOT fixed here** (out of scope for this delivery's two reconciliations): the "Known compile risks" section says `flutter analyze` was never run (it has now been run — 0 errors, verified above) and the Verdict says "nobody on this VM has compiled it" / "passes analysis" is unproven (analysis is now proven; compilation is still unproven). A future pass should reconcile those sections rather than quoting them.
5. **`FEATURE_MATRIX.md` "179 rows" could not be independently reproduced** by a simple line count (see §1 caveat). The counts are cited from the matrix itself. The breakdown sums correctly (9 + 26 + 52 + 64 + 28 = 179).
6. **Phase 1 memory note vs current state:** the curated memory says "Phase 1 is a foundation only… no APK (Flutter app not compiled…)" — that remains true. It also says "end-to-end encryption, calls, notifications and billing are design only" — still true for E2EE/calls/push/billing, with the nuance that call *state machine* and notification *list/preferences* are now implemented and tested while media delivery remains blocked (503s).

---

## 9. What to do next (in order)

1. **Get the APK built on a suitable host** (§6): a machine outside this sandbox (or a proxy fix for Java TLS to `plugins.gradle.org` / `repo.maven.apache.org`) with ~2 GiB free RAM, then `flutter build apk --debug` and `--release`. Decide the three timed-out approvals (§7 #12) first if the build is attempted on this VM again.
2. **Bring up the live stack:** Docker host → `docker compose up --build` → `npm run migrate` → `DATABASE_URL=… REDIS_URL=… npm test` (runs the 2 skipped integration suites) → verify `/health` reports `db: ok, redis: ok`. This is the single highest-value verification: it converts the largest block of "implemented but untested against a live service" into verified.
3. **Add the missing Postgres tables** (`user_two_factor`, `communities`, `channels`, `message_deliveries`, `audit_logs`, `calls`) per `migrations/MIGRATION_NOTE_002.md` and the DDL notes in `two-factor.service.ts` / `E2EE_DESIGN.md`, and swap the in-memory stores for Postgres implementations — starting with 2FA, whose enrolment is currently lost on restart.
4. **Configure one AI provider key** in a staging environment and make the first live `POST /ai/chat` call; confirm quota/usage accounting end-to-end.
5. **LiveKit + push:** stand up a LiveKit server and Firebase/APNs credentials; implement the `LiveKitTokenIssuer` and push providers behind the existing 503 boundaries; verify a real call and a real push.
6. **E2EE:** resolve the libsignal ESM import problem (or move client crypto to the Flutter client with `libsignal` bindings), demonstrate an encrypted session between two test accounts, then commission the external audit required by `TESTING_STRATEGY.md`. Until then, never claim messages are end-to-end encrypted.
7. **Run `npm audit`** on a host whose registry policy permits it; record vulnerability counts.
8. **Reconcile the remaining stale sections** of `mobile/BUILD_STATUS.md` (see §8 #4) and re-verify `FEATURE_MATRIX.md` row counts with the matrix author.
9. **Mobile runtime verification:** once an APK exists, run the app against a live backend, fix the known wiring gaps (router auth state, AI repository stub, Bearer interceptor, theme/locale wiring), and add the first automated tests (currently zero).

---

## 10. Sources for every claim above

- `backend/BUILD_STATUS.md` — per-phase build records (Phases 1–10), including exact test counts per wave and the `npm audit` 403.
- `mobile/BUILD_STATUS.md` — Flutter toolchain, `pub get`/`analyze`/`gen-l10n` results, the 10-attempt APK failure history, and the Java `HttpURLConnection` repro proving the proxy root cause.
- `docs/FEATURE_MATRIX.md` v0.2 and `docs/ROADMAP.md` v0.2 — status counts and phase statuses.
- Commands run for this delivery (§1): `npm test`, `npm run build`, `flutter --version`, `flutter analyze`, `flutter test`, `find … -name '*.apk'`, file reads of `two-factor.service.ts`, `.env.example` files, `docker-compose.yml`, and the project tree.
- `backend/src/auth/two-factor.service.ts` — read directly to confirm the 2FA implementation before correcting the stale mobile note.

---

## 11. Free-tier addendum (2026-12-01)

Zero-budget work: the AI gateway now routes free models, and the
setup guide + APK workflow are delivered. No accounts were created,
no keys exist, no live AI call was made, and no weights were
downloaded.

### What changed

- **Free-tier chain wired** (`backend/src/ai/free-tier.ts`,
  `ai-gateway.service.ts`): Groq `openai/gpt-oss-120b` primary
  (Arabic chats start on Groq `qwen/qwen3.8-27b`), Gemini
  `gemini-3.8-flash` fallback, OpenRouter `openrouter/free`
  emergency. New endpoints `POST /ai/chat/free`,
  `POST /ai/stream/free`, `GET /ai/free-tier`. Per-user daily
  request cap (default 50, env `AI_FREE_TIER_DAILY_REQUESTS`),
  history truncation (default 8,000 prompt tokens), per-provider
  circuit breaker (3 failures → 60 s cooldown). Missing keys are
  skipped, 429/5xx fail over, and with nothing configured the
  gateway throws a clear error naming the env vars — never a fake
  reply.
- **New adapters** (`backend/src/ai/providers/`): `GroqAdapter`
  and `OpenRouterAdapter` (thin configs over the OpenAI-compatible
  adapter — no duplicated HTTP logic); `OllamaAdapter` for local
  self-hosted models (`OLLAMA_BASE_URL`, default
  `http://localhost:11434`, no key). `CompatibleAdapter` gained an
  optional config (name / base URL / key env var / model list /
  `requiresApiKey: false` for local servers).
- **Gemini fixes:** `gemini-3.8-flash` added to the catalogue
  (free-tier fallback, price 0); the adapter now accepts
  `GOOGLE_GEMINI_API_KEY` as well as `GEMINI_API_KEY` — previously
  `.env.example` named the former while the adapter read the
  latter. Defaults changed to the free tier:
  `AI_DEFAULT_PROVIDER=groq`, `AI_DEFAULT_MODEL=openai/gpt-oss-120b`.
- **Open-source registry** (`backend/src/ai/open-source-models.ts`,
  13 models, all `verifiedLive: false`): Qwen3/Qwen3.8-27b
  (Apache 2.0), gpt-oss-20b/120b (Apache 2.0), DeepSeek V4 /
  V4.1-Flash (MIT), Gemma 3 12B/27B, Mistral Small 3.1
  (Apache 2.0), Devstral (Apache 2.0, coding agent), Phi-4-mini
  (MIT, 3.8B), GLM-5.3-Flash (MIT) — each with licence, access
  route (Groq / OpenRouter free / Ollama / compatible host) and
  best use. GitHub = code/tools, Hugging Face Hub = weights.
  Hugging Face Inference Providers is documented as NOT a free
  hosted API (HTTP 402 on free accounts since autumn 2026) —
  download source for self-hosting only.
- **Docs:** `docs/FREE_TIER_SETUP.md` — step-by-step guide for
  Ibrahim to create each free account himself (Groq, Google AI
  Studio, OpenRouter, Render, Neon, Upstash, Firebase, LiveKit,
  GitHub), the full env set, the Render + Neon + Upstash deploy
  checklist, Ollama hardware notes (qwen3:8b ~5 GB RAM,
  qwen3:14b ~9 GB), and what must never be shared in chat.
- **APK workflow:** `.github/workflows/android-apk.yml` — Flutter
  3.24.5 + JDK 17 on GitHub's free runners, `flutter build apk
  --debug`, artifact upload. Not run here (see §6); for a public
  repo the runners are free.

### Verification (2026-12-01, this VM)

- `npm test` in `backend/`: **26 suites passed, 2 skipped,
  162 tests passed, 6 skipped, 0 failures** (was 25 / 138 before
  this work; +5 new free-tier/open-source tests, +1 suite
  `free-tier.spec.ts` counted in the 26).
- `npm run build`: succeeds (exit 0).
- **No live AI call tested** — no keys exist. First live call is
  checklist item §5 of `docs/FREE_TIER_SETUP.md`.

### What still needs Ibrahim (no keys, no accounts created)

1. `GROQ_API_KEY` — Groq console (free, no card). Primary.
2. `GEMINI_API_KEY` — Google AI Studio (free). Fallback.
3. `OPENROUTER_API_KEY` — OpenRouter (free). Emergency.
4. Render account (free) + Neon Postgres (free) + Upstash Redis
   (free) — for a live backend. Firebase (free) for push,
   LiveKit Cloud (free tier) for calls.
5. GitHub public repo — for the free APK workflow.
6. Optional, local only: install Ollama and pull a model
   (`ollama pull qwen3:8b`) for private local AI — needs ~5 GB
   RAM; not multi-user hosting.

Keys must be given via the secure vault / Render secret store,
never in chat. The parent agent was also told: Ibrahim asked
Muse to create the accounts and generate the keys for him — that
was NOT done, because account creation needs his own email /
Google / GitHub identity and cannot be done on his behalf from
here. The guide above is the path instead.

## 12. Council proposals addendum (2026-12-02)

All three proposals from the first live Agent Council debate
(`docs/COUNCIL_DEBATE_2026-12-02.md`) were approved by Ibrahim and
implemented. Full detail: `docs/COUNCIL_PROPOSALS_IMPLEMENTATION.md`.

- **Search:** Arabic normalisation (hamza/alef unification, diacritics
  stripped) in backend + Flutter; ranked search (exact first, trigram
  similarity fallback); migration `002_search_trgm.sql` written but
  NOT applied to any live Postgres; Flutter instant suggestions +
  60 s result cache + recent searches.
- **Chat UI:** Cairo (primary) + Tajawal fonts now BUNDLED in the app
  (assets/fonts/, OFL); fixed bubble colours by message type; fixed
  high-contrast status corner; RTL own bubbles right.
- **Voice-to-text:** recording (`record`) + playback (`just_audio`)
  wired in the chat screen; `POST /ai/transcribe` via Groq Whisper
  (`whisper-large-v3-turbo`, model id research-based, never live-called);
  dialect registry covering Levantine, Egyptian, Gulf, Iraqi, Yemeni,
  Sudanese, Maghrebi + MSA + Auto, and English **en-GB (British)** +
  en-US; output style As-spoken vs Convert-to-MSA (labelled, original
  kept). Whisper has one Arabic model — the dialect tag is a hint, not
  a model switch; Maghrebi/deep dialects are hardest.

Verification 2026-12-02: backend `npm test` 31 suites passed, 2
skipped, **193 tests passed, 6 skipped, 0 failures**; `npm run build`
clean; Flutter `flutter analyze` **0 errors, 9 issues** (pre-existing);
`flutter test` 4/4 passed.

Still NOT done: no live Whisper call; no live Postgres query for the
ranked search; no on-device recording/playback QA (no APK); voice
notes play on the recording device only until the S3 media-upload flow
lands; on-device Whisper (privacy) is a future option — audio
currently goes to Groq.

---

## §13 — Rename: NEXORA → BlablaX (2026-12-02)

The project was renamed from NEXORA to **BlablaX** (display name exactly "BlablaX" — capital B, lowercase "labla", capital X) after discovering the NEXORA name is already used by an existing messenger app on Google Play (Nexora Messenger) and other AI-messaging products.

- Display name: BlablaX; Android package id: `com.blablax.blablax`; Dart package: `blablax` (imports `package:blablax/...`); identifiers renamed (e.g. `BlablaXApp`, `BlablaXColors`, `BlablaXSpace`); GitHub workflow artifact: `blablax-debug-apk`; Arabic app name: بلابلاكس.
- The project directory itself (`~/workspace/nexora/`) was intentionally left unchanged.
- Historical note: the council debate transcript (docs/COUNCIL_DEBATE_2026-12-02.md) was written under the old name; its content is unchanged apart from the brand name.
