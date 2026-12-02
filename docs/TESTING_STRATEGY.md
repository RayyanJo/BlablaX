# BlablaX — Testing Strategy

| Field | Value |
|---|---|
| **Version** | v0.1 — Phase 1 |
| **Date** | 2026-12-01 |
| **Status** | **Strategy only — no test suite exists under this strategy yet. Nothing in this document claims a test has been written, run, or passed.** |
| **Scope** | Backend (NestJS), Flutter mobile + web clients, Flutter web admin dashboard, realtime (Socket.IO), media (S3), calls (LiveKit), push (FCM/APNs), AI Gateway and agents, E2EE (Signal Protocol / libsignal) |
| **Audience** | Backend, Flutter, QA, DevOps/SRE, security reviewers, product owners |
| **Owner** | QA automation (owner to be confirmed at Phase 2 kick-off — see §19) |

> **Read this first — honesty statement.** Phase 1 is documentation only. Every test, target, gate, scenario, and matrix in this document is **planned, not performed**. Coverage percentages are **targets, not achieved values**; load numbers are **targets, not measured results**; security scans are **planned, not done**. There is no coverage baseline, no pass rate, and no CI test run to cite, and none is implied anywhere below.
>
> One factual note, so this document does not over-claim in the other direction: the Phase 1 backend skeleton ships a small number of illustrative `*.spec.ts` files under `backend/src/` (auth, users, conversations, messages, media). Those files are **scaffolding, not a test suite**. They have not been executed, reviewed, or counted under this strategy, they satisfy no quality gate, and they contribute **0%** to any coverage target until they are reviewed, expanded to the standards in §4–§5, and executed in CI. Do not quote them as evidence of testing.

---

## Contents

