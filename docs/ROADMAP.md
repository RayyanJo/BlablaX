# BlablaX — Product Roadmap

| Field | Value |
|---|---|
| **Document** | `docs/ROADMAP.md` |
| **Version** | v0.2 — Phases 2–10 update (2026-12-01) |
| **Date** | 2026-12-01 |
| **Status** | **Planning document, updated with Phase 2–10 evidence (2026-12-01). Not a build record, not a launch commitment. No runtime phase is Complete.** |
| **Product** | BlablaX — messaging (1:1, groups, communities/channels, voice/video, media) plus AI chat, AI agents, agent-in-group / agent-to-agent (authorized), and workflow automation |
| **Scope of this version** | Phase 1 documentation plus the Phases 2–10 status update (2026-12-01). Phases 2–9 are Partially complete, Phase 10 is In progress; see §5. |

> **Honesty rule for this document.** Nothing in this roadmap claims that any
> runtime feature, service, integration, or deployment exists. Dates in this
> document are limited to the date of this version (2026-12-01). All future
> timing is expressed as **relative sequencing (Phase 1, 2, 3 …)** and as
> **duration estimates labelled as estimates, not promises**. If a later
> version of this roadmap records a phase as complete, it must cite the
> evidence for that claim (merged code, passing tests, review sign-off) — a
> roadmap entry alone is never evidence of completion.

**Phases 2–10 status (2026-12-01).** Backend work in Phases 2–10 is recorded in §5 with test evidence from `backend/BUILD_STATUS.md` (latest: `npm test` 25 suites passed, 2 skipped, 138 tests passed, 6 skipped). No phase is Complete: live Postgres/Redis/Docker verification, E2EE, LiveKit media, push delivery, billing, and any compiled client are blocked or design-only. Mobile/APK is in progress with the outcome pending (see §7).

---

## Contents

