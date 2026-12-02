# BlablaX

> **Renamed 2026-12-02:** formerly **NEXORA** — renamed to **BlablaX** because the NEXORA name is already used by an existing messenger app and other AI-messaging products.

A cross-platform AI messaging ecosystem: Android, iOS and web clients
(Flutter), a NestJS/TypeScript backend API, and an admin dashboard —
with an AI gateway (multi-provider chat, streaming, agents) on top.

> **Honest status — read first.** This repo is a **Phase 1–2 foundation,
> not a production system.** The backend boots and its unit tests pass;
> the Flutter app has **never been compiled** on this machine (no Flutter
> SDK here). Services use labelled in-memory stores; there is no live
> Postgres persistence, no E2EE, no WebRTC, no push notifications, and
> no billing yet. Do not claim otherwise. See
> [`backend/BUILD_STATUS.md`](backend/BUILD_STATUS.md) and
> [`mobile/BUILD_STATUS.md`](mobile/BUILD_STATUS.md) for the exact
> verification record, and [`docs/`](docs/) for the design specs.

## Layout

```
blablax/
├── backend/        NestJS 11 + TypeScript API (PostgreSQL/Redis via env;
│                   in-memory fallbacks, labelled, until Postgres lands)
│   ├── src/
│   │   ├── ai/             AI Gateway + Agent Runtime (canonical module)
│   │   │                   — provider adapters (OpenAI, Anthropic, Gemini,
│   │   │                   OpenAI-compatible), model registry, quota,
│   │   │                   rate limiting, usage tracking, agent runtime
│   │   ├── auth/ users/ conversations/ messages/ media/ realtime/ admin/
│   │   ├── health/ database/ config/ common/
│   │   └── main.ts         (global prefix /api/v1, Swagger at /api/docs)
│   ├── migrations/         001_init.sql — schema target (not yet applied
│   │                       by the services; see BUILD_STATUS.md)
│   ├── docker-compose.yml  postgres:16 + redis:7 + minio + backend
│   └── BUILD_STATUS.md     what was verified, exact test/build results
├── mobile/         Flutter app (Android, iOS, web) — scaffold, uncompiled
├── docs/           Design specifications (Phase 1): PRD, architecture,
│                   API spec, database schema, AI gateway, agent runtime,
│                   security, testing strategy, roadmap, feature matrix.
│                   Documentation only — a doc is not evidence a feature
│                   is implemented.
└── .github/workflows/ci.yml   backend CI (Node 22); Flutter steps are
                               explicitly skipped — no Flutter SDK in CI
                               yet (see the workflow file).
```

## Backend — run

```bash
cd backend
cp .env.example .env   # then set strong JWT secrets; never commit .env
npm install
npm run build
npm start              # or: npm run start:dev
npm test               # Jest unit tests
```

API: `http://localhost:3000/api/v1` — Swagger: `http://localhost:3000/api/docs`

Docker (full local stack — **not** run on this VM; Docker is not
installed here):

```bash
cd backend
docker compose up --build   # postgres + redis + minio + backend on :3000
```

## Mobile — run (requires the Flutter SDK; not verified here)

```bash
cd mobile
flutter pub get
flutter analyze
flutter test
flutter run                 # Android emulator / iOS simulator / Chrome
flutter run -d chrome --dart-define BLABLAX_API_URL=http://localhost:3000
```

See [`mobile/README.md`](mobile/README.md) for the full quick start and
environment keys.

## AI Gateway — what is real

`backend/src/ai/` is the single canonical AI module, wired into the app
(`AiModule` in `app.module.ts`). It serves:

- `POST /api/v1/ai/chat` — non-streaming chat completion
- `POST /api/v1/ai/stream` — SSE streaming chat completion
- `GET  /api/v1/ai/models` — models the gateway can serve
- `GET  /api/v1/ai/usage` — caller's usage summary
- `GET  /api/v1/ai/health` — provider health

Routing, failover, quota pre-checks, per-user rate limiting, usage
recording and the E2EE boundary (E2EE content is refused unless the user
explicitly authorised AI access for that conversation) are implemented
and unit-tested with mocked providers. **No live provider call is ever
made without a provider API key, and no key is committed**: with no key
configured the gateway refuses clearly (`ProviderKeyMissingError`)
instead of faking a reply.

Two honest limitations:

- **Auth on `/ai/*` is a placeholder, not real auth.**
  `AiAuthGuardPlaceholder` only rejects requests with no `req.user`
  attached; it does not validate any token, and nothing in the app
  populates `req.user` for AI routes today — so `/ai/*` currently
  returns 401 for every request until the placeholder is replaced with
  the real `JwtAuthGuard` (`src/common/guards/jwt-auth.guard.ts`) plus
  a `sub` → `id` mapping and plan loading. Do not present AI endpoints
  as authenticated until that lands.
- **Usage data is in-memory** (`InMemoryUsageStore`): it is lost on
  restart and is not durable billing data. The Postgres `ai_usage`
  table is the production target.

## Docs

Start with [`docs/PRD.md`](docs/PRD.md), then
[`docs/ARCHITECTURE.md`](docs/ARCHITECTURE.md),
[`docs/API_SPEC.md`](docs/API_SPEC.md),
[`docs/AI_GATEWAY.md`](docs/AI_GATEWAY.md) and
[`docs/AGENT_RUNTIME.md`](docs/AGENT_RUNTIME.md).
[`docs/FEATURE_MATRIX.md`](docs/FEATURE_MATRIX.md) and
[`docs/ROADMAP.md`](docs/ROADMAP.md) track what is done vs. planned.

## Phase status

| Phase | Status |
|---|---|
| Phase 1 — docs + backend skeleton + mobile scaffold | Done (see the per-area `BUILD_STATUS.md` files) |
| Phase 2 — foundations: single canonical AI module wired in, repo hygiene, CI | In progress — this work |
| Postgres persistence, Redis presence/queue, real AI auth, live provider integration tests, Flutter compile | Not started |

## Contributing / safety rules

- Never commit `.env`, provider API keys, or JWT secrets. Keys live in
  environment variables on the backend only — never in a client build.
- Never present a scaffold, a doc, or an uncompiled app as a working
  feature. If a claim is in a `BUILD_STATUS.md`, it was measured; if it
  is not, it was not.
- E2EE plaintext is never sent to an AI provider without explicit,
  per-conversation user authorisation. The gateway enforces this.
