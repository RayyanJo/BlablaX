# BlablaX Backend — Phases 1–10

NestJS 11 + TypeScript backend for the BlablaX messaging + AI ecosystem.
**Honest status: this is a runnable backend through Phase 10, not a production system.**

## What is real here
- NestJS app boots, serves `GET /api/v1/health`, Swagger at `/api/docs`.
- Auth: register/login, JWT access (15 min) + rotating refresh tokens (7 d), session list/revoke, bcryptjs hashing. **2FA is implemented (Phase 9–10, TOTP via `otplib` in `src/auth/two-factor.service.ts`):** setup returns secret + `otpauth://` URI + 10 single-use bcrypt-hashed recovery codes (shown once), confirm-with-code enables, verify/disable with step-up code, 5 failures → 15-min lockout; login on a 2FA account returns 401 `TWO_FACTOR_REQUIRED` with no tokens. Covered by `src/auth/two-factor.spec.ts` (9 tests). Caveat: 2FA state is **in-memory only** (no `user_two_factor` table yet; DDL proposed in the service header), and TOTP secrets are AES-256-GCM-encrypted with an env key (`TWO_FACTOR_ENCRYPTION_KEY`) — no KMS on this VM.
- Users: profile, privacy settings, block/report (Postgres when `DATABASE_URL` is set, in-memory fallback otherwise).
- Conversations: DM/group/channel, participants/roles (Postgres / in-memory fallback).
- Messages: send/list/edit (sender only)/soft-delete/read receipts; offline queue drained on WebSocket reconnect (Redis when `REDIS_URL` is set, in-memory fallback otherwise).
- Media: type/size validation + real S3 presigned PUT URLs **only when S3 credentials are configured**; otherwise a clear config error (no fake signed URL). Asset metadata is recorded in `media_assets` (Postgres / in-memory fallback). Upload flow: `POST /media/presign` → client PUTs the file to the presigned URL → `POST /media/:id/complete` flips the asset `uploading` → `ready` (owner-checked, idempotent). See "Media upload flow" below.
- Communities & channels: create/list communities, add members (owner/admin only), create/list channels inside a community, channel membership/roles, posting to a channel reusing the messages service. Community/channel metadata is in-memory until the migration in `migrations/MIGRATION_NOTE_002.md` lands; channel conversations + messages are durable (Postgres / in-memory fallback).
- Message search: `GET /messages/search?q=...`, scoped to conversations the caller participates in (Pg ILIKE, in-memory substring filter). Read receipts: per-participant sent → delivered → read (`GET /conversations/:id/messages/:messageId/receipts`); the durable read signal is `messages.read_by`, the breakdown is in-memory until the `message_deliveries` migration lands.
- Realtime: Socket.IO gateway, JWT handshake auth, `conversation:<id>` rooms, presence, typing, offline-queue drain. Presence is Redis-backed when `REDIS_URL` is set, in-memory fallback otherwise. **Tested (Phase 9–10):** `src/realtime/realtime.gateway.spec.ts` + `src/realtime/realtime.gateway.e2e.spec.ts` — 16 tests total, including live WebSocket e2e over a real `socket.io-client` (handshake rejection, room join + typing over the wire, offline queue delivered on reconnect exactly once).
- AI Gateway: full gateway in `src/ai/` (provider adapters for OpenAI/Anthropic/Gemini/OpenAI-compatible, routing + failover, quota, rate limiting, usage tracking, agent runtime) — wired into the app as `AiModule`. **No live provider call is made without a key**: with no provider key configured it refuses clearly instead of faking a reply. `/ai/*` auth is the **real JWT guard** (`AiAuthGuard`: verifies the token, maps JWT `sub` → user id, loads the caller's plan from the users repository). Quota errors return **429** with a clear message. Plans (Free/Plus/Pro/Business/Enterprise) are quota dimensions only — no prices anywhere (`src/subscriptions/plans.ts`).
- Agents: HTTP CRUD (`/agents`, owner-scoped) + single-step execution (`POST /agents/:id/run`) with the approval flow for sensitive tools (single-use, 15-min approvals; `.../approvals/:approvalId/approve|deny`). Unwired tools refuse clearly instead of faking results. RAG is **design-only** — see `src/ai/RAG_DESIGN.md` (needs an embeddings provider + pgvector; no code).
- Admin: RBAC (`admin`/`moderator` via `RolesGuard`), user list/search, ban/unban, plan change, reports list/resolve, AI usage totals, stats, system health, audit-log listing (admin actions + agent runtime; **in-memory store, not a durable compliance record** — see `src/admin/audit.service.ts`). **Tested (Phase 5–8):** `src/admin/admin-rbac.spec.ts` (401 unauthenticated, 403 non-admin, admin/moderator flows).
- Security hardening & observability (Phase 9–10): helmet headers, CORS allow-list, 1 MB body limits, global rate-limit backstop (600 req/min/IP) plus per-route auth/AI guards, security-audit entries merged into `GET /admin/audit-log`; in-process metrics at `GET /admin/metrics` (admin-only), `GET /health/live` and `GET /health/ready`. Covered by `src/common/security/security.spec.ts` (9 tests) and `src/common/observability/metrics.spec.ts` (4 tests).
- Calls & push (Phase 9–10, partial — see "What is NOT real yet"): call state machine (`POST /calls`, join/leave/end) and in-app notification list/preferences/device registration work, but call media and push delivery do not — `POST /calls/:id/join` returns 503 `LIVEKIT_NOT_CONFIGURED` and `POST /notifications/send-test` returns 503 `PUSH_NOT_CONFIGURED`. E2EE is **design-only**: the server stores/distributes only public key bundles (`src/e2ee/`); no message is end-to-end encrypted.

## Persistence (Phase 3–4)

The backend has **two persistence modes**, selected once at boot from env:

| Mode | When | What persists |
|---|---|---|
| **Postgres + Redis** | `DATABASE_URL` and `REDIS_URL` are set | Users, conversations, messages, sessions, media metadata (`media_assets`, `attachments`), AI usage (`ai_usage`) in Postgres; presence + offline queue in Redis (survives a backend restart). |
| **In-memory fallback** | env not set | Same APIs, same behaviour — but **all data is lost on restart**, presence is process-local, and the offline queue does not survive a restart. Boot logs a loud `PERSISTENCE WARNING` for each missing variable. |

```bash
# Apply the schema to a Postgres (fails clearly, exit 1, if DATABASE_URL is unset/unreachable):
DATABASE_URL=postgres://blablax:<password>@localhost:5432/blablax npm run migrate
# or: docker compose up --build   (applies migrations/001_init.sql on first start)
npm test           # unit tests run with no DB; integration suites skip cleanly
DATABASE_URL=... REDIS_URL=... npm test   # integration suites run against the live services
```

`GET /api/v1/health` reports the truth and nothing else: `db: "ok"` only when
a real `SELECT 1` succeeds (otherwise `"unreachable"`), and `redis: "ok"` only
on a real `PONG` (`"not_configured"` when `REDIS_URL` is unset,
`"unreachable"` when Redis does not answer). Full availability record,
schema divergences and remaining gaps: `BUILD_STATUS.md` (Phase 3–4).

## What is NOT real yet (do not claim otherwise)
- **No live Postgres/Redis was available on the build VM**, so the Postgres
  repositories, the Redis presence/queue stores, `npm run migrate` against a
  real database, and the compose stack are **implemented but untested against
  live services here** — the integration suites that cover them skip cleanly
  on this VM. Run them on a machine with Postgres/Redis (or `docker compose up`).
- No E2E encryption (design + public-key-bundle scaffolding only — messages are **not** end-to-end encrypted), no FCM/APNs push delivery (send-test returns 503 `PUSH_NOT_CONFIGURED`), no WebRTC/LiveKit media (call join returns 503 `LIVEKIT_NOT_CONFIGURED`), no Flutter/iOS/web clients, no billing. No live S3 was available on this VM either (presigned URLs only when S3 credentials are configured).
- 2FA **is** implemented (see above) but its state is in-memory only until the `user_two_factor` table lands. The audit log is in-memory only (lost on restart) until the `audit_logs` migration in `migrations/MIGRATION_NOTE_002.md` lands. Communities/channels metadata and message-delivery breakdowns are likewise in-memory until then; RAG is design-only. `npm audit` is blocked by the registry proxy on this VM, so dependency vulnerabilities are unknown, not zero.

## Run
```bash
cp .env.example .env   # then set strong JWT secrets
npm install
npm run build
npm start              # or: npm run start:dev
npm test               # Jest unit tests
```
API: `http://localhost:3000/api/v1` — Swagger: `http://localhost:3000/api/docs`

## Docker (full local stack)
```bash
docker compose up --build   # postgres + redis + minio + backend on :3000
# MinIO console: http://localhost:9001 (minioadmin/minioadmin — dev only)
```
Docker is **not installed on the build VM used for this scaffold**, so the compose stack was not run here; see `BUILD_STATUS.md`.

## Media upload flow (Phase 5–8)

```
1. POST /api/v1/media/presign   { filename, contentType, sizeBytes }
   → 200 { mediaId, s3Key, uploadUrl, expiresInSeconds: 900, bucket }
        (400 "S3 storage is not configured" when no S3 credentials are
         set — never a fake signed URL. The asset row is created with
         status `uploading` before the URL is handed out, so no upload
         URL exists for an untracked object.)
2. Client PUTs the file bytes to `uploadUrl` (S3/MinIO, 15-min expiry).
3. POST /api/v1/media/:id/complete   (mediaId from step 1)
   → 200 asset with status `ready` (403 when the asset belongs to
      another user, 404 when it does not exist, 400 when it is
      `failed`/`deleted`; completing an already-`ready` asset is
      idempotent).
4. The asset id can then be attached to a message (`mediaId` field).
   GET /api/v1/media/:id and GET /api/v1/media list the caller's assets.
```

## Project layout
```
src/
  main.ts  app.module.ts  config/  database/  health/
  common/{guards,filters,interceptors,decorators,logger}
  auth/ users/ conversations/ messages/ media/ realtime/ ai/ admin/
  ai/ = canonical AI Gateway + Agent Runtime (the old thin `ai-gateway/`
  interface module was merged into it and deleted in Phase 2)
migrations/001_init.sql
```

## Feature completion (Phases 2–10)

Overall counts from `docs/FEATURE_MATRIX.md` (v0.2, 179 rows total): **9 Implemented and tested** (the 9 Phase 1 documentation deliverables only, in the document sense — no runtime feature carries that status), **26 Implemented but not fully tested**, **52 Partially implemented**, **64 Not implemented**, **28 Not implemented; Blocked by external credentials or infrastructure**. The per-feature table below is the backend summary; the matrix is the authoritative count — it was not re-counted here.

| Feature | Status |
|---|---|
| Auth JWT + refresh rotation | Implemented and tested (unit) |
| 2FA (TOTP + recovery codes + lockout) | Implemented, tested (`two-factor.spec.ts`, 9 tests); **in-memory only**, no KMS |
| Users/block/report | Implemented, unit-tested (Postgres repo + in-memory fallback; live-DB integration untested here) |
| Conversations | Implemented, unit-tested (Postgres repo + in-memory fallback; live-DB integration untested here) |
| Messages + offline queue | Implemented, unit-tested (Postgres repo + Redis/in-memory queue; live integration untested here) |
| Message search + read receipts | Implemented, tested (`messages-search-receipts.spec.ts`); search is substring ILIKE, delivery breakdown in-memory |
| Communities & channels | Implemented, tested (`communities.spec.ts`); community/channel metadata in-memory only |
| Media presign + upload-complete | Implemented, unit-tested; live S3 untested here; metadata recorded in `media_assets` |
| Realtime gateway | Implemented, **tested — 16 tests** (`realtime.gateway.spec.ts` + live WS `realtime.gateway.e2e.spec.ts`) |
| AI gateway | Implemented, **tested** — full `src/ai/` module wired into `AppModule`, real `AiAuthGuard` (JWT) + plan-based quota (429), streaming, failover, usage tracking; **no live provider call without a key** |
| Agents (CRUD + single-step run + approvals) | Implemented, tested (`agent-runtime.spec.ts`, `agents.controller.spec.ts`); single-step only, unwired tools refuse clearly |
| Admin RBAC | Implemented, **tested** (`admin-rbac.spec.ts`: 401/403 + admin flows) |
| Security hardening + observability | Implemented, tested (`security.spec.ts` 9 tests, `metrics.spec.ts` 4 tests); rate limits in-memory per-process, metrics in-process only |
| Postgres persistence | **Implemented (Phase 3–4)** — repositories + `npm run migrate`; **live Postgres unavailable on this VM, so the Pg path is untested against a real database here** (integration suites skip) |
| Redis presence/queue | **Implemented (Phase 3–4)** — same caveat: **live Redis unavailable on this VM, integration suites skip** |
| E2EE | **Design-only** — public key-bundle store/distribution only (`e2ee.spec.ts`, 10 tests); messages are **not** end-to-end encrypted; libsignal verified standalone, not imported by the app |
| Calls (LiveKit) | **Partially implemented** — state machine tested (`calls.spec.ts`, 7 tests); join returns 503 `LIVEKIT_NOT_CONFIGURED`, no media |
| Push notifications | **Partially implemented** — list/preferences/device registration tested (`notifications.spec.ts`, 6 tests); delivery returns 503 `PUSH_NOT_CONFIGURED`, no FCM/APNs SDK |
| RAG / billing / clients | **Not implemented** (RAG design-only; no billing; no Flutter/iOS/web clients) |

Latest verification (2026-12-01, re-run for this reconciliation): `npm test` — **25 suites passed, 2 skipped, 138 tests passed, 6 skipped, 0 failures** (the 2 skipped suites / 6 skipped tests are the live-Postgres/Redis integration suites). Full per-phase evidence: `BUILD_STATUS.md`.