1. [How to read this roadmap](#1-how-to-read-this-roadmap)
2. [Shared baseline — the stack this roadmap assumes](#2-shared-baseline--the-stack-this-roadmap-assumes)
3. [Definition of done](#3-definition-of-done)
4. [Phase 0 — Phase 1 documentation set (this delivery)](#4-phase-0--phase-1-documentation-set-this-delivery)
5. [Phased roadmap — Phases 1–10](#5-phased-roadmap--phases-110)
6. [Milestones, dependencies, and critical path](#6-milestones-dependencies-and-critical-path)
7. [Blocked by external credentials and infrastructure](#7-blocked-by-external-credentials-and-infrastructure)
8. [MVP definition — what a usable beta is, and what it is not](#8-mvp-definition--what-a-usable-beta-is-and-what-it-is-not)
9. [Team and roles](#9-team-and-roles)
10. [Estimation approach](#10-estimation-approach)
11. [Risks and mitigations](#11-risks-and-mitigations)
12. [Decision points and go / no-go gates](#12-decision-points-and-go--no-go-gates)
13. [Cross-references](#13-cross-references)
14. [Document control](#14-document-control)

---

## 1. How to read this roadmap

- **Phases are sequential by dependency, not by calendar date.** A phase
  starts when its dependencies are met and its entry criteria are satisfied,
  not on a fixed date. No phase has a committed start or end date in v0.1.
- **Phase 0 and Phase 1 overlap by design — read them as one thing.**
  Phase 0 is the *delivery event* (the nine documents listed in §4 were
  produced). Phase 1 is the *roadmap phase label* for "Docs & foundations".
  Both refer to the same documentation-only work. There is no separate
  Phase 1 build; the foundations work that Phase 1 describes (repository,
  CI, infrastructure) is Phase 2.
- **"Implemented (documentation only)" means exactly that.** A document
  marked this way exists as a written specification. It does not mean the
  feature it describes exists, has been tested, or has been deployed.
- **"Not implemented" is the default status for everything runtime.**
  Until a phase's exit criteria in §5 are met and evidenced, every feature
  in that phase is Not implemented, even if a directory, file stub, or
  dependency entry exists in the workspace. Scaffolding is not a feature.
Feature-level status is tracked in `FEATURE_MATRIX.md`, which records tested
backend parts as Partially implemented / Implemented but not fully tested on
their own evidence; a phase is still not Complete until §3 is fully met.
- **Estimates are ranges, not commitments.** Every duration in §5 and §10
  is a rough estimate. Treat a range such as "4–6 weeks (estimate)" as "we
  currently believe this order of magnitude is plausible, given the
  assumptions in §10". Re-estimate at each go / no-go gate (§12) using
  actual velocity from the phases already completed.
- **Plans are named without prices.** The product plans are Free / Plus /
  Pro / Business / Enterprise. No prices appear in this roadmap, and no
  price is to be hardcoded in code or documentation. Pricing decisions are
  a separate commercial decision, recorded when made — they are not a
  roadmap assumption.
- **If this roadmap and another Phase 1 document disagree**, the more
  specific document governs its own subject (for example
  `ARCHITECTURE.md` governs technical decisions, `PRD.md` governs product
  scope), and the disagreement must be logged as an open question in §14
  and resolved before the affected phase starts.

### Status vocabulary used throughout

| Status | Meaning |
|---|---|
| `Not implemented` | No runtime behaviour exists. The default for all runtime features in v0.1. |
| `Implemented (documentation only)` | The specification document exists. No runtime claim is made. |
| `In progress` | Work has started against a phase's entry criteria; exit criteria are not yet met. |
| `Complete` | All exit criteria for the phase are met **and evidenced** (see §3). Not used for any runtime phase as of the 2026-12-01 update. |
| `Partially complete` | Some exit criteria are met with evidence; others are open. The phase's status note in §5 names what is met and what is not. |
| `Deferred` | Deliberately out of scope for the MVP / beta; see §8. Deferred is a decision, not a failure. |
| `Blocked` | Cannot proceed until the named external dependency in §7 is resolved. |

---

## 2. Shared baseline — the stack this roadmap assumes

This baseline is fixed for v0.1. It is repeated here so that every phase can
be read without re-deriving it, and so that any change to it is visible as a
change to this section (which requires a roadmap version bump and an
architecture decision record). Do not invent a conflicting stack in any
phase plan, design document, or estimate.

| Layer | Baseline |
|---|---|
| **Product** | BlablaX — messaging (1:1, groups, communities/channels, voice/video, media) plus AI chat, AI agents, agent-in-group / agent-to-agent (authorized), workflow automation |
| **Mobile** | Flutter — Android and iOS, one codebase |
| **Web** | Flutter web |
| **Backend** | NestJS 11, TypeScript 5.9, Node.js 22 |
| **Database** | PostgreSQL 16 |
| **Cache / realtime support** | Redis 7.4 |
| **Realtime transport** | Socket.IO 4.8 |
| **Object storage** | S3-compatible storage |
| **Voice / video** | LiveKit WebRTC |
| **Push notifications** | FCM (Android / web) and APNs (iOS) |
| **Containerisation / orchestration** | Docker, Kubernetes |
| **AI Gateway providers** | OpenAI, Anthropic Claude, Google Gemini, OpenAI-compatible self-hosted models |
| **End-to-end encryption** | Signal Protocol / libsignal |
| **Plans** | Free / Plus / Pro / Business / Enterprise — no hardcoded prices |

**What the baseline does not decide.** The baseline names technologies, not
vendors, regions, or accounts: which S3-compatible provider, which LiveKit
deployment (self-hosted vs. managed), which payment provider, which
Kubernetes host, and which observability stack are all decisions to be
recorded in `ARCHITECTURE.md` and in the Phase 2 infrastructure work.
Until those decisions are recorded, no phase may assume a specific vendor.

**Note on the current workspace.** At the time this file was written, the
workspace contained skeletal directory layouts under `backend/` and
`mobile/` (module and feature folder names, and a backend `package.json`
whose description itself labels the contents a "Phase 1 skeleton" with
in-memory fallbacks to be replaced). That skeleton is **not** counted as
implemented functionality anywhere in this roadmap. Phase 2 must audit it
against `ARCHITECTURE.md` and either adopt it explicitly or replace it;
until then it is unadopted scaffolding, and every feature it appears to
name remains Not implemented.

---

## 3. Definition of done

### 3.1 Generic definition of done — applies to every phase

A phase is **Complete** only when **all** of the following are true, with
evidence. Meeting most of them is not completion.

1. **Scope delivered.** Every item listed under that phase's "Key
   deliverables" in §5 exists and behaves as specified in the governing
   document (`PRD.md` for product behaviour, `ARCHITECTURE.md` for
   technical behaviour, `API_SPEC.md` for interfaces, `DATABASE_SCHEMA.md` for
   data).
2. **Tests pass.** The phase's tests pass as defined in
   `TESTING_STRATEGY.md`: unit, integration, and end-to-end coverage for
   the phase's scope, in CI, on a clean checkout. No test is skipped,
   muted, or marked "to be fixed later" without a tracked follow-up that
   the phase owner has accepted in writing.
3. **Documentation updated.** The affected Phase 1 documents are updated
   to match what was actually built, including any deliberate deviation
   from the original specification and the reason for it. This roadmap is
   updated to record the phase as Complete, with the evidence linked.
4. **Security review passed.** The phase's security checklist from
   `SECURITY.md` is completed. Any finding rated high or critical is fixed
   before completion; medium findings have a dated remediation plan.
   No secrets, credentials, or provider keys are present in the
   repository, logs, or documentation.
5. **Observability in place.** The phase's services emit structured logs,
   metrics, and (where applicable) traces as defined in
   `ARCHITECTURE.md`; alerts exist for the failure modes the phase
   introduces; dashboards or queries exist to verify the phase is working
   in a deployed environment.
6. **Operability demonstrated.** The phase can be deployed from a clean
   checkout by following the documented procedure, rolled back, and
   recovered from a failed deploy. Database migrations for the phase are
   reversible or have a documented forward-fix.
7. **Review sign-off.** The phase owner and at least one reviewer who did
   not write the code have reviewed the change and the evidence, and the
   relevant go / no-go gate in §12 (where one applies) has been passed.
8. **No silent scope change.** Anything descoped during the phase is
   recorded in this roadmap as deferred, with the reason and the phase it
   moves to (if any). Undocumented descoping is a failure of the
   definition of done, even if the remaining work passes its tests.

### 3.2 Definition of done for documentation (Phase 0 / Phase 1 only)

Documentation is "Implemented (documentation only)" when:

- the document exists in `docs/`, is complete against its own stated
  contents (no sections left as "TODO" presented as finished work),
- it is internally consistent with the other Phase 1 documents on shared
  facts (stack, plans, phase names, terminology),
- every claim it makes about the current state of the product is honest
  (in v0.1: runtime features are Not implemented),
- it has been read and checked by at least one reviewer other than its
  author, and
- known gaps are listed as open questions, not hidden.

Documentation done-ness never implies runtime done-ness.

### 3.3 What "done" never means in this roadmap

- A feature is not done because a library was added as a dependency.
- A feature is not done because a UI screen exists without the behaviour
  behind it.
- A feature is not done because it works on one developer's machine.
- A phase is not done because its estimated duration elapsed.

---

## 4. Phase 0 — Phase 1 documentation set (this delivery)

Phase 0 is the delivery of the Phase 1 documentation set. It is recorded
here as the starting point of the roadmap so that every later phase can be
traced back to a written specification.

| # | Document | File | Status in this delivery |
|---|---|---|---|
| 1 | Product Requirements Document | `docs/PRD.md` | Implemented (documentation only) |
| 2 | Architecture | `docs/ARCHITECTURE.md` | Implemented (documentation only) |
| 3 | Roadmap (this document) | `docs/ROADMAP.md` | Implemented (documentation only) |
| 4 | Feature Matrix | `docs/FEATURE_MATRIX.md` | Implemented (documentation only) |
| 5 | Testing Strategy | `docs/TESTING_STRATEGY.md` | Implemented (documentation only) |
| 6 | API Specification | `docs/API_SPEC.md` | Implemented (documentation only) |
| 7 | Database Schema | `docs/DATABASE_SCHEMA.md` | Implemented (documentation only) |
| 8 | Security & Privacy | `docs/SECURITY.md` | Implemented (documentation only) |
| 9 | Design System | `docs/DESIGN_SYSTEM.md` | Implemented (documentation only) |

**Sign-off verification (2026-12-01).** All nine files listed above were verified present in `docs/` at Phase 1 sign-off: PRD, ARCHITECTURE, ROADMAP, FEATURE_MATRIX, TESTING_STRATEGY, API_SPEC, DATABASE_SCHEMA, SECURITY, and DESIGN_SYSTEM. An earlier draft of this table wrongly listed `DEPLOYMENT.md` as document 9; that was an error — `DEPLOYMENT.md` was never in the assigned 9-document Phase 1 set and no such file exists. Deployment and operations content is covered in `ARCHITECTURE.md` (Deployment section), not in a separate document. `DESIGN_SYSTEM.md` is document 9 in the Phase 1 set.

**Exit criteria for Phase 0.**

- All nine documents exist in `docs/` and satisfy §3.2.
- The shared baseline in §2 is identical across all nine documents.
- The nine documents agree on phase names, plan names, and terminology.
- This roadmap (v0.1) is accepted as the planning baseline by the
  delivery lead; acceptance is recorded in §14.
- All runtime features remain explicitly labelled Not implemented; no
  document in the set claims otherwise.

**What Phase 0 deliberately does not contain.** No production code, no
deployed service, no user accounts, no provider keys, no app-store
submission, no pricing, and no launch date.

---

## 5. Phased roadmap — Phases 1–10

Each phase below follows the same structure: **Goal** (the outcome, in one
sentence), **Scope** (what is in and, where it matters, what is explicitly
out), **Key deliverables** (the concrete artefacts), **Dependencies**
(what must be true before the phase can start or finish), **Exit criteria**
(the evidence required to call the phase Complete under §3), and **Risks**
(what is most likely to go wrong). Durations are **rough estimates, not
commitments** — see §10 for how they were derived and what would change
them.

### Phase 1 — Docs & foundations (done as docs)

| Item | Detail |
|---|---|
| **Goal** | Establish a single, honest, shared specification for the whole product before any runtime work is counted as progress. |
| **Scope** | The nine documents in §4; the shared baseline in §2; the phase, milestone, MVP, risk, and gate structure in this roadmap. Out of scope: all runtime implementation, all infrastructure provisioning, all vendor accounts. |
| **Key deliverables** | The nine Phase 1 documents; this roadmap v0.1; a logged list of open questions (§14). |
| **Dependencies** | Agreement on the product scope in `PRD.md` and the stack baseline in §2. Nothing else — this phase is intentionally dependency-free so it can be completed first. |
| **Exit criteria** | Phase 0 exit criteria (§4) are met. |
| **Risks** | Documents drifting apart as they are written in parallel (mitigated by the §4 consistency check); the specification being treated as a build (mitigated by the honesty rule on page 1 and the status vocabulary in §1). |
| **Duration** | Complete as documentation in this delivery. No runtime duration applies. |
| **Status** | **Implemented (documentation only).** No runtime phase is complete. |

### Phase 2 — Repo scaffolding & CI

| Item | Detail |
|---|---|
| **Goal** | One monorepo that any engineer can clone, build, test, and deploy from, with CI that fails loudly on broken or untested change. |
| **Scope** | Flutter mobile + Flutter web app skeleton; NestJS 11 backend skeleton; monorepo layout and workspace tooling; Docker Compose for local development (PostgreSQL 16, Redis 7.4, backend, and stubs for S3-compatible storage and LiveKit where a local equivalent exists); lint, format, type-check, unit-test, and build pipelines in CI; environment and secrets handling (no secrets in the repo, ever); branch and review conventions; versioning and changelog conventions. **Out of scope:** any user-facing feature; any production deployment; any provider integration. |
| **Key deliverables** | Monorepo with `mobile/` (Flutter) and `backend/` (NestJS 11, TypeScript 5.9, Node 22); `docker-compose.yml` that brings up the full local stack with one command; CI pipelines (lint, type-check, test, build) with branch protection on the default branch; documented local setup (under 30 minutes for a new engineer, verified by a fresh-clone run); environment template files (`.env.example`) with no real values; ADRs (architecture decision records) for monorepo layout, CI provider, and local-service choices. |
| **Dependencies** | Phase 1 documents, especially `ARCHITECTURE.md` and `ARCHITECTURE.md`. Audit of the existing skeletal `backend/` and `mobile/` layouts: adopt, adapt, or replace them explicitly — do not silently build on unreviewed scaffolding. |
| **Exit criteria** | Fresh clone → `docker compose up` → backend health endpoint responds, Flutter app compiles for Android, iOS (where a Mac runner is available), and web; CI is green on the default branch and fails on an intentionally broken test (verified once, and recorded); no secret or credential is present in the repository history; local setup document is verified by an engineer who did not write it. |
| **Risks** | CI that is green but meaningless (tests that assert nothing); local environment drift between developers ("works on my machine"); the existing skeleton being assumed correct without audit. |
| **Duration** | 2–3 weeks (estimate). |
| **Status** | **Partially complete** (2026-12-01). Evidence: duplicate thin `ai-gateway` module deleted; full `src/ai/` wired into `AppModule`; root `README.md` / `.gitignore` / CI added (`backend/BUILD_STATUS.md`, Phase 2); `npm test` 8 suites / 37 tests, 0 failures; `npm run build` succeeds. Not complete (fails §3): the Docker Compose stack was never run (no Docker on this VM); the Flutter job in CI is explicitly skipped (no SDK); no fresh-clone verification by a non-author; no verified green CI run. |

### Phase 3 — Auth & users & E2EE foundations

| Item | Detail |
|---|---|
| **Goal** | Users can create an account, sign in securely, manage their profile, and establish end-to-end encrypted sessions — before any message content exists to protect. |
| **Scope** | Sign-up and sign-in by the methods specified in `PRD.md` — phone-number SMS OTP and email OTP / magic link, plus email/password where `PRD.md` requires it; session and refresh-token handling; password reset; profile creation and editing; user discovery by the rules in `PRD.md` (and no wider); account deletion and data export hooks required by `SECURITY.md`; Signal Protocol / libsignal integration: identity keys, pre-keys, session establishment, and key verification (safety numbers / fingerprints); encrypted local storage of keys on device; rate limiting and abuse controls on auth endpoints; audit logging for auth events. **Out of scope:** messaging itself (Phase 4); group key management beyond 1:1 sessions (Phase 4); social login (deferred unless `PRD.md` requires it for MVP — see §8). |
| **Key deliverables** | Auth module (NestJS) with tests; user service and profile APIs per `API_SPEC.md`; database schema for users, identities, and keys per `DATABASE_SCHEMA.md`; Flutter sign-up / sign-in / profile flows; libsignal session establishment working end-to-end between two test clients; key-verification UI; documented key-loss and account-recovery behaviour (including what is *not* recoverable by design). |
| **Dependencies** | Phase 2 (repo, CI, local stack). PostgreSQL 16 and Redis 7.4 running locally and in CI. Decisions recorded in `SECURITY.md` on session lifetimes, token storage, and recovery policy. |
| **Exit criteria** | Two test accounts can register, sign in, establish an encrypted session, and verify each other's identity keys; a lost device / lost key scenario behaves exactly as documented (including permanent loss where that is the design); auth endpoints pass rate-limit and abuse tests; no plaintext secret or key material is logged or stored server-side; penetration-test checklist for auth (from `SECURITY.md`) is completed with no high/critical open findings. |
| **Risks** | Getting key management wrong early and having to migrate every user later; recovery UX that silently weakens encryption; OTP/SMS deliverability and cost if phone auth is chosen; session handling bugs that lock users out or keep sessions alive too long. |
| **Duration** | 4–6 weeks (estimate). |
| **Status** | **Partially complete** (2026-12-01). Evidence: email/password auth with rotating refresh + sessions tested (Phase 1: 8 suites / 32 tests); TOTP 2FA fully implemented and tested (`two-factor.spec.ts`, 9 tests, Phase 9–10); auth rate limiting + security audit logging tested (`security.spec.ts`). Not complete: E2EE is design-only — no libsignal import by the Nest app, no sessions/ratchets/Sender Keys, no safety numbers, and no two-client encrypted-session demonstration; phone/SMS OTP, social sign-in, and password reset are not implemented; no live Postgres/Redis; the `apt-get install postgresql redis-server` approval timed out unanswered (open item, see §7). The Phase 3 exit criteria (verified E2EE session between two test accounts, pen-test checklist) are not met. |

### Phase 4 — Core messaging (1:1, groups, media, realtime, offline sync)

| Item | Detail |
|---|---|
| **Goal** | BlablaX works as a messenger: fast, reliable 1:1 and group messaging with media, realtime delivery, and offline sync — the core the rest of the product depends on. |
| **Scope** | 1:1 conversations and group conversations (creation, membership, roles, leaving/removal) per `PRD.md`; text messages, replies, reactions, edits, and deletes (with the E2EE and retention rules from `SECURITY.md`); media messages (images, video, audio, files) via S3-compatible storage with presigned upload/download; message status (sent / delivered / read); typing indicators and presence; Socket.IO 4.8 realtime delivery with Redis-backed scaling; push notifications via FCM/APNs for messages received while offline or backgrounded; offline queueing, local persistence on device, and sync on reconnect (ordering, deduplication, conflict rules); message search within a user's own conversations (scope per `PRD.md`); group E2EE (sender keys / group session management per `ARCHITECTURE.md`). **Out of scope:** communities/channels (Phase 5); voice/video calls (Phase 5); AI features (Phases 6–7); subscriptions (Phase 8). |
| **Key deliverables** | Conversations, messages, and media services (NestJS) with tests; Socket.IO gateway with authentication and Redis adapter; Flutter chat UI for 1:1 and groups, media viewer, and offline behaviour; media pipeline (validation, size/type limits, thumbnailing where specified, virus-scan hook point); push notification integration (FCM/APNs) behind a single notification service; sync protocol documented and tested for the offline/online transitions. |
| **Dependencies** | Phase 3 (auth, users, E2EE sessions). S3-compatible storage available (local-compatible for development, real account for staging). FCM and APNs credentials (see §7 — push is blocked until these exist). `DATABASE_SCHEMA.md` message and media schemas. |
| **Exit criteria** | Two users can exchange text and media 1:1 and in a group, E2EE, with correct delivery/read status; a message sent while the recipient is offline arrives on reconnect, exactly once, in order; a message sent while the sender is offline is queued and delivered on reconnect; media upload/download works within the documented size limits; load test for the messaging path meets the targets in `TESTING_STRATEGY.md` at the Phase 4 scale (targets to be set there, not assumed here); no message content is readable server-side in the E2EE path. |
| **Risks** | Offline sync edge cases (duplicates, reordering, lost messages) — the most common source of "the app ate my message" reports; media costs and abuse (large files, illegal content — moderation hooks must exist even if full moderation is later); group E2EE complexity (member add/remove and key rotation); push notification reliability across Android vendors and iOS background limits. |
| **Duration** | 6–8 weeks (estimate). |
| **Status** | **Partially complete** (2026-12-01). Evidence: 1:1/group messaging, edits/deletes, replies, media presign + complete, search, read receipts, offline queue with live WebSocket e2e (Phase 9–10: 25 suites passed, 2 skipped, 138 tests passed, 6 skipped); Postgres repositories + `npm run migrate` and Redis presence/queue implemented (Phase 3–4: 9 suites passed, 2 skipped, 48 tests passed, 6 skipped). Not complete: E2EE messaging is missing (an exit criterion); push is not delivered (503 `PUSH_NOT_CONFIGURED`); no live Postgres/Redis/S3 verification; no load test against `TESTING_STRATEGY.md` targets; message content is not readable server-side only because nothing is encrypted — the E2EE path does not exist. |

### Phase 5 — Communities / channels & calls (LiveKit)

| Item | Detail |
|---|---|
| **Goal** | BlablaX grows from private messaging into public and semi-public spaces, with voice and video calls that work reliably. |
| **Scope** | Communities and channels (creation, membership tiers, channel types, moderation roles and tools, per `PRD.md`); channel messaging built on the Phase 4 pipeline (including announcement-only channels where specified); voice calls (1:1 and group) and video calls via LiveKit WebRTC; call signalling, ringing, joining/leaving, mute, camera, screen share (if in `PRD.md` MVP scope); call history; push notifications for incoming calls; moderation tooling for communities (report, mute, ban, message removal) and the audit trail for moderation actions; large-group performance considerations for channels. **Out of scope:** AI features; monetisation of communities (Phase 8); livestreaming/broadcast at scale (deferred — see §8). |
| **Key deliverables** | Communities/channels services and APIs; Flutter community and channel UI; LiveKit integration (rooms, tokens, media) with a documented deployment topology; call UI (1:1 and group) with call-quality feedback hooks; moderation tools and audit log; load and call-quality test results against the targets in `TESTING_STRATEGY.md`. |
| **Dependencies** | Phase 4 (core messaging, realtime, push). LiveKit deployment available (self-hosted or managed — decision recorded in `ARCHITECTURE.md` / `ARCHITECTURE.md`). TURN/STUN configuration for NAT traversal. Moderation policy decisions from `PRD.md` and `SECURITY.md`. |
| **Exit criteria** | A community with channels can be created, joined, and moderated; announcement and discussion channels behave as specified; 1:1 and group voice/video calls connect, sustain, and end cleanly, including on mobile networks; an incoming call reliably wakes/rings the recipient (within the limits of the OS and push providers, documented honestly); moderation actions are audited and reversible where specified. |
| **Risks** | Call quality on poor networks and across NATs (TURN costs and reliability); community moderation at scale (abuse, spam, illegal content) without a large trust-and-safety team; channel message volume overwhelming the Phase 4 sync design — load-test before calling this done. |
| **Duration** | 5–7 weeks (estimate). |
| **Status** | **Partially complete** (2026-12-01). Evidence: communities/channels backend tested (`communities.spec.ts`, Phase 5–8); call state machine tested (`calls.spec.ts`, 7 tests, Phase 9–10). Not complete: no LiveKit deployment — `join` returns 503 `LIVEKIT_NOT_CONFIGURED`, so no voice/video call carries media; incoming-call push blocked on FCM/APNs; channel moderation is partial (no slow mode, no channel mute/ban); no call-quality or load tests. |

### Phase 6 — AI Gateway (providers, streaming, quotas)

| Item | Detail |
|---|---|
| **Goal** | One governed gateway through which every AI feature in BlablaX reaches a model — with provider choice, streaming, safety, and cost control built in from the start, not bolted on later. |
| **Scope** | AI Gateway service (NestJS) with provider adapters for OpenAI, Anthropic Claude, Google Gemini, and OpenAI-compatible self-hosted models; model routing and fallback rules; streaming responses (SSE) to clients; per-user and per-plan quotas and rate limits; cost tracking and usage metering hooks for billing (Phase 8); prompt and content safety filtering per `SECURITY.md`; provider-key management (keys held server-side only, rotated, never shipped in clients); AI chat (1:1 chat with a model) in Flutter; conversation history and context handling per `PRD.md`; graceful degradation when a provider is unavailable (error states, fallback provider, or honest "unavailable" messaging — never a fabricated answer). **Out of scope:** autonomous agents and automation (Phase 7); agent-in-group / agent-to-agent (Phase 7); provider-specific features that only one vendor offers (deferred unless `PRD.md` requires them). |
| **Key deliverables** | AI Gateway service with four provider adapters and a common provider interface; streaming endpoint and Flutter streaming UI; quota/rate-limit enforcement with tests; usage-metering events; provider failover behaviour documented and tested; AI safety review (content policy, data handling, retention) signed off per `SECURITY.md`. |
| **Dependencies** | Phase 4 (messaging pipeline — AI chat reuses it). AI provider accounts and keys (see §7). Decisions on default models per plan, recorded without prices. `SECURITY.md` data-handling rules for prompts sent to third-party providers. |
| **Exit criteria** | AI chat works end-to-end against at least two providers (plus the self-hosted-compatible path, tested against a compatible endpoint); streaming delivers partial responses without corruption or duplication; quotas are enforced (a user over quota is refused cleanly, not billed silently); provider outage produces the documented fallback/error behaviour; no provider key is present in any client build; cost per request is observable in logs/metrics. |
| **Risks** | Provider API changes and deprecations; cost runaway (a bug or abuse pattern generating large bills — quotas and alerts are the mitigation, and they must be tested, not assumed); model output quality and safety failures reaching users; data sent to third-party providers conflicting with privacy commitments — the `SECURITY.md` review is a gate, not a formality. |
| **Duration** | 4–6 weeks (estimate). |
| **Status** | **Partially complete** (2026-12-01). Evidence: AI Gateway with four provider adapters, routing/failover, quotas, streaming endpoint, real `JwtAuthGuard` on `/ai/*`, usage metering — all unit-tested (Phases 2, 5–8). Not complete: no live provider call has ever been made (no API keys on this VM); RAG is design-only; cost per request has never been observed against a real provider; the AI safety review is not signed off. |

### Phase 7 — Agent Runtime & automation

| Item | Detail |
|---|---|
| **Goal** | Users can create AI agents that act on their behalf — in 1:1 chat, inside groups, and (where explicitly authorised) agent-to-agent — under clear consent, scope, and audit rules. |
| **Scope** | Agent definitions (name, instructions, model, tools, limits); agent execution runtime with tool-calling; workflow automation (triggers, steps, conditions, scheduled runs) per `PRD.md`; agent-in-group: an agent added to a group only by explicit member/admin action, with its presence and capabilities visible to all members; agent-to-agent: one agent invoking another only where both owners have authorised it, with the authorisation recorded; per-agent permissions/scopes and spending/usage caps; full audit log of agent actions (what ran, on whose behalf, what it touched); human approval steps for high-impact actions (as defined in `PRD.md`); agent management UI in Flutter; kill-switch and revocation (disable an agent and all its authorisations immediately). **Out of scope:** an open agent marketplace (deferred — see §8); agents acting without any human owner; automation that touches billing or account deletion without approval. |
| **Key deliverables** | Agent Runtime service; workflow engine (triggers, steps, scheduling); agent authorisation model and audit log; agent-in-group and agent-to-agent flows with tests for the *unauthorised* paths (an agent that must not act, does not act); Flutter agent creation and management UI; abuse and safety review specific to autonomous action. |
| **Dependencies** | Phase 6 (AI Gateway — agents call models only through the gateway). Phase 4 (groups) and Phase 3 (auth/identity — authorisation is meaningless without reliable identity). Workflow and agent-scope decisions from `PRD.md` and `SECURITY.md`. |
| **Exit criteria** | An agent can be created, given a scoped task, and run it in 1:1 and in a group, with its actions visible and audited; an unauthorised agent-to-agent call is refused and logged; revoking an agent stops all its scheduled and in-flight work; every agent action that touches another user, a group, or an external system is attributable to a human owner in the audit log; the abuse/safety review for autonomous action is signed off. |
| **Risks** | This is the highest-risk phase for trust: an agent that acts beyond its authorisation, leaks data between users, or loops/spams is a product-ending failure, not a bug. Mitigations are authorisation-first design, default-deny scopes, caps, audit, and human approval — all tested from the attacker's perspective, not just the happy path. Secondary risks: workflow reliability (partial failures, retries, idempotency) and runaway automation cost. |
| **Duration** | 6–8 weeks (estimate). |
| **Status** | **Partially complete** (2026-12-01). Evidence: agent CRUD (owner-scoped) + single-step run + human approval flow (single-use, 15-min) + audit log, tested including unauthorised-path refusals (`agent-runtime.spec.ts`, `agents.controller.spec.ts`, Phase 5–8). Not complete: runs are single-step only (one model call, at most one tool call); no real tool executors (all refuse clearly); no agent-in-group add flow; no agent-to-agent delivery; no workflow engine; the abuse/safety review for autonomous action is not signed off. |

### Phase 8 — Subscriptions & admin dashboard

| Item | Detail |
|---|---|
| **Goal** | BlablaX can charge for plans, enforce plan limits honestly, and be operated — by the team and, where applicable, by business customers — through an admin dashboard. |
| **Scope** | Plan entitlements (Free / Plus / Pro / Business / Enterprise) enforced server-side for messaging, media, AI quotas, agents, and communities; subscription checkout, renewal, cancellation, and refund handling via the chosen payment provider; plan changes (upgrade/downgrade) with correct prorating behaviour as defined by the provider and recorded in `PRD.md`; grace periods and dunning (failed-payment handling) per `PRD.md`; admin dashboard (Flutter web and/or web admin UI per `ARCHITECTURE.md`): user management, moderation queue, usage and revenue reporting, feature flags, plan configuration; audit logging for all admin actions; no prices hardcoded anywhere — prices and plan definitions are configuration, changeable without a code deploy where the payment provider supports it. **Out of scope:** pricing decisions themselves (commercial, recorded separately); an agent marketplace (deferred); enterprise SSO/SAML (deferred unless `PRD.md` requires it for the Enterprise plan at launch — see §8). |
| **Key deliverables** | Billing service integrated with the payment provider (webhooks, idempotency, reconciliation); entitlement enforcement with tests proving a Free user cannot exceed Free limits by any API path (not just via the UI); subscription lifecycle flows in Flutter; admin dashboard with role-based access; billing and admin audit logs; documented refund/cancellation policy as implemented. |
| **Dependencies** | Phases 4, 6, and 7 (the things whose limits are being enforced). Payment provider account (see §7). Plan and entitlement definitions from `PRD.md` / `FEATURE_MATRIX.md`. Tax, invoicing, and legal requirements for the launch jurisdictions — to be confirmed before this phase starts, not discovered during it. |
| **Exit criteria** | A test user can subscribe, upgrade, downgrade, and cancel, and entitlements change correctly at each step; a failed payment follows the documented dunning path; webhook replays and duplicates do not double-charge or double-provision; admin actions are restricted by role and audited; entitlement tests pass for every plan tier, including direct API calls that bypass the client. |
| **Risks** | Billing bugs are trust bugs (wrong charges, lost paid access); payment-provider webhook and reconciliation edge cases; entitlement checks missed on a single endpoint undermining the whole plan model; admin dashboard becoming a privileged attack surface — it needs the same security review as auth. |
| **Duration** | 4–6 weeks (estimate). |
| **Status** | **Partially complete** (2026-12-01). Evidence: plans as quota dimensions (`src/subscriptions/plans.ts`, no prices), `PlanService`, quota enforced per real plan (`quota-enforcement.spec.ts`); admin RBAC + user management + reports + audit log tested (`admin-rbac.spec.ts`, Phase 5–8). Not complete: no payment provider (no checkout, renewal, cancellation, refund, or webhooks); entitlement enforcement covers AI token quota only; no admin dashboard UI; no billing tests. |

### Phase 9 — Hardening (security audit, load testing, accessibility)

| Item | Detail |
|---|---|
| **Goal** | Prove, with evidence, that the system built in Phases 2–8 is secure, reliable under load, and usable by people with disabilities — before real users depend on it. |
| **Scope** | Independent (or at minimum independent-reviewer) security audit covering auth, E2EE, AI Gateway, Agent Runtime, billing, and admin; remediation of findings with re-testing; load and stress testing of messaging, media, realtime, calls, and AI paths against the targets in `TESTING_STRATEGY.md`; failure-mode testing (database down, Redis down, provider down, LiveKit down — documented graceful behaviour for each); backup and disaster-recovery drills (restore from backup, measured RTO/RPO); accessibility audit and remediation (Flutter semantics, contrast, keyboard/screen-reader paths on web, per `TESTING_STRATEGY.md`); performance pass on mobile (startup time, battery, data usage) and on the backend (p95 latencies); privacy review (data retention, deletion, export — actually exercised, not just documented). **Out of scope:** new features. Any feature found missing here goes back to its phase or to the deferred list — it is not quietly added during hardening. |
| **Key deliverables** | Security audit report and remediation log; load-test report with measured numbers against targets; disaster-recovery drill report (actual restore, timed); accessibility audit report and fixes; updated runbooks in `ARCHITECTURE.md`; a release candidate that has passed the full test suite in a production-like environment. |
| **Dependencies** | Phases 2–8 substantially complete (hardening tests the real system, not a plan). Staging environment that mirrors production topology. External audit capacity booked in advance (see §7/§12 — audit lead time is a schedule risk). |
| **Exit criteria** | No high/critical security findings open; load targets met with headroom (target headroom defined in `TESTING_STRATEGY.md`); a backup restore has been performed successfully and timed; accessibility audit has no blocking findings; the go / no-go gate G4 (§12) is passed. |
| **Risks** | Audit findings that require architectural rework late in the programme (mitigated by the per-phase security reviews in §3, so Phase 9 should find issues of degree, not of kind); load-test results that force rework of the realtime or sync design; the temptation to waive findings to hit a date — waivers require a named owner, a dated remediation plan, and gate approval (§12). |
| **Duration** | 4–6 weeks (estimate), excluding audit scheduling lead time. |
| **Status** | **Partially complete** (2026-12-01). Evidence: security hardening + rate limits tested (`security.spec.ts`, 9 tests), TOTP 2FA implemented, live WebSocket e2e tests, metrics endpoint, health live/ready split, backup/recovery doc (`backend/BACKUP_RECOVERY.md`). Not complete: no independent/external security audit (E2EE audit outstanding); no load testing; backup restore never rehearsed (RPO/RTO are targets, not guarantees); no accessibility audit; `npm audit` is blocked by a registry-proxy 403, so dependency vulnerability counts are unknown, not zero. |

### Phase 10 — Beta & launch readiness

| Item | Detail |
|---|---|
| **Goal** | Put the MVP (§8) in front of real users in a controlled beta, learn from it, and be ready to launch — or to say no, with reasons, at the gate. |
| **Scope** | Closed beta (invited users, capped numbers, per `PRD.md`); beta feedback collection and triage; onboarding, help, and support paths (in-app help, contact route, known-issues list); app-store submissions (Google Play, Apple App Store) and review remediation; production deployment, monitoring, alerting, and on-call runbooks exercised; incident-response drill; final legal/privacy checks (terms, privacy policy, data-processing terms for AI providers, app-store disclosures); launch checklist and rollback plan; migration/upgrade path for beta users to launch (including what happens to beta data). **Out of scope:** general availability marketing; features deferred in §8; any commitment to a launch date before gate G5 (§12) is passed. |
| **Key deliverables** | Beta build in the stores (or via the distribution route in `ARCHITECTURE.md`); beta feedback log with decisions; production environment running the release candidate with monitoring and alerting live; incident runbooks and a completed incident drill; store listings and screenshots; launch checklist signed off; rollback plan tested (at least as a dry run). |
| **Dependencies** | Phase 9 (hardened release candidate). App-store developer accounts and review (see §7). Production infrastructure (domain, TLS, S3, LiveKit, payment provider live mode). Support capacity for beta users. |
| **Exit criteria** | Beta runs for the period defined at gate G4 with the target number of active users, and the top beta issues are fixed or explicitly deferred with reasons; production monitoring shows the service meeting its targets; the incident drill is completed; store submissions are approved (or review feedback is addressed and resubmitted); gate G5 (§12) is passed. |
| **Risks** | App-store rejection or delay (review times are outside the team's control — submit early, expect at least one rejection cycle); beta feedback revealing a fundamental UX or reliability problem that requires rework (that is what a beta is for — the gate must be allowed to say no); production incidents during beta with no on-call cover. |
| **Duration** | 3–4 weeks (estimate) for the beta-and-readiness work itself, excluding store-review waiting time and any rework the beta uncovers. |
| **Status** | **In progress** (2026-12-01). Only one piece is underway: a separate agent is still running trying to install Flutter and build an APK — outcome pending; `mobile/BUILD_STATUS.md` (2026-12-01) records Flutter NOT installed and the scaffold NOT compiled and says nothing about that attempt. No beta, no store submission, no production deployment, no monitoring/alerting, and no incident drill exist. Gate G5 has not been held. |

**Phase summary (estimates only — see §10).**

| Phase | Focus | Rough duration (estimate) | Status (2026-12-01) |
|---|---|---|
| 0 / 1 | Documentation set & foundations (docs) | Complete as documentation | Complete (documentation only) |
| 2 | Repo scaffolding & CI | 2–3 weeks | Partially complete |
| 3 | Auth & users & E2EE foundations | 4–6 weeks | Partially complete |
| 4 | Core messaging | 6–8 weeks | Partially complete |
| 5 | Communities / channels & calls | 5–7 weeks | Partially complete |
| 6 | AI Gateway | 4–6 weeks | Partially complete |
| 7 | Agent Runtime & automation | 6–8 weeks | Partially complete |
| 8 | Subscriptions & admin dashboard | 4–6 weeks | Partially complete |
| 9 | Hardening | 4–6 weeks | Partially complete |
| 10 | Beta & launch readiness | 3–4 weeks | In progress |
| **Total, if run strictly sequentially** | | **38–54 weeks (rough estimate, not a commitment)** | — |

The sequential total is a ceiling, not a forecast: some work can overlap
(for example, parts of Phase 8 can be prepared while Phase 7 is in flight),
and some work will take longer than estimated. §6 and §10 explain how to
think about the real schedule.

---

## 6. Milestones, dependencies, and critical path

### 6.1 Milestones

| Milestone | Phase | Means (evidence) | Status (2026-12-01) |
|---|---|---|
| **M0 — Specification baseline** | 0 / 1 | Nine documents in `docs/` satisfying §3.2; this roadmap v0.1 accepted. | Complete |
| **M1 — Buildable repo** | 2 | Fresh-clone build + green CI (Phase 2 exit criteria). | Partially complete (repo + CI exist; compose stack unrun, Flutter uncompiled, no fresh-clone verification) |
| **M2 — Secure identity** | 3 | Two users can register, sign in, and establish a verified E2EE session. | Partially complete (auth + TOTP done; E2EE missing) |
| **M3 — Working messenger** | 4 | E2EE 1:1 and group messaging with media, realtime, and offline sync, passing load targets. | Partially complete (messaging works unencrypted; no live infra, no load test, no push) |
| **M4 — Spaces & calls** | 5 | Communities/channels and LiveKit voice/video calls working and moderated. | Partially complete (communities done; calls carry no media) |
| **M5 — Governed AI** | 6 | AI chat through the gateway on ≥ 2 providers, with quotas enforced. | Partially complete (gateway tested; no live provider call) |
| **M6 — Agents that can be trusted** | 7 | Authorised agents acting in 1:1, in groups, and agent-to-agent, fully audited; unauthorised action refused. | Partially complete (single-step agents, no tools, no agent-to-agent) |
| **M7 — Chargeable product** | 8 | Subscriptions, entitlements, and admin dashboard working end-to-end. | Partially complete (quotas + admin done; no billing) |
| **M8 — Hardened release candidate** | 9 | Security audit clean (no high/critical open), load targets met, backup restored, accessibility blocking findings cleared. | Partially complete (hardening partial; no audit, load, or DR proof) |
| **M9 — Beta live** | 10 | Closed beta running with real users on store builds. | Not implemented (In progress — APK build attempt only, outcome pending) |
| **M10 — Launch-ready** | 10 | Gate G5 passed; launch checklist and rollback plan signed off. | Not implemented |

### 6.2 Dependency graph (DAG, in text)

Read `A → B` as "A must be complete before B can be complete" (B may
*start* preparatory work earlier where its own entry criteria allow it, but
it cannot finish without A). No phase depends on a later phase; there are
no cycles in this graph. If a cycle is ever proposed, it is a planning
error, not a clever shortcut.

```text
M0 ──▶ M1 ──▶ M2 ──▶ M3 ──▶ M4 ──▶ M5 ──▶ M6 ──▶ M7 ──▶ M8 ──▶ M9 ──▶ M10
               │         │         │         │
               │         │         └─────────┼──▶ (M5 needs M3 messaging pipeline)
               │         │                   │
               │         └───────────────────┼──▶ (M6 needs M3 groups + M2 identity)
               │                             │
               └─────────────────────────────┼──▶ (M7 enforces limits from M3/M5/M6)
                                             │
                                  (M8 hardens M1–M7; it cannot start in
                                   earnest until M7 exists to harden)
```

Additional dependency notes:

- **M5 (AI Gateway) depends on M3**, not only on M4: AI chat is built on
  the core messaging pipeline. Communities/calls (M4) are not a
  prerequisite for AI chat.
- **M6 (Agent Runtime) depends on M5, M3, and M2.** Authorisation without
  reliable identity (M2) is meaningless, and agents act inside groups
  (M3). M4 is *not* a hard dependency for agents in 1:1 and groups, but
  agents in communities/channels require M4.
- **M7 (subscriptions) depends on M3, M5, and M6** for the limits it
  enforces, and can be *prepared* (provider account, plan definitions,
  billing design) from M3 onwards.
- **M8 (hardening) depends on everything it hardens.** Security and load
  work can and should start earlier (per-phase reviews in §3), but the
  milestone itself cannot be claimed until M7 exists.
- **M9/M10 depend on M8 and on the external items in §7** (store accounts,
  production infrastructure, payment live mode).

### 6.3 Critical path

The critical path — the longest chain of dependencies, and therefore the
chain that determines the earliest possible finish — is:

```text
M0 → M1 → M2 → M3 → M5 → M6 → M7 → M8 → M9 → M10
```

Note that **M4 (communities/calls) is not on the critical path** for the
MVP as defined in §8: the MVP can be reached without communities if
necessary, and M4 can run in parallel with M5/M6 once M3 is complete (it
needs a separate workstream — notably LiveKit and call-quality expertise —
to do so without slowing the critical path). Conversely, **M2 → M3 is the
most fragile link on the critical path**: E2EE and offline sync are the
two areas where a design error discovered late costs the most, because
fixing them can require migrating every user and every stored message.
Protect that link with the Phase 3 and Phase 4 exit criteria and the G2
gate (§12), not with optimism.

Anything that delays a critical-path milestone delays launch by the same
amount unless the downstream work can genuinely start earlier. "Starting
earlier" means preparatory work (design, contracts, test scaffolding) —
not claiming the milestone.

---

## 7. Blocked by external credentials and infrastructure

The following are **outside the team's direct control**. A phase that needs
one of these cannot complete until it exists, and the roadmap's estimates
do not include the time to obtain them. Each item should be requested as
early as the "Request by" column says — waiting until the phase that needs
it is how programmes lose months.

| External dependency | Needed by | Blocks | Request by | Notes |
|---|---|---|---|---|
| AI provider accounts & API keys — OpenAI, Anthropic Claude, Google Gemini | Phase 6 (M5) | AI Gateway integration, testing, and cost measurement | Phase 4 (so keys exist before Phase 6 starts) | Keys are server-side only, held in the secret store, rotated; never in clients or the repo. Self-hosted OpenAI-compatible endpoint is a separate provisioning decision. |
| Apple Developer Program membership | Phase 10 (M9/M10); earlier for TestFlight | iOS beta distribution, App Store submission | Phase 2 | Enrolment involves identity verification by Apple; allow lead time. Also required for APNs (below) in production. |
| Google Play developer account | Phase 10 (M9/M10) | Android beta / production distribution | Phase 2 | Account creation and verification lead time applies. |
| FCM (Firebase Cloud Messaging) credentials | Phase 4 (M3) | Android/web push notifications | Phase 3 | Needed for the offline-message and incoming-call flows, not only for launch. |
| APNs (Apple Push Notification service) credentials / key | Phase 4 (M3) | iOS push notifications, including incoming-call wake | Phase 3 | Requires Apple Developer membership; key handling per `SECURITY.md`. |
| S3-compatible storage account & buckets | Phase 4 (M3) | Media upload/download, backups | Phase 2 (dev/staging) | Local-compatible storage can substitute for development only; staging must use the real provider shape. |
| LiveKit deployment (self-hosted or managed) + TURN/STUN | Phase 5 (M4) | Voice/video calls | Phase 4 | Decision (self-host vs. managed) is recorded in `ARCHITECTURE.md` / `ARCHITECTURE.md` before provisioning. TURN bandwidth is a cost line, not a free resource. |
| Payment provider account (live mode) | Phase 8 (M7) | Subscriptions, checkout, webhooks | Phase 5 | Sandbox/test mode is enough for development; live mode, tax, and payout setup take longer and need legal/finance input. Provider name is a decision to record — this roadmap does not choose one. |
| Domain name + TLS certificates | Phase 10 (M9/M10); staging earlier | Production API, web app, and LiveKit endpoints | Phase 2 (staging domain) | TLS must be automated (renewal monitored), not manual. |
| Kubernetes / hosting environment (staging & production) | Phase 2 (local) → Phase 10 (production) | Deployments beyond local Docker Compose | Phase 2 (staging decision) | Hosting vendor and region are decisions for `ARCHITECTURE.md`; data-residency requirements must be checked before choosing a region. |
| Independent security audit capacity | Phase 9 (M8) | Hardening milestone | Phase 7 | Auditors book out weeks ahead; booking late is a common cause of launch slips. |
| App-store review (Apple & Google) | Phase 10 (M9/M10) | Beta and launch availability | Phase 10 start (submit as early as possible) | Review is outside the team's control; expect at least one rejection/remediation cycle and do not promise a launch date that assumes first-time approval. |
| Legal / privacy inputs (terms, privacy policy, AI-provider data terms, app-store disclosures) | Phases 6–10 | AI data handling, beta, launch | Phase 5 | These are inputs to engineering decisions (retention, disclosures), not paperwork to finish after the build. |

**Rule.** No phase plan may silently assume one of these exists. If an item
in this table is missing when its phase starts, the phase is **Blocked**,
and the roadmap is updated to say so, with the owner and the date it was
requested.

---

### Open approval items (2026-12-01)

Two approval requests timed out unanswered and remain open — neither was retried, per instructions:

1. **npm install approval (Phase 1).** The runtime reported an approval request during `npm install` that timed out unanswered. The install itself completed (712 packages; `npm test` 8 suites / 32 tests passed). If a pending approval card is still visible, it still needs a user/parent-agent decision.
2. **apt-get install postgresql redis-server approval (Phase 3–4).** `apt-get update` ran (exit 0); the follow-up install step required a user approval that timed out unanswered, so `apt-get install postgresql redis-server` was never run and was not retried. There is still no live Postgres/Redis on this VM, and the Phase 3–4 live-database verification still needs a decision from the user/parent agent.

### Mobile / APK build status (2026-12-01)

A separate agent is still running trying to install Flutter and build an APK — outcome pending. `mobile/BUILD_STATUS.md` (2026-12-01) records Flutter NOT installed and the scaffold NOT compiled and says nothing about that attempt, so no APK is claimed anywhere in this roadmap.

## 8. MVP definition — what a usable beta is, and what it is not

The MVP is the **minimum scope for a usable beta** — the smallest product
that is honest to call "BlablaX" and safe to put in front of real users.
It is defined here so that scope arguments during Phases 2–10 have a
written answer. Anything not listed as MVP is either a later phase or
explicitly deferred.

### 8.1 MVP scope (must be present for the beta, M9)

- **Identity and security:** registration, sign-in, profile, and verified
  E2EE 1:1 sessions (Phase 3), with the documented key-loss behaviour.
- **Core messaging:** E2EE 1:1 and group messaging — text, replies,
  reactions, edits/deletes, media (images, video, audio, files) — with
  sent/delivered/read status, typing/presence, realtime delivery, push
  notifications, and offline queueing + sync (Phase 4).
- **Calls:** 1:1 voice and video calls, and group voice calls (Phase 5).
  Group video and screen share are desirable but are **not** MVP blockers
  if they are the only gap — that decision is made at gate G2/G4, not
  silently.
- **AI chat:** 1:1 chat with a model through the AI Gateway, on at least
  one provider, with streaming and per-plan quotas (Phase 6, reduced
  provider scope — see §8.3).
- **Agents (limited):** user-created agents that can act in 1:1 chat with
  scoped tools and an audit trail (Phase 7, reduced scope — see §8.3).
- **Plans and billing:** at least Free and one paid tier working
  end-to-end (subscribe, enforce limits, cancel), with the admin
  dashboard covering user management and moderation (Phase 8, reduced
  scope).
- **Platforms:** Flutter mobile on Android and iOS, and Flutter web —
  with the same core messaging behaviour on each. A platform may lag on a
  non-core feature if that is recorded at the gate, but core messaging
  must work on all three.
- **Quality bar:** the Phase 9 hardening criteria for the MVP scope —
  no high/critical security findings, load targets met, backup restored,
  no blocking accessibility findings.

### 8.2 MVP entry condition

The MVP is not declared at a date; it is declared when **M0–M8 are
complete for the MVP scope** and gate G4 (§12) has been passed. If a
scope item above is not complete, the product is not the MVP — it is a
prototype of the MVP, and must be described that way to beta users.

**Status (2026-12-01): the MVP entry condition is not met.** E2EE, live
Postgres/Redis/S3, call media, push delivery, billing, and any compiled
client are all missing; the product is a backend prototype of the MVP, not
the MVP.

### 8.3 Deliberately deferred (not MVP, not a failure)

These are **decisions**, recorded here so they are not re-litigated as
surprises during the build, and not smuggled back in without a gate
decision.

| Deferred item | Deferred to | Reason |
|---|---|---|
| Communities / channels at full scale (large public communities, advanced moderation tooling, discovery) | After launch (post-MVP phase) | Core private messaging and calls are the product's foundation; large public spaces multiply moderation and load risk before the core is proven. Basic communities/channels from Phase 5 may still ship if complete — the *advanced* tier is what is deferred. |
| Livestreaming / broadcast at scale | After launch | Distinct scaling and moderation problem; not needed to validate the core product. |
| Agent-to-agent at full generality (open agent-to-agent calls between arbitrary agents) | After launch | Authorised agent-to-agent in a controlled form may ship in Phase 7; open/general agent-to-agent is deferred until the authorisation and audit model is proven in production. |
| Open agent marketplace (discover, install, and pay for third-party agents) | After launch | Requires trust, review, payments, and liability decisions that must not be rushed into the MVP. |
| Enterprise SSO / SAML and advanced enterprise admin (SCIM, audit export, custom data residency) | After launch, or as a gated Enterprise add-on if `PRD.md` requires it | Enterprise sales motion is separate from proving the consumer/pro messaging core; building it early dilutes the MVP. |
| Social login (sign in with a third-party identity provider) | After launch, unless `PRD.md` requires it for MVP | Email/phone auth is sufficient for the beta and avoids a third-party identity dependency at launch. |
| Provider-specific AI features available from only one vendor | After launch | The gateway's value is provider choice; single-vendor features create lock-in and uneven behaviour across plans. |
| Advanced analytics / business-intelligence dashboards | After launch | Basic usage and revenue reporting (Phase 8) is enough for the beta; deeper analytics is a post-launch product decision. |
| Native desktop apps (beyond Flutter web) | After launch | Flutter web covers the desktop use case for the beta. |
| End-to-end encrypted *group* video at full scale, if it proves disproportionate | Gate decision at G2 | To be decided on evidence from Phase 5, not assumed either way here. |

**Deferred does not mean deleted.** Each deferred item needs a new decision
(with owner and rationale) to re-enter the roadmap. Until then, no estimate,
no sprint, and no promise may include it.

### 8.4 What the MVP is not

- Not a feature-complete rival to mature messengers on day one. The MVP
  competes on the combination (messaging + governed AI + agents), not on
  matching every feature of every incumbent.
- Not a demo. Beta users' messages, media, and data are real, and the
  privacy, security, and deletion commitments in `SECURITY.md` apply in
  full from the first beta user.
- Not a launch date. The beta is a learning step; launch follows only if
  gate G5 is passed.

---

## 9. Team and roles

Roles, not named people: this roadmap does not name individuals, because
people change and the roadmap should survive that. Staffing numbers are
**not** estimated here — team size is a resourcing decision for the
delivery lead, and the duration estimates in §10 assume a small,
cross-functional team that can staff each phase's roles (see §10.1).
If a role is unstaffed, the phase that needs it is Blocked or at risk, and
that must be recorded, not absorbed silently.

| Role | Needed for | Notes |
|---|---|---|
| **Delivery lead / principal engineer** | All phases | Owns this roadmap, the gates, and the definition of done. The single point of accountability for "is this phase actually complete?" |
| **Product owner / product manager** | Phases 1, 4–10 | Owns `PRD.md` and `FEATURE_MATRIX.md`; makes scope and MVP trade-off decisions; is the decider at the gates. |
| **Backend engineers (NestJS / TypeScript)** | Phases 2–9 | API, realtime, AI Gateway, Agent Runtime, billing. E2EE and sync expertise is required, not optional, for Phases 3–4. |
| **Flutter engineers (mobile + web)** | Phases 2–10 | One codebase, three targets; needs genuine Android, iOS, and web experience — web is not "mobile, but bigger". |
| **Security / cryptography reviewer** | Phases 3, 6, 7, 9 | Reviews E2EE, key management, agent authorisation, and billing. May be a part-time specialist or an external reviewer; must be independent of the code author for gate sign-off. |
| **AI / LLM engineer** | Phases 6–7 | Gateway, provider behaviour, streaming, quotas, agent runtime, safety evaluation. |
| **DevOps / platform engineer** | Phases 2, 5, 9–10 | CI, Docker/Kubernetes, S3, LiveKit, observability, backup/DR, production readiness. |
| **QA / test engineer** | Phases 2–10 | Owns `TESTING_STRATEGY.md` in practice: test design, E2E, load testing, accessibility testing, beta triage. |
| **UI/UX designer** | Phases 3–8, 10 | Messaging, calls, AI chat, agent management, admin dashboard, onboarding, accessibility. |
| **Trust & safety / moderation advisor** | Phases 5, 7, 9–10 | Community moderation, agent abuse, content policy. Part-time in the MVP, but the role must exist — it cannot be "whoever is free". |
| **Legal / privacy advisor** | Phases 6–10 | AI-provider data terms, privacy policy, app-store disclosures, plan/tax questions. Part-time / external. |
| **Support / community (beta)** | Phase 10 | Beta user support and feedback triage. Without this, beta feedback is collected and ignored. |

**Role gaps to watch.** The two hardest roles to hire or borrow for this
programme are (a) an engineer who has actually shipped E2EE messaging
(Phases 3–4) and (b) a security reviewer who can credibly challenge agent
authorisation (Phase 7). If either is unavailable, the honest response is
to slow the affected phase and/or buy external review — not to proceed
without the review and hope the audit in Phase 9 catches it.

---

## 10. Estimation approach

### 10.1 How the estimates in §5 were derived

- **Method:** rough, top-down estimation by phase, expressed as elapsed
  calendar ranges (not person-days), for a small cross-functional team
  that can staff the roles in §9 for the phase in question.
- **What the ranges include:** design, implementation, tests, review,
  documentation updates, and fixing the defects found by the phase's own
  testing. They do **not** include: waiting for external dependencies
  (§7), app-store review time, audit scheduling lead time, beta-user
  feedback rework, or time lost to unstaffed roles.
- **What the ranges assume:** the Phase 1 documents are accurate and
  stay stable during the phase; the stack in §2 does not change
  mid-phase; the team is not split across unrelated work; and the
  definition of done in §3 is applied (so "done" includes tests and docs,
  not just code).
- **Confidence:** low-to-medium, as is normal before any phase has been
  completed. Confidence should rise after Phase 2 (first measured
  velocity) and again after Phase 4 (the largest phase). If it does not
  rise, that is itself a signal, and the gates in §12 exist to act on it.

### 10.2 Rules for using these estimates

1. **Never quote a single number.** Always quote the range, with the
   word "estimate". ("Phase 4 is 6–8 weeks, estimate" — never "Phase 4
   is 7 weeks".)
2. **Never convert a range into a date** without adding the external
   lead times in §7 and the gate time in §12, and labelling the result
   as a forecast, not a commitment.
3. **Re-estimate at every gate** (§12) using actuals: completed-phase
   durations, measured velocity, and the current open-question list.
   The re-estimate replaces the old range in a new roadmap version; the
   old range is kept in the version history (§14) so the team can see
   how its forecasting is doing.
4. **If a phase overruns its range by more than ~50%**, stop and
   re-plan at the next gate (or call an early gate): either the scope,
   the estimate, or the resourcing was wrong, and continuing on the old
   plan compounds the error.
5. **No estimate covers deferred scope** (§8.3). Re-introducing a
   deferred item requires a fresh estimate.
6. **Estimates are not a performance target.** A phase that finishes
   faster than estimated because scope was silently cut has failed its
   definition of done (§3.1, item 8).

### 10.3 What would change the estimates most

- A change to the stack baseline (§2) or to the E2EE design — the two
  most expensive things to change after Phase 3.
- Discovery during Phase 4 that the offline-sync or group-E2EE design
  does not hold at the target scale — this is the single largest
  schedule risk in the programme (see §11).
- AI provider pricing or API changes that force a gateway redesign
  (Phase 6), or safety findings that force an agent redesign (Phase 7).
- App-store or audit lead times (§7) — these are waiting time, not
  work time, and they are the most common reason a "ready" product is
  not a "launched" product.

---

## 11. Risks and mitigations

| # | Risk | Likelihood / impact | Mitigation | Phase(s) |
|---|---|---|---|---|
| R1 | **E2EE design error** (key management, group sessions, or recovery) discovered after users exist — requiring a migration of every user/session. | Medium / Very high | Design and review E2EE before any message exists (Phase 3); independent cryptography review; documented key-loss behaviour; no silent recovery backdoors. | 3, 9 |
| R2 | **Offline sync defects** — duplicates, lost or reordered messages, especially in groups. | High / High | Sync protocol designed and tested from Phase 4 start (not as an afterthought); property-based / chaos tests for offline/online transitions; beta explicitly exercises offline use. | 4, 9, 10 |
| R3 | **Agent acts beyond authorisation** — leaks data, spams, or takes a high-impact action without approval. | Medium / Very high | Default-deny scopes, human approval for high-impact actions, caps, kill-switch, full audit log; adversarial testing of unauthorised paths in Phase 7; safety gate G3. | 7, 9 |
| R4 | **AI cost runaway** — a bug or abuse pattern generates large provider bills. | Medium / High | Quotas and rate limits enforced server-side and tested (Phase 6); cost alerts and hard caps; usage metering observable from day one of Phase 6. | 6, 8 |
| R5 | **Third-party provider failure or change** — AI provider outage/API change, LiveKit issue, payment-provider webhook change. | High / Medium | Provider abstraction (gateway interface, LiveKit behind a service boundary); fallback/error behaviour tested, not assumed; no single-provider feature in the MVP (§8.3). | 5, 6, 8 |
| R6 | **Push/call reliability** — messages or incoming calls not delivered on some Android vendors or iOS background states. | High / Medium | Push integrated in Phase 4 (not left to launch); tested on real devices and networks; honest documentation of OS limits; call-quality feedback in beta. | 4, 5, 10 |
| R7 | **Community / agent abuse** — spam, illegal content, or agent misuse at a scale the team cannot moderate. | Medium / High | Moderation tooling and audit in Phase 5; agent caps and revocation in Phase 7; trust-and-safety role staffed (§9); deferred large public communities (§8.3). | 5, 7, 10 |
| R8 | **Billing errors** — wrong charges, lost paid access, webhook duplicates. | Medium / High | Idempotent webhook handling and reconciliation (Phase 8); entitlement tests that bypass the client; dunning path tested; finance review before live mode. | 8 |
| R9 | **External lead times** — store review, audit booking, provider-account verification, legal review. | High / Medium | Request early per §7; submit to stores as early as possible; never promise a launch date that assumes first-time approval. | 2, 7, 9, 10 |
| R10 | **Scope creep / silent descoping** — the MVP grows until it cannot ship, or shrinks without a decision. | High / High | MVP definition in §8 is the written arbiter; definition of done item 8 (§3.1) forbids undocumented descoping; gates G2/G4 enforce it. | All |
| R11 | **Key-person / key-skill gaps** — no E2EE or agent-safety expertise available when needed. | Medium / High | Identify the gap at Phase 2, not Phase 7; buy external review rather than proceeding unreviewed; slow the phase rather than skipping the review. | 3, 7, 9 |
| R12 | **Data-privacy conflict with AI providers** — prompts or data sent to a third party in a way that breaches the product's own privacy commitments. | Medium / Very high | `SECURITY.md` data-handling review is a gate for Phase 6, not a checklist after it; data terms confirmed with legal before provider use; retention and deletion exercised in Phase 9. | 6, 9 |
| R13 | **Load / scale failure** — realtime, media, or calls degrade at beta or launch scale. | Medium / High | Load targets set in `TESTING_STRATEGY.md`; load testing in Phases 4–5 and again in Phase 9; headroom required at M8, not just "meets target". | 4, 5, 9 |
| R14 | **Accessibility failure** — the product is unusable with a screen reader or keyboard, discovered at launch. | Medium / Medium | Accessibility is in the definition of done from Phase 4 onward (not a Phase 9 surprise); audit in Phase 9 with no blocking findings allowed at M8. | 4–9 |

**Residual risk statement.** Even with these mitigations, the programme
carries irreducible risk in R1, R3, and R12 — the areas where a failure is
a trust failure, not a bug. The gates in §12 exist so that those risks are
re-examined with evidence at each stage, and so that "stop" remains a
real option.

---

## 12. Decision points and go / no-go gates

A gate is a **decision meeting with a written outcome** (go, no-go, or
go-with-conditions), not a status update. Each gate has a decider (the
product owner, with the delivery lead and the relevant specialists), entry
criteria (the evidence that must exist before the gate can be held), and a
recorded decision. A gate that is skipped, or held without its entry
criteria, is a governance failure and must be recorded as such.

| Gate | After | Entry criteria (evidence required) | Decision the gate makes |
|---|---|---|---|
| **G1 — Foundations** | Phase 2 (M1) | Green CI on a fresh clone; local setup verified by a non-author; no secrets in repo history; ADRs recorded. | Is the repo and pipeline sound enough to build the product on? If no: fix the foundations before any feature work. |
| **G2 — Core product** | Phase 4 (M3) | M2 and M3 exit criteria met; E2EE and sync evidence reviewed; load results for the messaging path; MVP scope re-confirmed or explicitly re-scoped. | Is the messenger good enough to be the foundation for calls, AI, and agents? If no: rework the core — do not build AI on a broken messenger. |
| **G3 — AI safety** | Phases 6–7 (M5, M6) | Gateway quotas and provider-failure behaviour evidenced; agent authorisation, audit, and revocation tested from the attacker's perspective; AI data-handling review signed off (R12). | Are AI chat and agents safe and governed enough to reach real users? If no: agents do not ship, even if the code works. |
| **G4 — Release readiness** | Phase 9 (M8) | Security audit with no high/critical open findings; load targets met with headroom; backup restored and timed; accessibility blocking findings cleared; beta plan and support capacity confirmed. | Is the release candidate safe to put in front of beta users? If no: fix, re-audit, and re-hold the gate. |
| **G5 — Launch** | Phase 10 (M9) | Beta feedback triaged with decisions; top beta issues fixed or explicitly deferred; production monitoring meeting targets; incident drill completed; store approvals in hand; launch checklist and rollback plan signed off. | Do we launch, extend the beta, or stop? "Extend the beta" and "stop" are legitimate outcomes. |

**Additional decision points (not gates, but recorded decisions).**

- **D1 — Hosting / vendor decisions** (Phase 2): S3-compatible provider,
  Kubernetes host/region, LiveKit self-hosted vs. managed, payment
  provider. Recorded as ADRs; each decision names its reversibility and
  its cost of change.
- **D2 — Provider and model defaults** (Phase 6): default model per plan
  and fallback order. Recorded without prices; revisable without a
  roadmap change, but a change of *provider set* requires one.
- **D3 — Group video / screen-share scope** (Phase 5, confirmed at G2/G4):
  whether group video and screen share are MVP blockers or post-launch
  (§8.1). Decided on evidence, not preference.
- **D4 — Enterprise scope** (Phase 8): whether SSO/SAML or other
  enterprise features are required for launch, or remain deferred (§8.3).
- **D5 — Beta scope and size** (at G4): how many beta users, which
  platforms first, and what feedback would change the launch decision.

**Go / no-go rules.**

- A "go with conditions" must list each condition, its owner, and its due
  date. An unmet condition at the next gate is a no-go for that gate.
- A no-go is not a failure of the team; it is the gate working. The
  roadmap is updated to record the no-go, the reason, and the rework
  required — the original plan is not quietly rewritten.
- No gate decision may be made on the basis of an estimate. Gates decide
  on evidence (tests, audits, beta data) or they do not decide.

---

## 13. Cross-references

These are the governing Phase 1 documents. This roadmap does not repeat
their contents; where it summarises them, the source document governs.

| Document | Governs | Read it for |
|---|---|---|
| [`PRD.md`](./PRD.md) | Product scope, users, user stories, acceptance criteria, plans | What BlablaX must do, and what "good" looks like for a user. |
| [`ARCHITECTURE.md`](./ARCHITECTURE.md) | Technical design, system boundaries, E2EE, realtime, AI Gateway, Agent Runtime, data and deployment topology | How the system is built, and which decisions are already made. |
| [`FEATURE_MATRIX.md`](./FEATURE_MATRIX.md) | Feature-by-plan and feature-by-phase mapping | Which plan gets which feature, and in which phase each feature lands. |
| [`TESTING_STRATEGY.md`](./TESTING_STRATEGY.md) | Test levels, coverage expectations, load, security, and accessibility testing | What "tested" means for every phase's exit criteria. |
| [`API_SPEC.md`](./API_SPEC.md) | API contracts (REST and realtime) | The interfaces each phase implements against. |
| [`DATABASE_SCHEMA.md`](./DATABASE_SCHEMA.md) | Database schema, entities, and relationships | The data each phase stores and migrates. |
| [`DESIGN_SYSTEM.md`](./DESIGN_SYSTEM.md) | Design system: brand, tokens, typography (Latin Inter, Arabic IBM Plex Sans Arabic), themes, components, accessibility | The visual and interaction decisions the Flutter UI is built against. Document 9 in the Phase 1 set (§4). |
| [`SECURITY.md`](./SECURITY.md) | Security, privacy, E2EE, key management, abuse, and compliance | The rules no phase may break, and the reviews each phase must pass. |
| [`ROADMAP.md`](./ROADMAP.md) | This document — sequencing, milestones, MVP, risks, gates | When things happen, in what order, and what decides whether they ship. |

**If a cross-referenced document changes** in a way that affects scope,
stack, or sequencing, this roadmap must be updated in the same change
(new version, §14) — a silent divergence between the roadmap and the
`PRD.md` / `ARCHITECTURE.md` is a defect in the documentation set.

---

## 14. Document control

### Version history

| Version | Date | Change |
|---|---|---|
| v0.1 | 2026-12-01 | Initial version. Phase 1 — documentation only. All runtime features Not implemented. No committed dates; durations are rough estimates only. |
| v0.2 | 2026-12-01 | Phases 2–10 status update. No runtime phase marked Complete. Phases 2–9 Partially complete, Phase 10 In progress (APK build attempt only). Feature-matrix counts updated (26 Implemented but not fully tested, 52 Partially implemented, 64 Not implemented, 28 Blocked). Open approval items, the blocked `npm audit`, and the pending Flutter/APK outcome recorded. |

### Open questions

These are known gaps at v0.1. They are listed here rather than answered
by guessing. Each must be resolved before the phase it affects starts.

1. **Payment provider choice.** No payment provider is named in v0.1.
   Decides Phase 8 design and the §7 lead time. Owner: delivery lead +
   product owner. Resolve by: Phase 5.
2. **LiveKit topology.** Self-hosted vs. managed LiveKit, and TURN
   provisioning. Decides Phase 5 cost and operations. Owner: platform
   engineer. Resolve by: Phase 4.
3. **S3-compatible provider and hosting vendor/region.** Decides
   `ARCHITECTURE.md` and data-residency answers. Owner: platform engineer.
   Resolve by: Phase 2.
4. **Auth methods and OTP provider.** `PRD.md` requires phone-number SMS
   OTP and email OTP / magic link for sign-up (plus email/password where
   it requires it). The SMS/OTP provider choice, OTP expiry and
   rate-limit values, and email-delivery provider are still open.
   Owner: backend lead + product owner. Resolve by: Phase 3 start.
5. **Enterprise scope at launch (SSO/SAML).** See decision D4 (§12).
   Resolve by: Phase 8 start.
6. **Load-test targets.** The numeric targets (concurrent users, message
   throughput, call quality, p95 latencies) are to be set in
   `TESTING_STRATEGY.md`; this roadmap deliberately does not invent them.
   Resolve by: Phase 4 start.
7. **Beta size and duration.** See decision D5 (§12). Resolve by: gate G4.
8. **Phase 0 handover check and DESIGN_SYSTEM reconciliation — RESOLVED at sign-off (2026-12-01).** All nine documents in §4 were verified present in `docs/` and `DESIGN_SYSTEM.md` is confirmed as document 9. `DEPLOYMENT.md` was never in the assigned Phase 1 set; deployment/operations content is in `ARCHITECTURE.md`.

9. **Live Postgres/Redis on the build VM.** The `apt-get install postgresql redis-server` approval timed out unanswered (see §7). Decide whether to approve it or verify live persistence on another host. Owner: delivery lead. Resolve by: before any phase claims live-database verification.
10. **Flutter SDK install / APK build outcome.** A separate agent is still running; outcome pending. No APK is claimed until `mobile/BUILD_STATUS.md` records a successful build. Owner: delivery lead. Resolve by: Phase 10.
11. **`npm audit` blocked by registry proxy (403).** Dependency vulnerability counts are unknown, not zero. Retry on a host whose registry policy permits audits. Owner: backend lead. Resolve by: Phase 9 completion.
12. **Stale build-status notes outside `docs/`.** `backend/README.md` still says "No 2FA", "Realtime gateway Implemented, not tested", and "AI gateway Interface only — not implemented"; `mobile/BUILD_STATUS.md` still says "2FA is not implemented in the backend" — all contradicted by `backend/BUILD_STATUS.md` Phases 5–10. Those files are outside `docs/` and were not edited in this update; the backend/mobile owners should reconcile them.

### How to update this roadmap

- Bump the version and date, add a row to the version history, and record
  what changed and why. Never edit history in place.
- A phase's status changes from Not implemented only when its exit
  criteria (§5) are met and evidenced; link or cite the evidence.
- A change to the stack baseline (§2), the MVP definition (§8), or the
  gate structure (§12) is a material change: it requires delivery-lead
  and product-owner agreement, and a note in the version history.
- Estimates are updated at gates (§10.2, rule 3). Old ranges are kept in
  the version history so forecasting accuracy is visible.

---

*End of document — BlablaX Roadmap v0.2, 2026-12-01. Phases 2–9 Partially
complete, Phase 10 In progress; no runtime phase is Complete. Planning
document, updated with Phase 2–10 evidence.*