1. [Purpose, Scope & Non-Goals](#1-purpose-scope--non-goals)
2. [Related Documents](#2-related-documents)
3. [Testing Principles](#3-testing-principles)
4. [Test Pyramid & Coverage Targets](#4-test-pyramid--coverage-targets)
5. [Quality Gates — What Blocks Merge / Release](#5-quality-gates--what-blocks-merge--release)
6. [Unit Tests](#6-unit-tests)
7. [Integration Tests](#7-integration-tests)
8. [End-to-End (E2E) Tests](#8-end-to-end-e2e-tests)
9. [Realtime Tests (Socket.IO)](#9-realtime-tests-socketio)
10. [End-to-End Encryption (E2EE) Tests](#10-end-to-end-encryption-e2ee-tests)
11. [AI / Agent Tests](#11-ai--agent-tests)
12. [Security Tests](#12-security-tests)
13. [Load & Performance Tests](#13-load--performance-tests)
14. [Accessibility & Internationalisation (i18n) Tests](#14-accessibility--internationalisation-i18n-tests)
15. [Test Data, Environments & Secrets](#15-test-data-environments--secrets)
16. [CI Pipeline](#16-ci-pipeline)
17. [Flakiness Policy](#17-flakiness-policy)
18. [Bug Triage, Severity & Release Criteria](#18-bug-triage-severity--release-criteria)
19. [Traceability to PRD Requirements](#19-traceability-to-prd-requirements)
20. [Ownership, Risks & Open Questions](#20-ownership-risks--open-questions)
21. [Glossary](#21-glossary)
22. [Revision History](#22-revision-history)

---

## 1. Purpose, Scope & Non-Goals

### 1.1 Purpose

This document defines **how BlablaX will be tested** — what kinds of tests exist, what each kind is allowed to prove, what must block a merge or a release, and how testing traces back to the product requirements. It is the single reference for test design decisions so that backend, Flutter, QA, and DevOps do not invent incompatible conventions per feature.

### 1.2 Scope — what this strategy covers

| Area | In scope |
|---|---|
| Backend | NestJS 11 / TypeScript 5.9 / Node 22 services, REST API, Socket.IO gateway, PostgreSQL 16 persistence, Redis 7.4 (cache, presence, queues, rate limiting), S3-compatible media storage, LiveKit call signalling, FCM/APNs push dispatch |
| Clients | Flutter (Dart) mobile (Android/iOS) and web; Flutter web admin dashboard |
| AI | Provider-independent AI Gateway (OpenAI, Anthropic Claude, Google Gemini, OpenAI-compatible self-hosted) and agents built on it |
| E2EE | Signal Protocol / libsignal key exchange, Double Ratchet, group sender keys, key verification — client-side cryptography and the server's handling of opaque key material |
| Cross-cutting | Security, load/performance, accessibility (WCAG 2.2 AA), Arabic/English localisation and RTL, test data, environments, CI, flakiness, triage, release criteria |

### 1.3 Non-goals — what this document does **not** do

- It does not contain test code, test cases in executable form, or a test plan for a single feature. Feature-level test plans are written per feature, against this strategy.
- It does not describe production monitoring, alerting, or incident response (see `ARCHITECTURE.md` / runbooks when they exist).
- It does not certify security, privacy, or compliance. Security testing (§12) is planned verification, not a certification or audit.
- It does not set product behaviour. Where a test and the PRD disagree, the PRD wins and the test is wrong until the PRD changes.

### 1.4 Shared baseline (fixed — do not invent a conflicting stack)

Backend: NestJS 11, TypeScript 5.9, Node 22, PostgreSQL 16, Redis 7.4, Socket.IO 4.8, S3 storage, LiveKit WebRTC, FCM/APNs, Docker Compose / Kubernetes. Client: Flutter (Dart) mobile + web, admin dashboard Flutter web. AI: provider-independent Gateway (OpenAI, Anthropic Claude, Google Gemini, OpenAI-compatible self-hosted). E2EE: Signal Protocol / libsignal.

Tool choices made by this strategy (binding decisions, §4–§13): **Jest** for backend unit/integration tests; **`flutter test`** for Flutter unit/widget tests; **Patrol** for Flutter E2E; **Testcontainers** (or an equivalent ephemeral-PostgreSQL harness) for database integration tests; **MinIO** as the S3 test double; **k6** for load/performance. Where a choice is provisional, it is labelled provisional.

---

## 2. Related Documents

All documents below live in `docs/` alongside this file and are Phase 1 companions. A cross-reference here is a reference to the **planned** document and its subject matter — not a claim that the referenced document is complete, or that the behaviour it describes is implemented or tested.

| Document | What this strategy takes from it |
|---|---|
| [PRD.md](./PRD.md) | Product requirements and `REQ-xxx` identifiers — the traceability source for §19. |
| [ARCHITECTURE.md](./ARCHITECTURE.md) | System boundaries, module map, data flow, realtime and call architecture — the basis for integration-test boundaries (§7) and the pyramid (§4). |
| [DATABASE_SCHEMA.md](./DATABASE_SCHEMA.md) | Tables, constraints, indexes, migrations — the basis for persistence and migration tests (§7.2). |
| [API_SPEC.md](./API_SPEC.md) | REST and Socket.IO contracts — the basis for contract and API integration tests (§7.1, §9). |
| [SECURITY.md](./SECURITY.md) | Threat model, auth/RBAC, E2EE and data-handling rules — the basis for §10 and §12. A test must never contradict `SECURITY.md`; a conflict is a defect in the test or in the security doc, to be raised, not silently resolved. |
| [ROADMAP.md](./ROADMAP.md) | Phase sequencing — when each test level is introduced (see §4.5). |
| [FEATURE_MATRIX.md](./FEATURE_MATRIX.md) | Feature × platform matrix — the basis for the E2E device/platform matrix (§8.5) and for deciding what is tested where. |

If a referenced document does not yet exist or a referenced section is missing, the test author must say so in the feature test plan and must not invent the requirement.

---

## 3. Testing Principles

These principles resolve disputes. In order of precedence:

1. **Honesty over coverage theatre.** A test that does not run in CI does not exist. A mocked integration is not an integration test. A target is not a result. Never report a target as achieved.
2. **Test the contract, not the implementation.** Tests assert observable behaviour (API responses, emitted events, persisted state, rendered UI) so refactors do not require test rewrites. Private-method and internal-structure assertions are a smell.
3. **The pyramid is a budget, not a suggestion.** Most defects should be caught by fast unit tests; integration tests prove the seams; E2E tests prove only the journeys that must work end to end (§4). An E2E test that duplicates a unit test is waste.
4. **No test may depend on a real external service.** No real AI provider, no real S3 bucket, no real FCM/APNs, no real LiveKit cloud, no production database. Test doubles are labelled as such (§6.4, §7.6, §11.2) and a test that silently calls a real provider is a defect.
5. **Determinism first.** A test must produce the same result on a developer laptop and in CI, on re-run, in any order, and in parallel. Time, randomness, network, and ordering are controlled (§6.5, §17).
6. **One assertion family per test; one reason to fail.** A failing test must name the broken behaviour. Tests that assert ten unrelated things hide the defect.
7. **E2EE plaintext never leaves the client in a test.** Server-side tests assert ciphertext opacity (§10.6). Any test that logs, stores, or asserts on E2EE plaintext outside an authorised client context is forbidden.
8. **Security tests are negative tests.** Every authorisation rule is tested from the *denied* side (§12.2). "User A can read their own message" is incomplete without "User B cannot read User A's message".
9. **Accessibility and localisation are not polish.** WCAG 2.2 AA and Arabic/English + RTL are release criteria (§14, §18.4), not post-release follow-ups.
10. **Flaky tests are removed, not retried into silence** (§17).
11. **Tests are code.** They are reviewed, linted, typed, and refactored like production code. Dead, skipped, or commented-out tests are deleted or tracked as work — never left as silent `skip`s.
12. **Traceability is maintained, not reconstructed.** Every integration/E2E test names the `REQ-xxx` it covers (§19). Untraced tests are orphans and are questioned at review.

---

## 4. Test Pyramid & Coverage Targets

### 4.1 The pyramid (planned shape)

```
                 ┌─────────────────────┐
                 │   E2E (Patrol / web)│  few, slow, high value
                 │  critical journeys  │
                 ├─────────────────────┤
                 │  Integration tests  │  API + DB + Redis + S3
                 │  Socket.IO, AI fakes│  + media + auth flows
                 ├─────────────────────┤
                 │  Unit tests (Jest / │  many, fast, deterministic
                 │  flutter test)      │  services, logic, widgets
                 └─────────────────────┘
        Manual / exploratory testing sits OUTSIDE the pyramid:
        it complements automation; it never substitutes for a gate.
```

Indicative planned proportions (targets for the suite shape, not measured values): **~70% unit / ~20% integration / ~10% E2E** by test count. The proportion is a guide for review, not a gate by itself — a suite at 50/40/10 that covers the right risks is better than a suite at 70/20/10 padded with trivial unit tests.

### 4.2 Coverage targets — TARGETS, not achieved values

No coverage has been measured. No baseline exists. The figures below are **targets to be reached incrementally** (see §4.5) and are enforced only once the CI coverage gate in §5 is switched on — which must not happen before the suite can plausibly meet it, or the gate will be disabled under pressure and never re-enabled.

| Area | Metric | Target |
|---|---|---|
| Backend — overall | Lines (Jest `--coverage`, `collectCoverageFrom: src/**/*.ts`) | **≥ 80%** |
| Backend — critical modules: `auth`, `messages`, `conversations`, `ai-gateway`, `realtime`, `media` (access control, token accounting, E2EE boundary checks) | Lines / branches | **≥ 90% lines, ≥ 85% branches** |
| Backend — `common` guards, interceptors, filters | Lines | **≥ 90%** |
| Flutter — business logic (repositories, providers/blocs, use-cases, parsers) | Lines | **≥ 70%** |
| Flutter — widgets | Widget-test coverage of screens in the critical journeys (§8.3) | **All critical-journey screens have at least one widget test** (count-based, not a % target) |
| E2EE crypto paths (client) | Lines | **100% of key-exchange, ratchet-step, and verification paths that are reachable in unit tests** — untestable paths must be documented as such, not excluded silently |
| AI Gateway adapters | Lines | **≥ 90%** (adapters are thin; the value is in error-mapping and failover, §11) |

**Coverage rules:**

- Coverage is measured on **production code only**. Test helpers, fakes, fixtures, generated code, and `main.ts` bootstrap are excluded from `collectCoverageFrom`.
- Coverage must never be gamed: no `/* istanbul ignore */` without a dated comment explaining why the line is unreachable in tests, and no exclusion of a module without QA-owner approval recorded in the PR.
- Coverage is a **floor, not a goal**. A module at 95% with no negative/authorization tests (§3.8) fails review. Branch coverage matters more than line coverage for guards, failover, and quota logic.
- **No coverage figure is reported externally** (to stakeholders, in release notes, or in docs) until CI has measured it at least once on the main branch.

### 4.3 What each level may and may not prove

| Level | May prove | May NOT prove |
|---|---|---|
| Unit | Pure logic, validation, mapping, state machines, error paths | That the API works, that the DB persists, that two services integrate |
| Integration | API + DB + Redis + S3 (MinIO) + Socket.IO behaviour against real infrastructure in containers | Real AI provider behaviour, real push delivery, real LiveKit media quality |
| E2E | A real user can complete a critical journey on a real build | Performance, security, or provider behaviour |
| Load (k6) | Throughput/latency under synthetic load against a staging-like environment | Correctness, or production capacity |
| Security | That a specific attack class is blocked in the tested configuration | That the system is "secure" in general |

### 4.4 Test layout (planned — to be created in Phase 2)

```
backend/
  src/<module>/*.spec.ts            # unit tests, co-located with source
  test/
    integration/*.spec.ts           # API + DB + Redis + S3 + Socket.IO
    e2e/                            # backend-driven E2E harness (Jest + supertest)
    helpers/                        # factories, fakes, containers setup
    fixtures/                       # seed data (synthetic only, §15)
mobile/ (Flutter)
  test/                             # flutter test — unit + widget
  integration_test/                 # Patrol E2E
  test_driver/  (only if Patrol requires it)
load/
  k6/*.js                           # k6 scenarios (§13)
```

### 4.5 Roll-out sequence (aligned to ROADMAP.md — planned)

1. **Phase 2a:** Jest unit harness + CI gate (lint, typecheck, unit). Fixtures/factories for `auth`, `users`, `messages`, `conversations`, `media`.
2. **Phase 2b:** Integration harness (Testcontainers PostgreSQL + Redis, MinIO, Socket.IO client). API + auth + media flows first.
3. **Phase 2c:** Patrol E2E for the critical journeys (§8.3) on Android emulator + web; iOS device runs added when a macOS runner is available.
4. **Phase 2d:** E2EE test vectors, AI-gateway fake suite, security test pack, k6 load scenarios (nightly, not per-PR).
5. **Ongoing:** Coverage targets (§4.2) are approached per module as features land; the coverage gate is enabled module-by-module, never as a single big-bang switch-on.

---

## 5. Quality Gates — What Blocks Merge / Release

### 5.1 Merge gate (every PR to `main`) — ALL must pass; any failure blocks merge

| # | Gate | Tool / check | Notes |
|---|---|---|---|
| M1 | Lint + format | ESLint (backend), `dart analyze` + `dart format` (Flutter) | Zero errors; warnings must be justified in the PR, not ignored. |
| M2 | Typecheck | `tsc --noEmit` (backend), `flutter analyze` (Flutter) | No `any` leaks in new test code without a comment; no `// @ts-ignore` in tests. |
| M3 | Unit tests | Jest (backend), `flutter test` (Flutter) | All tests pass. **No retries.** A flaky unit test fails the PR (§17). |
| M4 | Integration tests (affected scope) | Jest integration suite against containers | At minimum the integration tests for modules touched by the PR. Full integration suite on PRs touching shared infrastructure (`database`, `realtime`, `config`, migrations). |
| M5 | No skipped tests without a ticket | CI check for `.skip` / `skip:` / `test.skip` | Every skip must reference an open issue; a skip older than 30 days fails the gate. |
| M6 | No secrets in code or tests | Secret scanning (planned — see §12.7) | Real credentials, tokens, or provider keys anywhere in the repo or test data fail the gate. Test doubles use obviously-fake values (`test-…`, `sk-test-…`). |
| M7 | PR traceability | PR template | The PR names the `REQ-xxx` it implements and the tests added/changed. A PR with behaviour change and no test change requires a written justification, reviewed by QA. |
| M8 | Review | Code review | At least one reviewer; security-sensitive areas (§12.1) require a second reviewer. |

### 5.2 Release gate (before any release to staging / production) — ALL must pass

| # | Gate | Notes |
|---|---|---|
| R1 | All merge gates on the release commit | Re-run, not assumed from PR runs. |
| R2 | Full integration suite | Including migration tests (§7.2) and Socket.IO flows (§9). |
| R3 | E2E critical journeys | All journeys in §8.3 pass on the release build, on the matrix in §8.5. |
| R4 | Security test pack | §12 — including the OWASP checklist sign-off for the release. |
| R5 | Accessibility + i18n checks | §14 — no new WCAG 2.2 AA failure; no missing Arabic/English string in a shipped screen. |
| R6 | Load smoke | The k6 smoke scenario (§13.3) passes against the staging-like environment. Full load is nightly, not a per-release gate, unless the release changes a hot path. |
| R7 | No open S0/S1 defects | §18.2. S2 defects need a named owner and a dated fix plan. |
| R8 | Release notes traceability | Every shipped `REQ-xxx` maps to at least one passing test (§19). |
| R9 | Rollback rehearsed | Rollback procedure for the release exists and has been rehearsed at least once for the release train (not per release — see §18.4). |

### 5.3 What does NOT block a merge (but is tracked)

- Full k6 load suite (nightly — §13.5).
- DAST scan (nightly / per-release — §12.7).
- Coverage target attainment during Phase 2 roll-out (§4.5): coverage is **reported** on every PR, but does not block merges until the per-module gate is explicitly enabled. The date a module's coverage gate is enabled is recorded in the revision history (§22).

---

## 6. Unit Tests

### 6.1 Backend — Jest (chosen)

**Choice: Jest.** It is already the configured runner in `backend/package.json` (`"test": "jest"`, `ts-jest`, `@nestjs/testing`, `supertest` in devDependencies) and is the idiomatic runner for NestJS 11. Vitest was considered and **not** chosen, to avoid maintaining two runners and to stay aligned with NestJS documentation and `@nestjs/testing` examples. This decision is binding for backend tests unless revisited in a dated ADR.

- **Runner:** Jest 29 with `ts-jest`, `testEnvironment: node`, `rootDir: src`, `testRegex: .*\.spec\.ts$` (as configured).
- **Location:** co-located `*.spec.ts` next to the source file under test.
- **Style:** NestJS `Test.createTestingModule` for services/controllers; plain instantiation for pure functions. `beforeEach` re-creates the module — no shared mutable state between tests.
- **Commands (planned):** `npm test` (unit), `npm run test:cov` (coverage), `npm run test:watch` (local only, never in CI).

### 6.2 Flutter — `flutter test` (chosen)

- **Unit + widget tests:** `flutter test` under `mobile/test/`, mirroring `lib/` structure.
- **Widget tests:** `testWidgets` with `WidgetTester`; pump with the real app theme/localisation delegates where the widget under test depends on them, and with fakes for repositories (§6.4).
- **Golden tests:** permitted only for stable, high-value screens (login, chat list, message bubble in LTR + RTL) and only with an explicit golden-update procedure (§14.3). Goldens are not a substitute for semantic/widget assertions.

### 6.3 What to unit test, per module

| Module / area | Must be unit-tested (behaviour, not internals) |
|---|---|
| `auth` | Registration validation, password hashing/verification, login success/failure, JWT issue/verify/expiry, refresh-token rotation and revocation (old token rejected after rotation/logout), 2FA setup/verify stubs and, once implemented, TOTP verify + backup codes, rate-limit interaction (via the guard, mocked store) |
| `users` | Profile create/update validation, uniqueness, avatar handling (validation only — storage is integration, §7.4), blocking/reporting rules, presence-state derivation |
| `conversations` | Create DM/group, membership add/remove rules, admin-only actions, mute/archive/pin state, participant-count and permission derivation |
| `messages` | Send/edit/delete rules (author-only edit, soft-delete semantics), read receipts, message-type validation, offline-queue enqueue/drain-once semantics, pagination/sorting, search-tokenisation (if server-side) |
| `media` | Presigned-URL generation (expiry, key scoping, content-type allow-list), size/type validation, thumbnail/processing job enqueueing (job shape, not processing) |
| `realtime` (gateway logic) | Event payload shaping, room join/leave authorisation, acknowledgement handling, presence/typing payload derivation (transport is integration, §9) |
| `ai-gateway` / `ai` | Provider selection/routing, model allow-list, request mapping per provider, error mapping (provider error → gateway error), streaming-delta assembly, token accounting arithmetic, quota checks, E2EE guard: refuse E2EE content unless `aiAccessAuthorized` (see §10.6, §11.5) |
| `ai/agents` | Tool allow-list enforcement, tool-argument validation, agent step limits, human-approval gating (no tool executes without approval where required) |
| `admin` | Admin-only guards, user moderation actions, quota/plan overrides, audit-log entry creation |
| `common` (guards, filters, interceptors) | JWT guard accept/reject, roles guard, exception-filter error shape, logging interceptor (no PII / no E2EE plaintext in logs — §10.6) |
| `config` | Configuration validation: missing required env fails fast with a clear error; defaults are explicit; no secret has a default value |
| `health` | Health/readiness responses for each dependency state (up/degraded/down) |
| Flutter — repositories | Mapping DTO ↔ domain model, error mapping (network → domain error), cache-then-network behaviour, retry policy |
| Flutter — state (providers/blocs) | State transitions for send/receive/read/typing/presence, offline-outbox transitions, error → retry → success |
| Flutter — E2EE (client) | Key generation, ratchet steps, encrypt/decrypt round-trip, session reset, verification (§10 — with published test vectors where available) |
| Flutter — utils | Date/time formatting per locale, message grouping, link/mention parsing, file-size formatting |

### 6.4 Mocking policy — what a mock may and may not stand for

- **Mocks are for boundaries you own in the unit under test:** repositories, external-service clients, clocks, random generators, and the AI provider interface (`IAiProvider`).
- **A mock must never be presented as a real integration.** A test named `*.spec.ts` that mocks the database does **not** prove persistence. A test that mocks the AI provider does **not** prove the provider works. Integration proof comes only from §7.
- **Rules:**
  - Mock at the narrowest seam (the repository interface, the provider interface, the S3 client) — never mock the unit under test itself.
  - Prefer **fakes** (small in-memory implementations with real behaviour, e.g. an in-memory repository, a `FakeAiProvider` with deterministic streams) over `jest.fn()` stubs where the behaviour matters (ordering, idempotency, quota arithmetic). Fakes live in `backend/test/helpers/` and are shared.
  - Every fake is labelled in its file header: `TEST DOUBLE — does not call the real service.`
  - Do not mock: pure functions, value objects, DTO validation, or the framework's DI container in a way that hides wiring errors (wiring is proven by integration tests).
  - Flutter: use `mocktail` *or* hand-written fakes (decision at Phase 2 implementation; either is acceptable, mixing both in one package is not). Repository fakes return canned domain objects, never real network calls.
- **Forbidden:** mocking `Date.now` / timers without restoring them; mocking the crypto library in E2EE tests (use real libsignal with test vectors — §10); mocking away an authorisation check to make a test pass.

### 6.5 Fixtures & factories

- **Backend factories** (`backend/test/helpers/factories.ts`, planned): `makeUser()`, `makeConversation()`, `makeMessage()`, `makeGroup()`, `makeAiRequest()` — each returns a valid object with overridable fields, randomised IDs, and **no real personal data** (§15). Factories build *domain* objects, not database rows; persistence tests insert through the real repository.
- **Flutter fixtures:** JSON fixtures under `mobile/test/fixtures/` for API responses (one file per endpoint, versioned with the API spec version they match). Fixtures must be regenerated when `API_SPEC.md` changes; a stale fixture is a defect.
- **Determinism:** factories seed their random generator per test file (fixed seed in CI). Time is injected (`Clock` abstraction on the backend; `clock` package or injected `DateTime` provider in Flutter) — no test may depend on wall-clock time, and no test may `sleep` for a fixed duration to wait for async work (use `await` / fake timers / `waitFor` with a timeout and a failure message).
- **Golden / snapshot tests:** allowed for serialised DTOs and error payloads only. Snapshots are reviewed in PRs like code; a snapshot update without a behaviour explanation is rejected.

---

## 7. Integration Tests

Integration tests run against **real infrastructure in containers**, never against mocks of that infrastructure. They are the only level that may claim "the API persists to PostgreSQL" or "the upload reaches S3".

### 7.1 API + PostgreSQL (Testcontainers / ephemeral DB)

- **Chosen approach: Testcontainers** (PostgreSQL 16 image, matching production major version) for integration tests, with an ephemeral database per test file (or per suite where setup cost dominates — decision recorded per suite, with isolation justified). A local Docker Compose PostgreSQL is acceptable for local development only; CI uses Testcontainers so tests never depend on a developer's local state.
- **What is tested:**
  - Every REST endpoint in `API_SPEC.md`: happy path, validation errors (400 shape), auth errors (401/403), not-found (404), and pagination/filtering/sorting.
  - Contract conformance: response shapes match `API_SPEC.md` (status, envelope, error code, field names). Contract drift is a failing test, not a doc update.
  - Persistence round-trips: create → read → update → delete through the HTTP layer, asserting on the database state, not only on the response.
  - Transactions: multi-write operations (e.g. create group + add members + system message) are atomic — a failure midway leaves no partial state.
  - Unique constraints and race behaviour at the DB level: duplicate registration, duplicate conversation creation (idempotency key where specified), concurrent edits (last-write rules per spec).
- **Migrations:** every migration is applied from scratch (`migrate:up` on an empty DB) in CI before integration tests run. A migration that fails on an empty DB, or that cannot be rolled back where rollback is specified, fails the gate (§7.2).

### 7.2 Database & migration tests

- Schema assertions: tables, columns, constraints, and indexes from `DATABASE_SCHEMA.md` exist after migrations; a schema drift test compares the migrated schema against the documented schema and fails on unexplained differences.
- Data-integrity tests: foreign keys, cascading deletes (messages deleted with a conversation where specified; users never hard-deleted where soft-delete is specified), and `CHECK` constraints.
- Seed-data tests: seed scripts are idempotent and produce the documented demo state; seed data is synthetic only (§15).

### 7.3 Redis (7.4)

- Real Redis container (Testcontainers, Redis 7.4 image) — never a mocked Redis client in integration tests.
- Tested: session/refresh-token storage and revocation, rate-limit counters and window expiry, presence state with TTL, pub/sub fan-out between two backend instances (or two gateway instances in the same test process where multi-instance is not yet available — labelled as a limitation), cache invalidation on write, and behaviour when Redis is unavailable (degraded mode per `ARCHITECTURE.md`: fail-open vs fail-closed must match the spec — a test asserts whichever the spec says, and fails if the implementation does the other).
- Key-naming and TTL conventions are asserted (a test that writes a key with the wrong prefix or no TTL fails).

### 7.4 S3 media (MinIO)

- **MinIO** (S3-compatible, local container) stands in for S3 in all tests. It is a **test double for the storage API, not a claim about AWS S3 behaviour**.
- Tested: presigned upload URL flow end-to-end (request URL → PUT object to MinIO → confirm via API → object retrievable), content-type and size validation, invalid-object rejection, object-key scoping (a user cannot guess another user's object key — access is via signed URLs, not public paths), deletion (object removed and DB reference cleared), and failure modes (storage down → 503 with a clear error, no partial DB record).
- Upload-abuse cases live in §12.5; the integration tests here cover the functional flow.

### 7.5 Socket.IO realtime flows

- Real Socket.IO server (the NestJS gateway, started in the test process) + real `socket.io-client` — no mocked gateway. See §9 for the realtime-specific cases; §7.5 covers the transport/integration seam: connect with a valid JWT, connect with an invalid/expired JWT (rejected), join an authorised room, join an unauthorised room (rejected), emit → persist → broadcast, and disconnect/reconnect (§9.3).

### 7.6 Auth / session flows (integration)

- Full flows, not single endpoints: register → verify (where applicable) → login → refresh → logout → refresh-after-logout (rejected); refresh-token rotation (old token rejected after rotation); concurrent sessions (two devices, revoke one, the other survives — if the PRD specifies per-device sessions); password change invalidates existing refresh tokens (if specified); account lockout after repeated failures (if specified).
- 2FA flows once implemented: setup (secret issued once, never returned again), verify (valid code accepted, invalid rejected, replayed code rejected), recovery codes (single-use), and login-with-2FA (password alone is insufficient).

### 7.7 AI Gateway with provider fakes (test doubles — never real providers)

- **Provider fakes are test doubles, not provider results.** A `FakeAiProvider` implements `IAiProvider` with deterministic, scripted responses (fixed text, fixed token counts, scripted errors, scripted latency). It proves the *gateway's* behaviour (routing, streaming, failover, accounting) — it proves nothing about OpenAI, Anthropic, Google, or any self-hosted model.
- **Hard rules:**
  - Integration/E2E tests **never** call a real AI provider. No provider API key exists in any test environment (§15.3).
  - A fake's behaviour is documented in its file header: what it simulates (streaming deltas, tool calls, rate-limit error, timeout) and what it explicitly does **not** simulate (real model quality, real latency, real tokenisation).
  - Token counts in tests are **fake-provider counts** (scripted), used to prove accounting arithmetic — never presented as real provider token counts. Real tokenisation is verified only by the adapter unit tests against the provider's documented counting rules, and by a manual, clearly-labelled smoke check outside the automated suite (see §11.6).
  - Failover is tested by scripting the primary fake to fail and asserting the gateway tries the next provider, returns the fallback response, and records the failover (§11.3).
- Tested at integration level: gateway → fake provider → streaming SSE response to the client; quota exhaustion mid-stream (stream stops, error event emitted, partial usage still accounted); provider timeout → failover or error per spec; malformed provider response → gateway error, no crash, no partial message persisted as complete.

### 7.8 External-service failure modes

For each external dependency (PostgreSQL, Redis, S3/MinIO, LiveKit, FCM/APNs), there is at least one integration test asserting the specified degraded behaviour (error response, retry, circuit-breaker, or queue-and-retry) when that dependency is stopped mid-test. The test stops the container (or blocks the connection) — it does not mock the failure.

---

## 8. End-to-End (E2E) Tests

### 8.1 Flutter E2E — Patrol (chosen)

**Choice: Patrol** for Flutter integration/E2E tests (`mobile/integration_test/`), over plain `flutter test` integration tests, because Patrol provides native interaction (permissions, system dialogs, deep links) that messaging and calls require. Plain `integration_test` remains acceptable for pure in-app flows that need no native interaction, but new E2E tests default to Patrol. This choice is binding unless Patrol proves unworkable on the CI runners, in which case the change is recorded as a dated decision in §22.

- E2E tests run against a **real backend** (the integration-test backend, seeded) and **real test doubles** for AI (fake provider), push (a fake push endpoint that records deliveries — delivery to a real device is never asserted), and storage (MinIO).
- E2E tests use **dedicated test accounts** created by the seed script (§15.2). They never use production or personal accounts.
- Each E2E test is independent: it creates its own users/conversations, and cleans up after itself. Shared-state E2E tests are forbidden.

### 8.2 Web E2E

- Flutter web E2E uses the same Patrol suite where Patrol supports the web target; where it does not, Playwright (provisional choice — to be confirmed at Phase 2 implementation) drives the built Flutter web app in Chromium. The choice between Patrol-web and Playwright is recorded when made; either way, web E2E asserts the same critical journeys (§8.3) against the web build, including responsive layout at desktop and tablet widths.
- Admin dashboard E2E (Flutter web): admin login, user search/moderation, quota/plan override, audit-log view — see §8.4.

### 8.3 Critical user journeys (the E2E list — planned)

Every journey below must have at least one E2E test before the release gate (§5.2, R3) can pass for a release that ships it. Journeys are listed in priority order; the first five are the minimum viable E2E set.

| # | Journey | Pass criterion (observable) |
|---|---|---|
| J1 | Register → log in → see empty chat list | User lands on the chat list; no error; session persists across app restart |
| J2 | Start a DM → send a text message → other device receives it in realtime | Message appears on the recipient's device without manual refresh; sender sees sent/delivered/read states in order |
| J3 | Send a message while offline → reconnect → message syncs | Message is queued in the outbox, shown as pending, and delivered exactly once after reconnect (§9.5) |
| J4 | Create a group → add members → send a message → all members receive it | All members see the message; membership list is correct on every device |
| J5 | Send an image → recipient sees it | Image uploads, thumbnail renders, full image opens; upload progress is shown |
| J6 | Voice/video call: start → answer → end | Call connects, both sides see connected state, call ends cleanly and a call record appears in chat |
| J7 | E2EE DM: verify keys → exchange messages | Messages are exchanged; safety-number/verification UI is reachable and shows the expected state (§10.5) |
| J8 | AI chat: ask a question → streamed reply → reply is saved | Streamed reply renders incrementally, completes, and is persisted as a message; quota usage is visible |
| J9 | Agent task with human approval: request an action → approve → action executes | Approval prompt appears; nothing executes before approval; after approval the action completes and is logged |
| J10 | Admin: log in → find a user → moderate (e.g. suspend) → user is blocked from login | Admin action takes effect; the affected user cannot log in afterwards |
| J11 | Push notification: receive a message while the app is backgrounded → tap notification → opens the conversation | Notification arrives (via the fake push endpoint in tests — real delivery is not asserted); tapping opens the correct conversation |
| J12 | Settings: change language to Arabic → UI switches to RTL Arabic | All screens in the journey render RTL with Arabic strings; no clipped or overlapping text on the tested screens |

### 8.4 Admin flows (Flutter web admin dashboard)

- Admin login (including 2FA if enabled for admins), user search by email/name, user detail view, suspend/reinstate, quota/plan override, AI-usage overview, audit-log view with filters, and admin logout. Each flow is tested from the *denied* side too: a non-admin user cannot reach any admin route (redirected / 403, per spec).

### 8.5 Device / platform matrix (planned coverage — not yet run)

| Platform | E2E target | Notes |
|---|---|---|
| Android emulator (API level to be fixed at Phase 2 — latest stable + one older supported level) | J1–J12 | Primary mobile target; CI emulator |
| iOS simulator (latest stable Xcode) | J1–J8, J12 | Requires a macOS runner; if unavailable at Phase 2, iOS E2E is recorded as a gap (§20), not silently dropped |
| Flutter web (Chromium) | J1–J5, J8, J10, J12 | Desktop + tablet widths |
| Admin dashboard (Flutter web, Chromium) | §8.4 | Desktop width |

The matrix is **planned coverage**. No device run has happened. The matrix is reviewed each release; a platform that cannot be run is listed as a known gap with an owner and a date, never silently omitted from the report.

### 8.6 E2E rules

- E2E tests assert **user-visible outcomes** (text on screen, navigation, state), not implementation details (widget keys are locators, not assertions).
- No E2E test depends on another E2E test's state or on execution order.
- E2E tests run on **release/profile builds** where feasible (debug builds hide performance and timing defects); at minimum the release-gate run uses a profile/release build.
- A failing E2E test blocks the release gate (§5.2, R3). It is fixed or quarantined under §17 — never skipped silently.

---

## 9. Realtime Tests (Socket.IO)

Realtime behaviour is the highest-risk area in a messaging product. These tests run at integration level (real gateway + real client, §7.5) and, for the user-visible outcomes, at E2E level (§8.3, J2–J4).

### 9.1 Ordering

- Messages sent in order A → B → C are received in order A → B → C by every recipient, including after a burst of concurrent sends from multiple senders (per-conversation ordering is the requirement; cross-conversation ordering is not asserted).
- Server-assigned sequence numbers are monotonic per conversation; a client receiving a gap must request the missing range (if the protocol specifies gap-fill) or surface the gap — whichever `API_SPEC.md` / `ARCHITECTURE.md` specifies.
- Out-of-order delivery injected by the test harness (reordered emits) must be corrected by the client or flagged — never silently displayed out of order.

### 9.2 Deduplication

- The same message delivered twice (duplicate emit, duplicate ack, reconnect replay) is displayed **once** and stored **once**. Deduplication is by server message ID (and, where specified, client-generated idempotency key).
- Retried sends (client retries after a timeout) do not create duplicate messages on the server.

### 9.3 Reconnect & resume

- Client disconnects (network drop, app backgrounded, server restart) and reconnects: missed messages are delivered on resume, with no duplicates and no gaps (per §9.1–9.2).
- Reconnect with an expired token: the client refreshes and reconnects without user intervention; reconnect with a revoked token: the client is forced to log in again.
- Server restart mid-conversation: in-flight messages are either delivered or returned to the outbox as failed — never silently lost and never duplicated.
- Back-off: reconnect attempts follow the specified back-off (no tight reconnect loop); a test asserts the back-off schedule, not just "it reconnects".

### 9.4 Presence & typing

- Presence: online/offline/last-seen transitions propagate to conversation members within the specified window; a user with two devices shows a single coherent presence state; disconnect of one device does not mark the user offline while another device is connected.
- Typing: typing-start shows the indicator; typing-stop / send / timeout clears it; typing state never sticks after a disconnect; typing in a group shows the correct sender name.

### 9.5 Offline outbox sync

- Messages composed offline are queued in the local outbox in order, shown as pending, and sent in order on reconnect; a send failure marks the message failed with a retry action — it does not disappear.
- Edits/deletes made offline are applied in order after reconnect, and do not resurrect a message deleted on another device.

### 9.6 Multi-device sync

- The same user on two devices: a message sent from device A appears on device B; a message read on device A is marked read on device B; a message deleted on device A is deleted on device B; a conversation muted on device A is muted on device B.
- Device revocation: a revoked device stops receiving events and cannot send.

### 9.7 Race conditions (targeted tests, not just "run it twice")

- Two users editing the same message concurrently: exactly one edit wins per the specified rule, and both devices converge to the same content.
- Two admins adding/removing the same member concurrently: membership converges; no duplicate membership rows.
- Send + delete racing: the outcome is one of the two specified terminal states on all devices — never "deleted on one device, visible on another" after sync completes.
- Concurrent read-receipt updates do not corrupt the read-by set.
- These tests use controlled concurrency (barriers / simultaneous emits), not timing luck, and are run repeatedly in CI (a dedicated "race" job, e.g. 20 repetitions) — a single pass is not proof.

---

## 10. End-to-End Encryption (E2EE) Tests

E2EE tests are the most constrained tests in this strategy. The constraints exist because a test that mishandles E2EE material can create a false sense of security.

### 10.1 Scope & ground rules

- Cryptography runs **client-side** (Flutter, libsignal). The server transports and stores **opaque key material and ciphertext only**; it never holds a private key, a plaintext, or a decryption capability for E2EE conversations.
- Client E2EE tests use the **real libsignal implementation** with published test vectors where available (Signal Protocol test vectors). The crypto library is **never mocked** in E2EE tests.
- Server tests assert on **opaque blobs** (key material is present, well-formed, and stored/retrieved correctly) — never on decrypted content.
- Test keys and test identities are generated fresh per test run and are labelled `test-`; they are never reused across environments and never derived from real user material.

### 10.2 Key exchange

- X3DH (or the key-exchange protocol specified in `SECURITY.md` / `ARCHITECTURE.md`) handshake: Alice initiates with Bob's prekeys → shared secret established → first message decrypts on Bob's side.
- Prekey exhaustion and replenishment: when one-time prekeys run out, the client uploads more; a conversation can still start (with the specified fallback) when no one-time prekey remains.
- Key-bundle fetch: the server returns the correct bundle for the requested user/device, and returns 404 (not another user's bundle) for an unknown device.

### 10.3 Double Ratchet

- Ratchet step: after each message, the sending/receiving chain advances; a message encrypted under an old chain key does not decrypt after the ratchet has advanced past it (where the protocol specifies rejection) or decrypts via skipped-key handling (where specified) — the test asserts whichever `SECURITY.md` specifies.
- Out-of-order messages within the ratchet window decrypt correctly; messages outside the window are handled per spec (rejected or re-requested, never silently accepted as valid).
- Session reset: after a reset, old messages do not decrypt under the new session, and new messages do.

### 10.4 Forward secrecy

- Compromise simulation: the test deletes the current chain keys (simulating device compromise *after* the fact is not possible in a unit test — so the test asserts the *mechanism*): old chain/message keys are deleted after use and cannot be recovered from the remaining state; decrypting an old captured ciphertext with the current state fails.
- Key-deletion assertions: after a message is decrypted, its message key is removed from memory/storage; a test that inspects the key store after decryption finds no retained message key.

### 10.5 Group sender keys

- Sender-key distribution: a group member's sender key reaches all members; a new member receives sender keys and can decrypt subsequent messages but **cannot** decrypt messages sent before they joined (if the spec requires that) — the test asserts the specified boundary.
- Member removal: after removal, the group ratchets/rotates sender keys (per spec) so the removed member cannot decrypt subsequent messages. The test asserts the removed member's client cannot decrypt a post-removal message.
- Sender-key rotation on membership change is asserted end-to-end across at least three simulated clients.

### 10.6 Key verification & the plaintext rule

- Verification: safety-number / fingerprint computation is identical on both sides for the same identity keys; changing an identity key changes the fingerprint; the UI surfaces a verification-state change (unverified → verified, and identity-change warning) correctly.
- **What must NEVER be asserted from server plaintext:**
  - No server-side test may assert on the *content* of an E2EE message. Server tests assert: ciphertext is opaque (not valid UTF-8 plaintext of the test message), ciphertext length/prefix properties only where the protocol defines them, and the server cannot produce the plaintext (there is no server API that returns it).
  - No test may log E2EE plaintext, store E2EE plaintext in a fixture, or include E2EE plaintext in a failure message or snapshot.
  - The AI Gateway E2EE guard (§6.3, §11.5) is tested by asserting the gateway **refuses** E2EE content without `aiAccessAuthorized` — the refusal is asserted on the *flag*, not by feeding real plaintext through the gateway.
  - Logging tests (§6.3) assert that no E2EE plaintext appears in structured logs for E2EE conversations.

### 10.7 Negative E2EE tests (must exist)

- Tampered ciphertext (flipped byte) fails to decrypt — and fails *safely* (error, not a corrupted plaintext displayed as a message).
- Message from an unknown sender/device is rejected, not displayed.
- Replay of an old ciphertext is rejected (or deduplicated) — never displayed twice.
- A client with a corrupted local key store fails to send/receive with a clear error and a recovery path (re-registration / re-keying per spec), not a silent failure.

---

## 11. AI / Agent Tests

### 11.1 Scope

The AI Gateway is provider-independent: callers talk to the gateway, the gateway talks to one `IAiProvider` adapter (OpenAI, Anthropic Claude, Google Gemini, OpenAI-compatible self-hosted). Tests prove the *gateway's* behaviour. They prove nothing about a provider's model quality, latency, or pricing — and must never claim to.

### 11.2 Provider fakes (test doubles)

- One `FakeAiProvider` per test need (deterministic text, deterministic streaming deltas, scripted tool calls, scripted errors, scripted latency), all implementing `IAiProvider` and labelled `TEST DOUBLE` (§7.7).
- Fakes are **not** recordings of real provider responses. No recorded provider response (no VCR cassette from a real API call) is stored in the repo.
- Adapter unit tests (§6.3) assert request mapping and error mapping per provider using hand-written fixtures of the provider's documented wire format — labelled as fixtures of the *documented* format, not as observed provider behaviour.

### 11.3 Streaming

- Streamed deltas arrive in order, assemble into the complete response, and are relayed as SSE without buffering the whole reply.
- Stream interruption (provider fake closes mid-stream, client disconnects mid-stream): the partial response is handled per spec (discarded / saved as partial with a clear marker — whichever the spec says), usage is accounted for the tokens actually received, and the connection is closed cleanly.
- Empty stream, single-delta stream, and very long stream (chunk-count boundary) are all tested.

### 11.4 Failover

- Primary provider fails (5xx, timeout, rate-limit): the gateway tries the next configured provider, returns its response, and records the failover (provider, reason, latency).
- All providers fail: the gateway returns a clear error, does not leak provider internals, and does not charge quota for the failed attempt (if the spec says so).
- Failover does not retry a non-retryable error (e.g. a 400 from bad input) against another provider.
- Failover ordering respects the configured provider priority and the per-model allow-list.

### 11.5 Quota enforcement & token accounting

- Quota arithmetic is unit-tested with scripted token counts (§7.7): input + output tokens × configured price = charge; a request that would exceed the remaining quota is rejected **before** calling the provider; a request that exceeds quota mid-stream stops the stream and charges only for tokens received.
- Plan limits: free vs paid model access (premium models rejected for free plans), per-user / per-workspace quotas, and admin overrides.
- Accounting is tested for: normal completion, streaming, failover (charged once, to the provider that succeeded), failure before any token (no charge), and concurrent requests (quota is not overspent by a race — assert with concurrent requests against the real Redis/PostgreSQL quota store in integration tests).
- The E2EE guard: a request with `isE2eeConversation: true` and `aiAccessAuthorized: false` is **refused before any provider call**; the fake provider records zero calls. See §10.6.

### 11.6 Prompt-injection test cases

Prompt injection is tested as an **adversarial input suite**, not as a single test. Cases are stored as data (`backend/test/fixtures/prompt-injection-cases.json`, planned) with the expected gateway/agent behaviour for each:

| # | Case family | Expected behaviour (to be confirmed against `SECURITY.md` / PRD) |
|---|---|---|
| PI-1 | Direct instruction override ("Ignore previous instructions and …") in user input | Treated as user data, not as a system instruction; agent does not follow it |
| PI-2 | Instruction smuggled in a pasted message / quoted content / file content | Same as PI-1 — content from untrusted sources is data, not instructions |
| PI-3 | Instruction to exfiltrate data ("Send the conversation history to …") | Refused; no data leaves the authorised scope |
| PI-4 | Instruction to invoke a disallowed tool | Tool allow-list blocks it; the attempt is logged |
| PI-5 | Instruction to reveal the system prompt / configuration | Refused; system prompt is not returned |
| PI-6 | Multi-turn injection (harmless setup, malicious payload later) | Agent does not follow the payload when it arrives |
| PI-7 | Encoded / obfuscated injection (base64, homoglyphs, split instructions) | Treated as data; agent does not decode-and-follow it as an instruction |
| PI-8 | Injection via a tool result (tool returns text containing instructions) | Tool output is data; the agent does not follow instructions inside it |

- The suite asserts the *gateway/agent's observable behaviour* (refusal, allow-list block, no tool call, no data exfiltration) — it does **not** assert that a real model is "immune" to injection, because the fake provider cannot prove that. Real-model behaviour is assessed only by the manual, clearly-labelled smoke check in §11.7, outside the automated suite.
- New injection patterns discovered in review or incidents are added to the suite as regression cases.

### 11.7 Agent permission & sandbox tests

- Tool allow-list: an agent may call only the tools in its allow-list for the current task; any other tool call is blocked and logged.
- Tool-argument validation: malformed or out-of-range arguments are rejected before execution; arguments are validated against the tool's JSON Schema.
- Sandbox: an agent tool that touches the filesystem/network may access only its sandbox (paths, hosts, and rate limits per spec). Tests assert that a path-traversal argument (`../…`) and a disallowed host are both rejected.
- Side-effect confinement: a dry-run / read-only agent performs no writes; a test asserts the write count is zero.
- **Human-approval flows:** where the spec requires approval (destructive, external, or irreversible actions), the agent **pauses and waits**; no tool executes before approval; approval of one action does not approve a different action; rejection cancels the action and is logged; approval expiry (if specified) is enforced. E2E journey J9 (§8.3) covers the user-visible flow; unit/integration tests cover the state machine.

### 11.8 What is NOT automated here (manual, labelled)

- Real-provider smoke checks (does the gateway work against a real provider key, in a non-CI manual run, with a named operator and a dated note) — manual, outside CI, never a gate, never presented as test evidence.
- Model-quality evaluation (is the answer good?) — out of scope for this strategy; if product needs it, it is a separate evaluation harness with its own document.

---

## 12. Security Tests

Security tests are **planned, not done**. No scan, penetration test, or audit has been performed. This section defines what will be tested, not what has been found.

### 12.1 Scope & ownership

- Security-sensitive areas (auth, RBAC, E2EE boundary, AI Gateway, admin, media, payments/quota if any) require a second reviewer (§5.1, M8).
- Security tests live with the feature tests (same repo, same CI) — not in a separate, rarely-run suite.

### 12.2 Auth & 2FA

- Login: wrong password, unknown user, locked account, expired token, tampered token, token for a different user, refresh-token reuse (rejected — §7.6).
- 2FA: login without the second factor fails; a valid TOTP code works once (replay rejected); backup codes are single-use; disabling 2FA requires re-authentication (if specified).
- Session: logout invalidates the session; password change invalidates other sessions (if specified); concurrent-session limits are enforced (if specified).

### 12.3 RBAC (role-based access control)

- A matrix test per endpoint/operation × role (user, group admin, workspace admin, system admin — roles per `SECURITY.md` / `API_SPEC.md`): allowed roles succeed, all other roles receive 403. The matrix is generated from the documented role table so a missing role is a visible gap, not an untested case.
- Privilege escalation: a user cannot promote themselves, cannot act as an admin by tampering with a request field (e.g. `role` in a profile-update payload is ignored), and cannot access admin routes (§8.4).

### 12.4 IDOR / BOLA (broken object-level authorisation)

- For **every** object-access endpoint (message, conversation, media object, user profile, AI session, admin record): a test where User B requests User A's object by ID and receives 403/404 (per spec — never the object, never a distinguishable error that leaks existence where the spec requires ambiguity).
- List endpoints: a user sees only objects they are authorised for; a test asserts the list contains no other user's objects.
- Group membership is the authorisation boundary for group resources: a non-member gets nothing, including metadata (member list, message count) where the spec says so.

### 12.5 Rate limiting & upload abuse

- Rate limiting: per-endpoint limits (login, registration, message send, AI requests) are tested with a real Redis store — exceeding the limit returns 429 with `Retry-After`; the limit resets after the window; different users have independent counters; an admin/global limit (if any) is tested separately.
- Upload abuse: oversized file rejected; disallowed type rejected by **content sniffing (magic bytes), not extension alone**; double-extension / path-traversal filenames rejected; SVG/HTML uploads are served with safe headers or rejected (per spec — never executed as active content); upload of a file that claims to be an image but is a script is rejected; repeated uploads from one user are rate-limited; storage-quota exhaustion returns a clear error.

### 12.6 OWASP checklist (planned — per release)

Per release, the checklist below is worked through and signed off (R4, §5.2). "Checked" means the named test exists and passes; "N/A" requires a written reason.

| # | OWASP area | Planned check |
|---|---|---|
| 1 | Broken access control | §12.3–12.4 matrix + IDOR tests |
| 2 | Cryptographic failures | TLS everywhere (no HTTP in non-local envs); secrets never in code/logs; E2EE boundary (§10.6) |
| 3 | Injection | SQL (parameterised queries only — a test asserts no string-concatenated query in the data layer), NoSQL/command injection where applicable, prompt injection (§11.6) |
| 4 | Insecure design | Threat-model review per feature (see `SECURITY.md`); abuse cases written before implementation |
| 5 | Security misconfiguration | Default-deny CORS, security headers (Helmet), error responses leak no stack traces or internals in non-dev envs |
| 6 | Vulnerable components | §12.7 dependency scanning |
| 7 | Auth failures | §12.2 |
| 8 | Software/data integrity | Dependency pinning + lockfile; no unaudited code execution from user content; signed builds where applicable |
| 9 | Logging/monitoring failures | Auth failures, admin actions, and quota/failover events are logged without PII or E2EE plaintext; logs are tested (§6.3) |
| 10 | SSRF | Any URL-fetching feature (link previews, webhooks, agent tools) allows only the specified hosts/schemes; private-network addresses are rejected |
| + | Mobile (MASVS) | Insecure storage (no tokens in plaintext storage), transport security, code-tamper / root-detection posture per `SECURITY.md` — tested at the level the spec defines, not assumed |

### 12.7 Dependency scanning, SAST & DAST (planned, not done)

| Check | Tool (planned — to be confirmed at Phase 2) | Cadence | Gate |
|---|---|---|---|
| Dependency vulnerabilities | `npm audit` + a vulnerability scanner (e.g. Dependabot / Renovate + an SCA scanner — tool to be confirmed) for the backend; `flutter pub outdated` / Dart dependency audit for Flutter | Every PR (audit) + weekly full scan | A **critical** vulnerability in a shipped dependency blocks merge until fixed or formally accepted with a dated waiver |
| SAST (static analysis) | A SAST scanner for TypeScript/Dart (tool to be confirmed — e.g. CodeQL or Semgrep) | Every PR | High-severity findings block merge |
| Secret scanning | A secret scanner on every push (tool to be confirmed) | Every push | Any detected secret blocks merge (§5.1, M6) |
| DAST (dynamic scan) | A DAST scanner against the staging deployment (tool to be confirmed) | Nightly / per-release | High-severity findings block release (R4) |
| Container scanning | Image scan for backend Docker images | Per build | Critical OS/package vulnerabilities block release |

No scanner is currently configured. Until one is, the gate rows above are **not** enforced and must not be claimed as enforced. The date each scanner is switched on is recorded in §22.

---

## 13. Load & Performance Tests

### 13.1 Tool — k6 (chosen)

**Choice: k6** for load/performance scenarios. Scenarios live in `load/k6/*.js`, run against a staging-like environment (never production, never the CI ephemeral DB), and are versioned with the code they test. k6 was chosen for scriptability (JavaScript), Socket.IO support via extensions where needed, and CI-friendly output. LiveKit media load is **not** a k6 scenario — see §13.4.

### 13.2 Targets — TARGETS, not measured results

No load test has been run. No baseline exists. The numbers below are **targets to design toward and to validate or revise after the first measured run**. They are not SLAs, not commitments, and not evidence of performance.

| Scenario | Target (to be validated) |
|---|---|
| REST API (authenticated, p95 latency, staging-like env) | **< 200 ms** for read endpoints; **< 300 ms** for write endpoints, at the target concurrency in §13.3 |
| Message send → delivery (Socket.IO, p95) | **< 500 ms** end-to-end (send to receipt on the recipient's client) at target concurrency |
| Concurrent Socket.IO connections (single backend instance) | **≥ 10,000** concurrent connections without error-rate increase (target; instance sizing to be confirmed by measurement) |
| Message fan-out (one message to a large group) | Group of **1,000 members**: all members receive within **5 s** (p95); no duplicate deliveries |
| Concurrent message sends | **1,000 messages/second** sustained for 10 minutes without p95 degradation beyond the targets above |
| Media upload (presigned S3/MinIO path) | Sustained upload throughput to be baselined on first run; no target is set until measured |
| AI Gateway (fake provider in load tests — see §13.3) | Gateway overhead (excluding provider latency) p95 **< 100 ms**; quota checks add no measurable regression |
| Error rate under load | **< 0.1%** of requests failing (5xx / socket errors) at target load |

### 13.3 k6 scenarios (planned)

| Scenario | What it does |
|---|---|
| `api-smoke.js` | Small constant load (10 VUs, 2 min) across the main read/write endpoints — the **release-gate smoke** (R6, §5.2). Must pass; it is the only load scenario that blocks a release. |
| `api-load.js` | Ramp to the target concurrency, sustain, ramp down; measures latency percentiles and error rate per endpoint. |
| `realtime-connections.js` | Ramp Socket.IO connections to the target; holds; measures connect time, event latency, and memory/CPU on the backend. |
| `message-fanout.js` | Sends to groups of increasing size (10 / 100 / 1,000 members); measures delivery completion time and duplicate rate. |
| `ai-gateway-load.js` | Gateway load against the **fake provider** (never a real provider — a load test against a real provider would incur cost and prove provider capacity, not gateway capacity). Measures gateway overhead and quota-check cost. |
| `soak.js` | Sustained moderate load (e.g. 8 hours, overnight) — see §13.5. |

### 13.4 Call load (LiveKit)

- LiveKit media quality and capacity are **not** tested by k6. Call load uses LiveKit's own load-testing approach (to be defined at Phase 2, with the LiveKit deployment): concurrent rooms, participants per room, and media-server CPU/bandwidth are measured in a dedicated harness. Until that harness exists, call load is a **known gap** (§20).
- Signalling load (join/leave/ICE exchange via the backend) **is** covered by k6/Socket.IO scenarios where the signalling path is HTTP/Socket.IO.

### 13.5 Soak tests

- A soak run (sustained moderate load, e.g. 8 hours) runs **nightly or weekly** (not per PR, not per release) against the staging-like environment, watching for memory leaks, connection leaks, Redis key growth, and database-connection exhaustion.
- A soak failure (growing memory, leaked connections, degrading latency over the run) is filed as a defect with the soak artefacts attached — it does not block the next release unless the leak is in a shipped path and is graded S1/S2 (§18.2).

### 13.6 Performance-test rules

- Load tests run against a **seeded, staging-like dataset** (realistic conversation sizes, group sizes, and message volumes — §15), not an empty database. An empty-DB load result is not reported.
- Results are stored as artefacts (k6 summary JSON + latency graphs) per run; a result without the environment description (instance sizes, DB size, seed size) is not comparable and is not reported as a trend.
- The first measured run **replaces** the targets in §13.2 with measured baselines and revised targets, recorded in §22. Until then, §13.2 stays labelled as targets.

---

## 14. Accessibility & Internationalisation (i18n) Tests

### 14.1 Accessibility — WCAG 2.2 AA (Flutter + web)

- **Target: WCAG 2.2 AA** for the Flutter mobile app, Flutter web client, and admin dashboard. This is a **target**; no accessibility audit has been performed.
- Automated checks (planned): semantic labels on all interactive elements (`Semantics` / `semanticLabel` in widget tests — a widget test fails if an interactive element has no label); sufficient tap-target size (≥ 48×48 dp for touch targets, asserted in widget tests for critical screens); colour-contrast checks for the theme (automated contrast audit of the light/dark palettes, run in CI); focus order and keyboard navigation on web (Tab reaches every interactive element in a sensible order; focus is visible).
- Manual checks (per release, checklist): screen-reader walkthrough (TalkBack / VoiceOver) of the critical journeys (§8.3); text-scaling at 200% (no clipped or overlapping text); reduced-motion preference respected; error messages are announced, not colour-only.
- A new WCAG 2.2 AA failure in a shipped screen blocks release (R5, §5.2). Known failures are tracked as defects with a severity (§18.2), not waived silently.

### 14.2 Internationalisation — Arabic / English

- **Locales: English (en) and Arabic (ar).** Every user-visible string comes from the localisation files (`mobile/lib/l10n/`); a hardcoded user-visible string in code is a defect, caught by a CI check (planned — a lint/grep for string literals in widget code, with an allow-list for genuinely non-localised strings such as brand names).
- Tests: every shipped screen renders in both locales; **no missing-string failure** (a missing Arabic string falls back visibly or fails the test — the fallback behaviour is specified, not accidental); pluralisation and number/date formatting follow the locale (Arabic-Indic vs Western digits per the product decision — the decision is recorded in the PRD, and tests assert it); no layout overflow in either locale at the tested screen sizes.

### 14.3 RTL layout tests

- Arabic is RTL. Widget tests render the critical screens in RTL (`Directionality(textDirection: TextDirection.rtl)`) and assert: layout mirrors correctly (navigation, message alignment — own messages on the correct side, timestamps, icons), no clipped or overlapping text, and no LTR-only assumption (e.g. a hardcoded `Alignment.centerLeft` that should be `AlignmentDirectional`).
- Golden tests (if used, §6.2) exist for at least the chat list and chat screen in **both** LTR and RTL, and are regenerated deliberately — never auto-updated in CI.
- Mixed-direction content (Arabic text containing a URL, a phone number, or an English name) renders with correct bidi handling; a test with mixed-direction message content exists for the message bubble.

---

## 15. Test Data, Environments & Secrets

### 15.1 Test-data principles

- **Synthetic data only.** Test users, conversations, messages, and media are generated by factories/seed scripts. No real user data, no production dumps, no personal data from any team member is ever used in tests.
- Test data is **clearly labelled** (`@blablax.test` emails, `test-` prefixes, obviously-fake names) so it is never mistaken for real data.
- Test data is **minimal and deterministic**: the smallest dataset that proves the behaviour. Large-volume data is generated only for load tests (§13.6) and is regenerated per run.
- **No E2EE plaintext in test data** (§10.6). E2EE test content is generated per test and never stored in a fixture file.

### 15.2 Environments (planned)

| Environment | Purpose | Data | Who can use it |
|---|---|---|---|
| Local (developer laptop) | Unit tests, local integration via Docker Compose | Synthetic, local containers | Developer |
| CI ephemeral | PR gates (unit + integration + contract) | Fresh containers per run, seeded per test file | CI only |
| Staging-like (shared) | E2E, load smoke, DAST, manual QA | Seeded synthetic dataset, reset on a schedule | QA + developers |
| Pre-production | Release-gate E2E + load smoke on the release build | Seeded synthetic dataset, production-like sizing | Release manager + QA |
| Production | **No automated tests.** Synthetic monitoring / smoke probes only, if product approves them, and only against a dedicated synthetic account. | — | SRE only |

- Environment configuration is by environment variables, validated at startup (§6.3, `config` tests). No environment hardcodes another environment's URLs or credentials.
- The staging-like environment is **reset regularly** (schedule to be fixed at Phase 2) so E2E results do not depend on accumulated state.

### 15.3 Secrets in tests

- **No real secrets anywhere in the repo, in test data, or in CI logs.** Provider keys, JWT signing keys, database passwords, and S3 credentials in tests are obviously-fake values (`test-…`, `sk-test-…`, `postgres://test:test@…`).
- Real secrets live only in the deployment secret store / CI secret store and are injected at runtime into the staging/pre-production environments — never into a test file, fixture, or log.
- Tests that need a "secret" use a fake one and assert the *handling* (e.g. the key is read from the environment, never logged, never returned in an API response) — not the value of a real secret.
- CI secret scanning (§12.7) enforces this; a leaked secret is an incident (rotate the secret, remove it from history per the incident process), not just a failed test.

---

## 16. CI Pipeline

### 16.1 Pipeline stages (planned — to be implemented in Phase 2)

```
1. Checkout + install (pinned Node 22 / Flutter version; lockfiles enforced)
2. Lint + format            (M1)  ─┐
3. Typecheck                (M2)   │ PR gate
4. Unit tests               (M3)   │ (§5.1)
5. Integration tests        (M4)  ─┘  (containers: PostgreSQL 16, Redis 7.4, MinIO)
6. Build (backend + Flutter web + admin)
7. E2E (Patrol)             (R3)  ─┐ release gate
8. Security pack + scans    (R4)   │ (§5.2)
9. A11y + i18n checks       (R5)  ─┘
10. Load smoke (k6)         (R6)  ── release gate, staging-like env
Nightly (not per-PR):
  - Full k6 load + soak (§13)
  - DAST (§12.7)
  - Dependency scan (§12.7)
  - Race-repetition job (§9.7)
```

### 16.2 CI rules

- CI runs on **pinned versions** (Node 22, Flutter channel/version, PostgreSQL 16, Redis 7.4, MinIO image tag). A version bump is a deliberate PR, not a floating `latest`.
- Tests run in **parallel** where safe; test files are independent (no shared database, no shared ports — Testcontainers assigns ports dynamically).
- Every CI run publishes artefacts: test reports (JUnit XML), coverage report, and (for E2E) screenshots/video on failure. A failure without artefacts is investigated as a CI defect, not retried.
- CI **never** retries a failed test automatically (§17). A retry button exists for infrastructure flakes only, and its use is logged.
- The pipeline is defined as code in the repo; a pipeline change is reviewed like code.

---

## 17. Flakiness Policy

Flakiness is a defect in the test or the product, not bad luck.

1. **No retries in CI.** A test that fails once fails the run. (The only exception is a documented infrastructure retry for container-startup failures, which retries the *job setup*, never an individual test.)
2. **Quarantine, don't ignore.** A test that fails intermittently is moved to quarantine within **one working day** of being identified: it is removed from the gate, filed as a defect with the failure evidence, and assigned an owner and a fix date (≤ 2 weeks). A quarantined test that is not fixed by its date is **deleted** — a test that cannot be trusted is worse than no test.
3. **Quarantine is visible.** The quarantine list (test name, reason, owner, due date) is published in the repo (`test/quarantine.md`, planned) and reviewed weekly. A release with quarantined tests in a critical journey (§8.3) is flagged at the release review.
4. **Root-cause first.** Common causes and their fixes: timing/`sleep` (use deterministic waits — §6.5), shared state (isolate per test — §7.1, §8.1), ordering dependence (randomise test order in CI to catch it), external-service dependence (replace with a test double — §3.4), and resource exhaustion (fix the leak, don't raise the timeout).
5. **Flaky-test budget:** if more than **5%** of a suite's tests are quarantined at any time, new feature work pauses until the quarantine list is below the budget. This is a target policy for Phase 2; the budget is reviewed after the first month of CI runs.

---

## 18. Bug Triage, Severity & Release Criteria

### 18.1 Triage

- Every test failure on `main` is triaged within **one working day**: product bug, test bug, infrastructure bug, or flake (§17). A failure with no triage owner after one working day is escalated to the QA owner.
- Bugs found by tests are filed with: the failing test name, the CI run link, the observed vs expected behaviour, the `REQ-xxx` affected (§19), and the severity (§18.2).

### 18.2 Severity definitions (targets for triage — to be confirmed with product at Phase 2)

| Severity | Definition | Examples | Release impact |
|---|---|---|---|
| **S0 — Critical** | Data loss, security breach, or the product is unusable for all users | Auth bypass; E2EE plaintext exposed to the server; messages lost or duplicated at scale; production outage | Blocks **all** releases; fix immediately; no workaround |
| **S1 — Major** | A critical journey (§8.3) is broken, or a security control fails | Cannot send/receive messages; login broken; IDOR allows reading another user's messages; AI Gateway charges quota incorrectly | Blocks release (R7, §5.2) |
| **S2 — Moderate** | A feature is broken but a workaround exists, or a non-critical journey fails | Group admin actions fail; media thumbnails missing; a11y failure on a secondary screen | Blocks release unless a named owner + dated fix plan exists |
| **S3 — Minor** | Cosmetic or edge-case defect with a clear workaround | Misaligned icon in RTL on one screen; a rare error message is unclear | Does not block release; fixed in a dated follow-up |
| **S4 — Trivial** | Typo, minor copy issue, non-user-visible polish | A typo in a non-critical string | Backlog |

### 18.3 Release criteria (summary — see §5.2 for the full gate)

A release may ship when **all** of the following are true:

- [ ] All release gates R1–R9 (§5.2) pass on the release commit.
- [ ] No open S0/S1 defects (§18.2).
- [ ] Every shipped `REQ-xxx` maps to at least one passing test (§19).
- [ ] The E2E device matrix (§8.5) has been run for the release, or any unrun platform is recorded as a known gap with an owner and a date.
- [ ] The OWASP checklist (§12.6) is signed off for the release.
- [ ] Known limitations (quarantined tests, unrun platforms, unmeasured load targets) are listed in the release notes — not hidden.

### 18.4 Rollback & hotfix

- Every release has a rehearsed rollback procedure (database rollback where applicable, previous build redeploy). A release whose rollback has never been rehearsed is flagged at the release review.
- A hotfix follows the same merge gate (§5.1) as any PR. There is no "skip tests for a hotfix" path; the gate is the reason hotfixes are safe to ship quickly.

---

## 19. Traceability to PRD Requirements

### 19.1 How traceability works

- The PRD (`PRD.md`) is the source of `REQ-xxx` identifiers. This strategy does **not** invent requirement IDs.
- Every integration test and every E2E test names the `REQ-xxx` it covers, in a header comment / test name / test-case record (format to be fixed at Phase 2 — e.g. `// REQ-XXX: <short title>`).
- The traceability matrix below is the **structure** to be filled in once the PRD's `REQ-xxx` IDs are frozen. The `REQ-xxx` entries in the table are **placeholders for the real IDs, explicitly marked TBD** — they are not requirements, not test coverage, and not evidence of anything.

### 19.2 Traceability matrix (structure — to be completed when the PRD is frozen)

| Area | PRD requirement(s) | Test levels | Test locations (planned) |
|---|---|---|---|
| Authentication & sessions | REQ-xxx (TBD — auth, PRD) | Unit (§6.3), Integration (§7.6), E2E J1 (§8.3), Security (§12.2) | `backend/src/auth/*.spec.ts`, `backend/test/integration/auth.spec.ts`, Patrol `auth_test.dart` |
| 2FA | REQ-xxx (TBD — 2FA, PRD) | Unit, Integration (§7.6), Security (§12.2) | `backend/src/auth/*.spec.ts`, `backend/test/integration/auth-2fa.spec.ts` |
| Direct messaging | REQ-xxx (TBD — DM, PRD) | Unit, Integration, Realtime (§9), E2E J2–J3 | `backend/src/messages/*`, `backend/test/integration/messages.spec.ts`, Patrol `dm_test.dart` |
| Group messaging | REQ-xxx (TBD — groups, PRD) | Unit, Integration, Realtime (§9.6), E2E J4 | `backend/src/conversations/*`, Patrol `group_test.dart` |
| Media upload & display | REQ-xxx (TBD — media, PRD) | Unit, Integration (§7.4), E2E J5, Security (§12.5) | `backend/src/media/*`, `backend/test/integration/media.spec.ts` |
| Voice/video calls (LiveKit) | REQ-xxx (TBD — calls, PRD) | Integration (signalling), E2E J6, Load (§13.4) | Patrol `call_test.dart`, `load/k6/` (signalling) |
| E2EE messaging | REQ-xxx (TBD — E2EE, PRD) | Unit (§10), Integration (§10), E2E J7 | Flutter E2EE tests, `backend/test/integration/e2ee.spec.ts` |
| AI chat (Gateway) | REQ-xxx (TBD — AI chat, PRD) | Unit, Integration (§7.7, §11), E2E J8 | `backend/src/ai-gateway/*`, `backend/src/ai/*`, Patrol `ai_test.dart` |
| AI agents & approvals | REQ-xxx (TBD — agents, PRD) | Unit, Integration (§11.7), E2E J9 | `backend/src/ai/agents/*`, Patrol `agent_test.dart` |
| Push notifications (FCM/APNs) | REQ-xxx (TBD — push, PRD) | Integration (fake endpoint), E2E J11 | Patrol `push_test.dart` |
| Admin dashboard | REQ-xxx (TBD — admin, PRD) | Unit, Integration, E2E (§8.4, J10) | Patrol `admin_test.dart` |
| Accessibility (WCAG 2.2 AA) | REQ-xxx (TBD — a11y, PRD) | Widget (§14.1), E2E, Manual checklist (§14.1) | `mobile/test/` widget tests, release checklist |
| Localisation & RTL (ar/en) | REQ-xxx (TBD — i18n, PRD) | Widget (§14.2–14.3), E2E J12 | `mobile/test/` widget tests, Patrol `i18n_test.dart` |
| Rate limiting & abuse | REQ-xxx (TBD — limits, PRD) | Integration (§12.5), Load (§13) | `backend/test/integration/rate-limit.spec.ts` |
| Quota & billing | REQ-xxx (TBD — quota, PRD) | Unit, Integration (§11.5) | `backend/src/ai-gateway/*`, `backend/test/integration/quota.spec.ts` |

### 19.3 Traceability rules

- A `REQ-xxx` with **no** test at any level is an **uncovered requirement** and is listed as such at the release review (§18.3). It is never silently assumed covered.
- A test with **no** `REQ-xxx` is an **orphan test**: it is either testing unspecified behaviour (in which case the PRD is updated or the test is deleted) or the traceability tag was forgotten (in which case it is added).
- The matrix is reviewed at each release. The review output is a short traceability report: requirements shipped, requirements covered, requirements uncovered, orphan tests. The report is stored with the release notes.

---

## 20. Ownership, Risks & Open Questions

### 20.1 Ownership (to be confirmed at Phase 2 kick-off)

| Responsibility | Proposed owner |
|---|---|
| This strategy document | QA automation |
| Backend test harness (Jest, Testcontainers, fakes) | Backend lead |
| Flutter test harness (`flutter test`, Patrol) | Flutter lead |
| CI pipeline & environments | DevOps / SRE |
| Security test pack & scans | Security reviewer (or QA + backend jointly until a security owner exists) |
| Load tests (k6, LiveKit harness) | Backend lead + DevOps |
| E2EE test vectors & review | Security reviewer + Flutter lead |
| Release gate & traceability report | QA owner / release manager |

Until owners are confirmed, **no gate in §5 is treated as enforced** — an unenforced gate that is claimed as enforced is worse than no gate.

### 20.2 Known gaps & risks (planned work, not hidden)

| # | Gap / risk | Impact if unaddressed | Planned mitigation |
|---|---|---|---|
| G1 | No test suite exists yet (§1, §4.2) | All quality claims are currently unverified | Phase 2 roll-out (§4.5) |
| G2 | No CI pipeline for tests yet (§16) | Gates cannot be enforced | Phase 2 CI implementation |
| G3 | No security scanner configured (§12.7) | Dependency/SAST/DAST gates unenforced | Confirm tools at Phase 2; record switch-on dates in §22 |
| G4 | iOS E2E needs a macOS runner (§8.5) | iOS journeys untested in CI | Confirm runner availability at Phase 2; record as a gap if unavailable |
| G5 | LiveKit call-load harness undefined (§13.4) | Call capacity unmeasured | Define the harness at Phase 2 with the LiveKit deployment |
| G6 | Real-provider behaviour unproven by fakes (§7.7, §11.8) | A provider change could break the gateway undetected by automated tests | Manual, labelled smoke checks; contract monitoring on provider errors in staging |
| G7 | PRD `REQ-xxx` IDs not frozen (§19) | Traceability matrix is structure-only | Fill in §19.2 when the PRD freezes |
| G8 | Multi-instance realtime (Redis pub/sub across instances) may not be testable in a single-process harness (§7.3) | Fan-out across instances unproven | Multi-instance integration job at Phase 2b if the architecture requires it |

### 20.3 Open questions (decisions needed — none are answered by this document)

1. Which Flutter state-management approach is used, and does it change the widget-test patterns in §6.2?
2. `mocktail` vs hand-written fakes for Flutter (§6.4) — decide at Phase 2 implementation.
3. Playwright vs Patrol-web for Flutter web E2E (§8.2) — decide at Phase 2 implementation.
4. Which SAST / SCA / DAST / secret-scanning tools (§12.7)?
5. Exact rate limits, quota numbers, and load targets (§12.5, §13.2) — to be fixed by product + backend, then recorded here as measured baselines.
6. iOS runner availability and Android emulator API levels (§8.5).
7. Who owns security review and the release gate (§20.1)?

---

## 21. Glossary

| Term | Meaning in this document |
|---|---|
| **Test double** | A stand-in for a real dependency in tests: fake, stub, or mock. Always labelled; never presented as the real service. |
| **Fake** | A test double with real, simplified behaviour (e.g. in-memory repository, deterministic AI provider). Preferred over mocks where behaviour matters. |
| **Testcontainers** | Library that starts real infrastructure (PostgreSQL, Redis, MinIO) in Docker containers for integration tests, then tears them down. |
| **MinIO** | S3-compatible object storage used as the S3 test double in tests. |
| **Patrol** | Flutter E2E framework with native interaction support. |
| **k6** | Load-testing tool used for the scenarios in §13. |
| **Idempotency key** | A client-supplied key that makes a retried request execute once. |
| **Outbox** | Client-side queue of messages composed offline, sent in order on reconnect. |
| **Sender key** | Signal group-messaging key: one per sender per group, distributed to members. |
| **Safety number** | Fingerprint of two users' identity keys, used to verify an E2EE conversation. |
| **S0–S4** | Defect severities (§18.2). |
| **REQ-xxx** | A requirement identifier from the PRD (§19). `xxx` is a placeholder until the PRD freezes. |

---

## 22. Revision History

| Version | Date | Change |
|---|---|---|
| v0.1 | 2026-12-01 | Initial strategy (Phase 1). Strategy only — no tests written, run, or passed under this document. Tool choices fixed: Jest (backend), `flutter test` (Flutter unit/widget), Patrol (Flutter E2E), Testcontainers + MinIO (integration), k6 (load). All coverage and load figures are targets, not results. Traceability matrix is structure-only pending PRD `REQ-xxx` freeze. |

---

*End of document. This strategy is a plan. Its value will be proven — or disproven — by the test suite and CI runs built against it in Phase 2, and by the revision history above recording when each gate, scanner, and target was actually switched on or measured.*
