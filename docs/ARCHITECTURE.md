# BlablaX — System Architecture

| Field | Value |
|---|---|
| Product | BlablaX — messaging + AI communication ecosystem |
| Document | `docs/ARCHITECTURE.md` |
| Version | v0.1 — Phase 1 |
| Date | 2026-12-01 |
| Status | **Documentation only — Not implemented** |
| Audience | Product, backend, Flutter, AI, DevOps, security reviewers |
| Author role | Principal Software Architect (Phase 1 documentation) |

> **Honesty notice — read first.** This document is a design specification only.
> No runtime feature described here is implemented, deployed, tested in
> production, or available to users as part of Phase 1. Every module, flow,
> integration, and limit in this document is a **design decision or a proposal
> to be implemented in a later phase**, unless it is explicitly marked as a
> baseline constraint from the product brief. Do not treat a diagram, an
> interface name, or a table row as evidence that code, infrastructure, or a
> vendor account exists. Where a choice has not yet been made, this document
> says so in the Open Questions section (§16) instead of inventing an answer.
>
> Companion Phase 1 documents: `PRD.md`, `DATABASE_SCHEMA.md`, `API_SPEC.md`,
> `SECURITY.md`, `ROADMAP.md`, `TESTING_STRATEGY.md`. If this document and a
> companion document disagree, the disagreement is a defect: record it, do
> not silently resolve it in code. The authoritative field-level contract is
> `DATABASE_SCHEMA.md`; the authoritative wire contract is `API_SPEC.md`;
> the authoritative threat model and controls are `SECURITY.md`.

---

## Table of contents

1. [Product and architectural goals](#1-product-and-architectural-goals)
2. [Decision log (ADRs)](#2-decision-log-adrs)
3. [System overview](#3-system-overview)
4. [Module inventory — NestJS backend](#4-module-inventory--nestjs-backend)
5. [Module inventory — Flutter clients and admin](#5-module-inventory--flutter-clients-and-admin)
6. [Data flows](#6-data-flows)
7. [Realtime design](#7-realtime-design)
8. [Offline sync and local storage](#8-offline-sync-and-local-storage)
9. [Scalability, caching, and load management](#9-scalability-caching-and-load-management)
10. [AI Gateway and Agent Runtime](#10-ai-gateway-and-agent-runtime)
11. [Storage and media](#11-storage-and-media)
12. [Deployment, environments, and CI/CD](#12-deployment-environments-and-cicd)
13. [Observability](#13-observability)
14. [Technology choices and rejected alternatives](#14-technology-choices-and-rejected-alternatives)
15. [Risks and trade-offs](#15-risks-and-trade-offs)
16. [Open questions](#16-open-questions)
17. [Cross-references and document control](#17-cross-references-and-document-control)
18. [Appendix A — Naming, boundaries, and conventions](#appendix-a--naming-boundaries-and-conventions)
19. [Appendix B — Glossary](#appendix-b--glossary)

---

## 1. Product and architectural goals

### 1.1 What BlablaX is

BlablaX is a messaging and AI communication ecosystem:

- **Messaging:** 1:1 direct messages, groups, communities / channels, voice and
  video calls, and media sharing.
- **AI chat:** a user can chat with AI models through a provider-independent
  gateway (see §10).
- **AI agents:** user-owned agents, agents participating in groups, and
  agent-to-agent interaction — in both cases only when explicitly authorised
  (see §10.5 and `SECURITY.md`).
- **Workflow automation:** user- and workspace-defined automations triggered
  by messages, events, and schedules, executed by the Agent Runtime.
- **Administration:** a Flutter web admin module for plans, quotas, users,
  moderation, audit, and configuration.

### 1.2 Platforms (baseline — fixed)

| Layer | Baseline |
|---|---|
| Mobile clients | Flutter — Android and iOS, one codebase |
| Web client | Flutter web — responsive app |
| Admin dashboard | Flutter web module (part of the same Flutter product surface; see §5.4) |
| Backend | NestJS 11, TypeScript 5.9, Node.js 22 LTS |
| Database | PostgreSQL 16 |
| Cache / realtime coordination | Redis 7.4 |
| Realtime transport | Socket.IO 4.8 WebSockets |
| Object storage | S3-compatible — MinIO locally, AWS S3 in production |
| Voice / video | WebRTC via LiveKit SFU |
| Push | Firebase Cloud Messaging (FCM) + Apple Push Notification service (APNs) |
| Local development | Docker Compose |
| Production hosting | Kubernetes |

### 1.3 Brand and language (baseline — fixed)

- **Product name:** BlablaX. Original identity; no third-party brand is used
  as the product identity.
- **Colours:** primary indigo `#5B5BD6`, secondary teal `#00B8A9`,
  dark background `#0E1116`. Light, dark, and dynamic (system-following)
  themes are required; the palette tokens are defined in the Flutter theme
  layer (§5.2) and must not be hardcoded per screen.
- **Typography:** Latin — Inter; Arabic — IBM Plex Sans Arabic.
- **Languages at launch:** Arabic (RTL) and English (LTR) first. All layouts,
  ordering, icons, and animations must be direction-aware. No screen is
  shipped LTR-only by design (see §5.2).

### 1.4 Plans (baseline — fixed)

Plans are **Free / Plus / Pro / Business / Enterprise**. No prices are stated
in this document and no price is hardcoded anywhere in the design: prices,
quotas, and feature gates are **admin-configurable** data, enforced by the
Subscriptions/Billing module (§4.13) and the AI Gateway's token accounting
(§10.6). A plan change must not require a code deploy or a client release.

### 1.5 Architectural goals, in priority order

1. **Correctness of messaging first.** A message is either durably stored and
   deliverable, or the sender is told it was not sent. Silent loss, silent
   duplication visible to the user, and out-of-order display without repair
   are all treated as defects (see §7.6, §8).
2. **Privacy by architecture.** End-to-end encryption (E2EE) for eligible
   message content uses the Signal Protocol (§1.6). The server is designed
   so that it cannot read E2EE message plaintext; it stores and relays
   ciphertext and metadata only as defined in `SECURITY.md` and
   `DATABASE_SCHEMA.md`. AI features must never silently break that boundary
   (see §10.7).
3. **Provider independence for AI.** No AI provider is load-bearing in the
   architecture. Providers are adapters behind one gateway (§10).
4. **One backend, three client surfaces.** Mobile, web, and admin share the
   same REST + WebSocket API and the same authorisation model. No
   client-specific business logic lives in the API layer.
5. **Horizontal scalability without redesign.** The API is stateless; all
   shared mutable realtime state lives in Redis/PostgreSQL; media lives in
   S3-compatible storage (§9).
6. **Operability from day one of production.** Structured logs, metrics,
   traces, and health checks are part of the architecture (§13), not an
   afterthought added after the first incident.
7. **Small, reviewable modules.** A module owns its tables, its invariants,
   and its public interface. Cross-module access goes through the stated
   interface, never through another module's tables (§4, Appendix A).

### 1.6 End-to-end encryption — scope statement

- **Protocol:** Signal Protocol via libsignal — X3DH for session establishment
  and Double Ratchet for ongoing message encryption; Sender Keys for groups.
- **This document does not invent cryptography.** It does not define new
  primitives, key-derivation steps, or protocol variants. The exact key
  lifecycle, pre-key management, group sender-key distribution and rotation,
  and recovery behaviour are specified in `SECURITY.md` and
  `DATABASE_SCHEMA.md`; implementation must follow libsignal's documented
  behaviour and the referenced Signal specifications.
- **Server role in E2EE:** key distribution (public/pre-keys), ciphertext
  relay and durable storage, and group membership signalling. The server
  never holds E2EE private keys and never receives E2EE plaintext.
- **Non-E2EE surface (by design):** content that must be processed
  server-side — AI chat input/output, agent tool calls, search indexing,
  moderation of public communities, and media transcoding/thumbnails — is
  **not** E2EE plaintext. The client must make that boundary explicit to the
  user before such content is sent (see §10.7 and `SECURITY.md`). No design
  in this document claims E2EE for AI-processed content.

### 1.7 Non-goals for this architecture (Phase 1)

- No federation with other messaging networks.
- No self-hosted push replacement; FCM + APNs are the push path.
- No custom WebRTC SFU; LiveKit is the SFU (see ADR-006).
- No blockchain, token, or cryptocurrency feature.
- No on-device model inference as a product requirement; self-hosted
  inference means a server-side OpenAI-compatible endpoint (vLLM / Ollama)
  behind the AI Gateway (§10.2).
- No microservices split in Phase 1; see ADR-001.

---

## 2. Decision log (ADRs)

Status values: **Accepted** — decided by the Phase 1 baseline and not to be
revisited without a new ADR superseding it. **Proposed** — the recommended
choice in this document, still requiring explicit approval before
implementation; the alternative and the cost of changing later are stated.

| ADR | Decision | Status |
|---|---|---|
| ADR-001 | Modular monolith (NestJS) first; no microservices split in Phase 1 | Accepted |
| ADR-002 | PostgreSQL 16 as the single system of record | Accepted |
| ADR-003 | Redis 7.4 for cache, pub/sub, presence, rate limiting, and job queue backing | Accepted |
| ADR-004 | Socket.IO 4.8 as the realtime transport (with Redis adapter) | Accepted |
| ADR-005 | S3-compatible object storage (MinIO local / AWS S3 prod) | Accepted |
| ADR-006 | LiveKit SFU for voice/video; no self-built SFU | Accepted |
| ADR-007 | Provider-independent AI Gateway with per-provider adapters | Accepted |
| ADR-008 | Signal Protocol via libsignal for E2EE (X3DH + Double Ratchet, Sender Keys for groups) | Accepted |
| ADR-009 | Flutter (mobile + web + admin module) as the single client stack | Accepted |
| ADR-010 | drift / SQLite as the Flutter local cache and outbox store | Accepted |
| ADR-011 | At-least-once delivery + client-side dedup (not exactly-once) | Accepted |
| ADR-012 | Last-writer-wins per field, with server timestamps, for sync conflicts | Accepted |
| ADR-013 | Presigned-URL direct upload to S3-compatible storage | Accepted |
| ADR-014 | Kubernetes in production; Docker Compose for local development | Accepted |
| ADR-015 | OpenTelemetry for tracing; structured JSON logs; Prometheus-style metrics | Proposed |
| ADR-016 | Redis-backed job queue for async work (media processing, notifications fan-out, AI accounting) | Proposed |
| ADR-017 | Full-text / message search via PostgreSQL first; dedicated search engine only if proven necessary | Proposed |
| ADR-018 | Admin as a Flutter web module sharing the client codebase, not a separate stack | Proposed |

### ADR-001 — Modular monolith first

- **Decision:** One NestJS application, organised as strict modules (§4),
  deployed as one service (replicated). No service-per-domain split.
- **Rationale:** The team and the product are at Phase 1. A monolith gives one
  deploy, one transaction boundary for message fan-out, and one place to
  enforce authorisation. The module boundaries in §4 are the seam along
  which a later split would happen, so the monolith does not become a
  big ball of mud by accident.
- **Consequences:** A single bad module can affect availability of the whole
  API; mitigated by bulkheads at the worker/queue level (§9.6) and by keeping
  the realtime gateway and AI Gateway independently scalable in front of /
  beside the monolith (see §3.3). A future split requires an ADR and a
  migration plan; it is not assumed to be free.

### ADR-002 — PostgreSQL 16 as the system of record

- **Decision:** All durable domain state (users, conversations, messages,
  memberships, keys metadata, subscriptions, audit) lives in PostgreSQL 16.
- **Rationale:** Strong consistency and transactions are what message
  fan-out, read receipts, and billing need. JSONB covers the few genuinely
  schemaless payloads (provider metadata, automation definitions) without
  giving up the relational core.
- **Consequences:** PostgreSQL is the scaling bottleneck to watch (§9.3).
  No second primary store is introduced to "fix" that before measurement.

### ADR-003 — Redis 7.4 for ephemeral shared state

- **Decision:** Redis holds cache, Socket.IO pub/sub, presence, typing,
  rate-limit counters, idempotency records, and the job-queue backing store.
- **Rationale:** One well-understood ephemeral store for everything that may
  be lost on restart without data loss, because the durable copy is always
  in PostgreSQL or S3.
- **Consequences:** Redis loss must never equal data loss. Any design that
  keeps the only copy of a fact in Redis is a defect.

### ADR-004 — Socket.IO 4.8 as the realtime transport

- **Decision:** Socket.IO (WebSocket transport, with its fallback) for
  client realtime; Redis adapter for multi-instance fan-out.
- **Rationale:** Rooms, acknowledgement, reconnection, and a mature Redis
  adapter are built in; the team does not need to rebuild presence and
  fan-out on raw WebSockets. The wire protocol is versioned in `API_SPEC.md`.
- **Consequences:** Clients must implement the reconnect/resume protocol in
  §7.4; a raw WebSocket client is not supported.

### ADR-005 — S3-compatible object storage

- **Decision:** MinIO locally, AWS S3 in production, behind one storage
  abstraction in the Media module. Clients never receive storage credentials.
- **Rationale:** Portability between local development and production, and
  no binary data in PostgreSQL.
- **Consequences:** All media access is via presigned URLs with short
  lifetimes (§11.2); the Media module is the only module that talks to
  storage directly.

### ADR-006 — LiveKit SFU for voice/video

- **Decision:** WebRTC media goes through a LiveKit SFU; BlablaX's backend
  issues LiveKit access tokens and enforces who may join a call, but does
  not relay media itself.
- **Rationale:** Building a production SFU (congestion control, simulcast,
  TURN, recording) is a separate product. LiveKit provides it; BlablaX keeps
  signalling, membership, and billing.
- **Consequences:** Call quality and media availability depend on the LiveKit
  deployment (§12.2). Signalling and media are separate failure domains.

### ADR-007 — Provider-independent AI Gateway

- **Decision:** All model calls go through an internal AI Gateway with one
  adapter per provider: OpenAI, Anthropic Claude, Google Gemini, and any
  OpenAI-compatible self-hosted endpoint (vLLM / Ollama). Provider
  credentials live only on the backend, never in clients.
- **Rationale:** Price, quality, latency, and availability differ per
  provider and change over time. The product must be able to route, fail
  over, and add a provider without a client release or a rewrite of chat
  and agent code.
- **Consequences:** The gateway owns routing, failover, streaming
  normalisation, token accounting, and rate limiting (§10). Feature parity
  is the gateway's problem: a provider-specific capability must be modelled
  as a gateway capability with an explicit "unsupported" result, never
  silently emulated.

### ADR-008 — Signal Protocol via libsignal

- **Decision:** E2EE uses the Signal Protocol as implemented by libsignal.
- **Rationale:** A reviewed, standard protocol; inventing a replacement is
  out of scope and unsafe.
- **Consequences:** Client teams must integrate libsignal (or a vetted
  binding) per platform; the server must never be designed to need
  plaintext. Key backup / recovery is a product decision owned by
  `SECURITY.md` and is not improvised here.

### ADR-009 — Flutter as the single client stack

- **Decision:** Flutter for Android, iOS, web, and the admin web module.
- **Rationale:** One UI codebase for three surfaces, one design system, and
  one RTL implementation to get right.
- **Consequences:** Platform-specific work (libsignal bindings, push, call
  audio, background sync) still needs per-platform integration; Flutter
  does not remove that work, it contains it in the platform layer (§5.2).

### ADR-010 — drift / SQLite as the Flutter local cache

- **Decision:** The Flutter client uses **drift on top of SQLite** as its
  local store: conversation/message cache, outbox queue, and sync state.
- **Rationale:** Typed, migratable, queryable offline storage with one
  well-supported Dart API. The outbox and the cache are the same store, so
  a message cannot be "sent" locally and lost before it is persisted.
- **Consequences:** Local schema migrations are a client-release concern
  (§8.5); the local schema mirrors — but is not identical to — the server
  schema in `DATABASE_SCHEMA.md`.

### ADR-011 — At-least-once delivery + client-side dedup

- **Decision:** The server guarantees at-least-once delivery of messages
  and events; clients deduplicate by server-assigned message/event ID and
  by idempotency key. Exactly-once delivery is **not** claimed.
- **Rationale:** Exactly-once over an unreliable network is not achievable
  without unacceptable coupling; at-least-once plus idempotent receivers
  is the honest contract and is testable (§7.6, `TESTING_STRATEGY.md`).
- **Consequences:** Every client mutation path and every event handler must
  be idempotent; a duplicate must be a no-op, never a second visible message.

### ADR-012 — Last-writer-wins per field, with server timestamps

- **Decision:** For synchronisable mutable fields (profile fields, group
  metadata, message edits where supported), conflicts resolve
  last-writer-wins **per field**, ordered by server-assigned timestamp.
  No update is silently discarded without a record (see §8.4).
- **Rationale:** Deterministic, explainable, and sufficient for the fields
  in scope. Per-field (not per-record) resolution limits the blast radius
  of a conflict.
- **Consequences:** This is explicitly **not** a merge strategy for message
  bodies or for concurrent edits to the same field; those cases are
  covered in §8.4 and must surface, not silently overwrite.

### ADR-013 — Presigned-URL direct upload

- **Decision:** Clients upload media bytes directly to S3-compatible
  storage using a short-lived presigned URL issued by the Media module;
  bytes never transit the NestJS API.
- **Rationale:** The API stays stateless and small; large uploads do not
  block API instances or consume API memory.
- **Consequences:** Upload completion must be confirmed to the Media module
  before a message may reference the object (§11.2); an unconfirmed object
  is orphaned and reaped by retention (§11.5).

### ADR-014 — Kubernetes in production; Docker Compose locally

- **Decision:** Local development runs the full stack in Docker Compose;
  production runs on Kubernetes. The two are not expected to be identical;
  they are expected to be **equivalent in service topology** (§12).
- **Rationale:** Compose is the fastest honest local environment; Kubernetes
  is the production scaling and rollout mechanism.
- **Consequences:** Anything that only works in one environment is a defect
  to be fixed in configuration, not worked around in code.

### ADR-015 — OpenTelemetry, structured logs, Prometheus-style metrics (Proposed)

- **Decision (proposed):** OpenTelemetry tracing across API, gateway, and
  workers; structured JSON logs with `trace_id` / `request_id`; metrics in
  Prometheus exposition format.
- **Rationale:** A realtime messaging system cannot be debugged from
  unstructured logs alone; a dropped message needs a trace, not a guess.
- **Cost of changing later:** High if deferred — instrumentation must be
  added at module boundaries from the start (§13).

### ADR-016 — Redis-backed job queue (Proposed)

- **Decision (proposed):** Asynchronous work (media transcoding/thumbnails,
  notification fan-out, AI token accounting, audit exports) runs on a
  Redis-backed job queue with dedicated workers, separate from API
  instances. The specific queue library is a **proposed** choice to be
  confirmed at implementation time (see §9.6 and §16); the queue's
  semantics — durable jobs, retries with backoff, dead-letter handling —
  are part of the architecture regardless of library.
- **Rationale:** Slow work must never block a message send or a socket
  handler.
- **Cost of changing later:** Medium — job payloads must be versioned from
  the first worker (§9.6).

### ADR-017 — Search via PostgreSQL first (Proposed)

- **Decision (proposed):** Message and conversation search is implemented
  on PostgreSQL (full-text search) first. A dedicated search engine is
  introduced only if measured latency, ranking, or scale requires it.
- **Rationale:** One fewer system to operate, secure, and keep consistent
  while the corpus is small; PostgreSQL full-text search is sufficient for
  the Phase 1 query shapes in `API_SPEC.md`.
- **Cost of changing later:** Low if the Search module owns the interface
  (§4.16) and no other module queries search internals directly.

### ADR-018 — Admin as a Flutter web module (Proposed)

- **Decision (proposed):** The admin dashboard is a Flutter web module in
  the same Flutter codebase, behind the same API and the same
  authorisation model, with admin-only routes and roles.
- **Rationale:** One client stack (ADR-009), one design system, and no
  second auth model to keep in sync.
- **Cost of changing later:** Low while the admin surface is small; a
  separate admin stack later would need its own ADR.

---

## 3. System overview

### 3.1 What the system must do, in one paragraph

A user on any client sends a message, a file, or a call request; the backend
authenticates them, authorises the action against the conversation's
membership, durably stores the result in PostgreSQL, fans it out in realtime
to every online participant (and to their other devices), queues a push
notification for offline participants, and records the delivery and read
state. The same backend routes AI chat and agent work through a gateway that
hides which model provider answered, accounts for the tokens used against
the user's plan, and requires human approval before an agent takes an
irreversible action. Voice/video media never passes through the NestJS API:
it flows through LiveKit after the backend has authorised the call.

### 3.2 Logical architecture

```
                              +------------------+
                              |   Push providers |
                              |  FCM  +  APNs    |
                              +--------+---------+
                                       ^  (push, offline devices only)
                                       |
  +----------------+   HTTPS/WSS   +---+---------------------------+   +------------------+
  | Flutter mobile |-------------->|  NestJS API + WebSocket GW    |-->|  LiveKit SFU       |
  | Android / iOS  |               |  (modular monolith, §4)       |   |  WebRTC media      |
  +----------------+               |                               |   |  (signalling via   |
  +----------------+               |  REST  ·  Socket.IO 4.8      |   |   API; media via   |
  | Flutter web    |-------------->|  Auth · rate limit · audit    |   |   LiveKit only)    |
  | responsive app |               +---+-----------+---------------+   +------------------+
  +----------------+                   |           |
  +----------------+                   |           |  (AI calls)
  | Admin (Flutter |                   |           v
  | web module)    |-------------->|  +------------+------------+   +------------------+
  +----------------+               |  AI Gateway + Agent       |-->| Model providers    |
                                   |  Runtime (§10)            |   | OpenAI · Claude ·  |
                                   |  adapters · routing ·      |   | Gemini · vLLM /    |
                                   |  streaming · accounting   |   | Ollama (OpenAI-    |
                                   +------------+------------+   | compatible)        |
                                                |                +------------------+
                                                | (tool calls, approval-gated)
                                                v
                                   +-------------------------+
                                   | Workers / job queue     |
                                   | (Redis-backed, §9.6)    |
                                   | media jobs · notify fan-|
                                   | out · accounting · audit|
                                   +------------+------------+
                                                |
        +-----------------+---------------------+------------------+-----------------+
        |                 |                     |                  |                 |
  +-----v------+   +------v-------+   +---------v--------+  +------v-------+  +------v-------+
  | PostgreSQL |   | Redis 7.4    |   | S3-compatible    |  | LiveKit      |  | FCM / APNs   |
  | 16         |   | cache · pub/ |   | storage          |  | (SFU + TURN) |  | (via Notifi- |
  | system of  |   | sub · presence|   | MinIO local /    |  |              |  | cations mod.)|
  | record     |   | rate limit · |   | AWS S3 prod      |  |              |  |              |
  | (§ DATABASE|   | idempotency ·|   | media objects    |  |              |  |              |
  | _SCHEMA.md)|   | queue        |   | only (§11)       |  |              |  |              |
  +------------+   +--------------+   +------------------+  +--------------+  +--------------+
```

**Reading the diagram:**

- Clients speak **only** to the NestJS API (HTTPS) and its Socket.IO gateway
  (WSS), and to LiveKit (WebRTC) and S3-compatible storage (presigned
  upload/download) with credentials the backend issued for that single
  operation. Clients never talk directly to PostgreSQL, Redis, or a model
  provider.
- The NestJS application is the **only** component that enforces
  authorisation. LiveKit tokens, presigned URLs, and AI routing are all
  issued after an authorisation check in the API.
- PostgreSQL is the only durable system of record. Redis and S3 hold
  derived or ephemeral data; losing Redis must not lose user data (§9.2).

### 3.3 Deployment view (logical — not a claim about any live environment)

```
  Internet
     |
  [ TLS termination / ingress ]            <- Kubernetes Ingress (prod)
     |                                       or Compose reverse proxy (local)
     +--> [ NestJS API replicas x N ] -----> PostgreSQL 16 (primary + replica, §9.3)
     |         |   |   |                   -> Redis 7.4 (pub/sub, cache, queue)
     |         |   |   +-----------------> S3-compatible storage
     |         |   +---------------------> LiveKit SFU (+ TURN)
     |         +-------------------------> FCM / APNs (via Notifications module)
     +--> [ Socket.IO gateway ]  (same NestJS process in Phase 1; see §3.4)
     +--> [ AI Gateway ]         (module inside NestJS in Phase 1; provider
     |                            calls egress only from backend, §10.1)
     +--> [ Workers x M ] ------> same PostgreSQL / Redis / S3
     +--> [ Admin web module ]   (Flutter web, served as static app;
                                  calls the same API as other clients)
```

There is **no production deployment** in Phase 1. The topology above is the
target for the first production deployment (§12.2). Local development uses
the Docker Compose topology in §12.1.

### 3.4 Why the gateway, realtime, and AI live in one deployable (for now)

In Phase 1 the NestJS application contains the REST API, the Socket.IO
gateway, and the AI Gateway as modules of one deployable (ADR-001). That is
a deployment choice, not a blurring of module boundaries:

- The Socket.IO gateway is a **separate NestJS gateway class** with its own
  authentication and room logic (§7); it shares services with REST
  controllers but never bypasses their authorisation checks.
- The AI Gateway is a **separate module** (§4.11) with its own adapter
  interface; REST and agent code call the gateway interface, never a
  provider SDK directly.
- If realtime or AI load later justifies a separate deployable, the module
  boundary is the split line and the split requires a new ADR. The split is
  not designed in this document beyond preserving that boundary.

### 3.5 Request path at a glance

| Request | Path | Authorisation point |
|---|---|---|
| REST call | Client → Ingress → NestJS controller → guard → service → PostgreSQL | JWT guard + per-resource check in the owning module |
| WebSocket event | Client → Socket.IO gateway → gateway auth → room check → service | Socket handshake auth + per-room membership check (§7.2) |
| Media upload | Client → Media module (presigned URL) → S3 direct → confirm to Media module | Presigned URL is scoped to one object, one user, short lifetime (§11.2) |
| Call | Client → Calls module (authorise + LiveKit token) → LiveKit (media) | LiveKit token is scoped to one room, one identity, short lifetime (§6.4) |
| AI chat / agent run | Client → AI Gateway / Agent Runtime → provider adapter → provider | Plan quota + tool-permission + human-approval checks before execution (§10) |
| Admin action | Admin client → Admin module → owning module's service | Admin role + audit record for every mutating action (§4.14, §4.15) |

### 3.6 Trust boundaries

1. **Client ↔ API:** untrusted. Every request is authenticated and
   authorised server-side, even if the client already checked.
2. **API ↔ PostgreSQL / Redis / S3 / LiveKit / providers:** trusted network
   in production (private network / VPC), but credentials are still
   least-privilege and rotated; no credential is ever sent to a client
   except a short-lived, single-purpose token (LiveKit token, presigned URL).
3. **API ↔ model providers:** credentials only on the backend (ADR-007).
   Provider responses are untrusted input: they are validated, size-limited,
   and never executed as code.
4. **Agent Runtime ↔ tools:** tools run in a sandbox with explicit
   permissions (§10.8). An agent cannot reach a tool, a network host, or a
   data set it was not granted.

The full threat model, including E2EE, key management, abuse, and incident
handling, is in `SECURITY.md`. This section states the boundaries; it does
not replace that document.

---

## 4. Module inventory — NestJS backend

### 4.1 How to read this section

- **Responsibility** is what the module owns. If two modules could own a
  behaviour, the one listed here owns it.
- **Dependencies** are the modules (or infrastructure) the module may call.
  A dependency not listed here is not permitted without updating this
  document.
- **Public interface** is what other modules and clients may use: REST
  endpoints (summary only — the contract is `API_SPEC.md`), Socket.IO
  events, and internal service methods. Direct table access across modules
  is forbidden (Appendix A).
- **State:** every module in this section is **Not implemented** in Phase 1.
  The inventory is the build order and the contract for implementation, not
  a description of existing code.

Cross-cutting modules used by all others: **Common** (guards, filters,
interceptors, decorators, structured logger), **Config** (environment-based
configuration, §12.4), **Database** (PostgreSQL connection, migrations,
transaction helper), **Health** (`GET /health`, `/health/ready`,
`/health/live` — see §13.4).

### 4.2 Auth

| | |
|---|---|
| **Responsibility** | Identity, authentication, sessions, and device registration. Issues and validates credentials; owns passwordless / OTP and password flows as defined in `API_SPEC.md` and `SECURITY.md`; owns refresh-token rotation and revocation; owns E2EE identity-key registration metadata (public keys only — never private keys). |
| **Dependencies** | Users (profile lookup), Audit (auth events), Notifications (OTP / verification delivery), Redis (revocation / attempt counters), Config. |
| **Public interface** | REST: register, login, refresh, logout, verify, password reset, device register/deregister, identity-key upload/fetch (public material only). Internal: `AuthService.validateToken()`, `AuthService.requireUser()`, guards `JwtAuthGuard` / `RolesGuard` used by all modules. Socket: handshake authentication for the realtime gateway (§7.2). |
| **Invariants** | A revoked token is rejected everywhere within the revocation propagation bound defined in `SECURITY.md`. A user has no access without a valid session, regardless of client claims. |

### 4.3 Users

| | |
|---|---|
| **Responsibility** | User profiles, display names, avatars, presence-visible profile fields, contacts / address book matching (opt-in, as defined in `PRD.md`), blocking, and user settings that are not conversation-scoped. |
| **Dependencies** | Auth (identity), Media (avatar objects), Audit. |
| **Public interface** | REST: get/update own profile, get public profile by id, search users (permission-gated), block/unblock, contacts sync (opt-in). Internal: `UsersService.getProfile()`, `UsersService.isBlocked()`. |
| **Invariants** | A blocked user cannot message, call, or see presence of the blocker. Profile updates follow the sync/conflict rules in §8.4. |

### 4.4 Conversations

| | |
|---|---|
| **Responsibility** | Conversation records for 1:1, group, community-channel, and AI-chat conversations: creation, membership, roles, metadata, archiving, muting, and conversation-level settings. Owns the conversation as an aggregate; message content belongs to Messages (§4.5). |
| **Dependencies** | Users, Groups (§4.7) for group membership rules, Communities (§4.8) for channel membership rules, Audit. |
| **Public interface** | REST: create/list/get conversation, update metadata, join/leave, member list, mute/archive. Internal: `ConversationsService.assertMember()`, `ConversationsService.getMembers()`, `ConversationsService.resolveRecipients()` (used by fan-out). Socket: `conversation:updated`, `conversation:member_changed`. |
| **Invariants** | Every conversation has at least the membership rule of its type; a user who is not a member cannot read or write it. Deleting/ leaving never deletes other members' history except where `PRD.md` explicitly defines deletion semantics. |

### 4.5 Messages

| | |
|---|---|
| **Responsibility** | Message lifecycle: send, store, edit (where supported), delete (where supported), reactions, replies/threads, delivery and read receipts, and message history pagination. Owns ordering, idempotency, and fan-out orchestration (with Realtime, §4.10-adjacent gateway). |
| **Dependencies** | Conversations (membership/authorisation), Users (blocking), Media (attachments), Search (indexing), Notifications (offline fan-out trigger), Audit. |
| **Public interface** | REST: send message, list history (cursor-paginated), get message, edit, delete, react, mark read. Internal: `MessagesService.send()` (idempotent by idempotency key), `MessagesService.markDelivered()` / `markRead()`. Socket: `message:new`, `message:edited`, `message:deleted`, `message:delivered`, `message:read`, `message:reaction`. |
| **Invariants** | A message is stored in PostgreSQL **before** it is fanned out (§6.1). A message has one server-assigned ID and one server timestamp that define its order. A duplicate send with the same idempotency key returns the original message, never a second message (§7.6). |

### 4.6 Media

| | |
|---|---|
| **Responsibility** | Media objects: presigned upload URLs, upload confirmation, metadata, access control, thumbnails/transcoding jobs, virus-scan hook, and retention/reaping of orphaned objects. The only module that talks to S3-compatible storage. |
| **Dependencies** | Conversations / Messages (attachment authorisation), Workers/queue (transcoding, scanning), Audit. |
| **Public interface** | REST: request upload (returns presigned URL + object id), confirm upload, get media metadata / download URL, delete media. Internal: `MediaService.issueUpload()`, `MediaService.confirm()`, `MediaService.authoriseDownload()`. |
| **Invariants** | No object is downloadable without an authorisation check at request time (§11.3). An unconfirmed upload is never referenceable from a message. |

### 4.7 Groups

| | |
|---|---|
| **Responsibility** | Group conversations: creation, member management, roles (owner / admin / member), invites and invite links, group settings, and group-scoped Sender Key distribution signalling for E2EE groups. |
| **Dependencies** | Conversations (underlying conversation record), Users, Messages (system messages for membership changes), Audit. |
| **Public interface** | REST: create group, add/remove member, change role, invite link create/revoke, update group settings. Internal: `GroupsService.assertAdmin()`, `GroupsService.listMembers()`. Socket: `group:member_added`, `group:member_removed`, `group:updated`. |
| **Invariants** | Membership changes are themselves durable events before they are broadcast. Removing a member revokes their access to future messages; it does not rewrite history except as defined in `PRD.md`. |

### 4.8 Communities

| | |
|---|---|
| **Responsibility** | Communities and channels: community creation, channel hierarchy, channel membership and roles, announcement channels, moderation hooks for public communities, and community-level settings. |
| **Dependencies** | Conversations (channels are conversations of type `channel`), Groups (shared membership patterns where applicable), Users, Admin (moderation), Audit. |
| **Public interface** | REST: create community/channel, join/leave, channel list, role management, community settings. Internal: `CommunitiesService.assertCanPost()` (announcement-channel write check). Socket: `community:updated`, `channel:created`. |
| **Invariants** | In an announcement channel, only authorised roles can post; a failed authorisation is an error, never a silent downgrade to a normal message. |

### 4.9 Calls

| | |
|---|---|
| **Responsibility** | Call signalling and lifecycle: call creation, invite/accept/decline, LiveKit room/token issuance, call state, call history records, and call-related billing/plan checks (minutes/participants per plan, admin-configurable). Media itself is LiveKit's responsibility. |
| **Dependencies** | Conversations (call context and membership), Users (blocking), LiveKit, Subscriptions/Billing (plan limits), Audit. |
| **Public interface** | REST: create call, join call (returns LiveKit token), leave/end call, call history. Internal: `CallsService.issueToken()`. Socket: `call:incoming`, `call:accepted`, `call:declined`, `call:ended`, `call:participant_joined/left`. |
| **Invariants** | A LiveKit token is issued only after membership and plan checks pass, is scoped to one room and one identity, and is short-lived. Ending a call is a durable record before broadcast (§6.4). |

### 4.10 Notifications

| | |
|---|---|
| **Responsibility** | Push and in-app notifications: device-token management, notification fan-out for offline recipients, notification preferences (per conversation, per type), and delivery tracking. Owns the FCM + APNs integration; no other module talks to a push provider directly. |
| **Dependencies** | Users (device tokens), Conversations (mute/preferences), Messages (trigger events), Subscriptions/Billing (no push for suspended accounts, as defined in `PRD.md`). |
| **Public interface** | REST: register device token, update preferences. Internal: `NotificationsService.notifyOffline()` (called by Messages fan-out via queue), `NotificationsService.sendToUser()`. |
| **Invariants** | A muted conversation never generates a push for that user. Push payloads contain no E2EE plaintext and no more content than `SECURITY.md` permits (metadata-minimal by default). |

### 4.11 AI Gateway

| | |
|---|---|
| **Responsibility** | The single entry point for all model calls. Provider adapters, model routing, failover, request/response normalisation, streaming (SSE), token accounting hooks, rate limiting, and provider-credential management. No provider credential leaves this module. |
| **Dependencies** | Subscriptions/Billing (quota), Audit (AI usage records), Users (identity), Config (provider credentials from env/secret store only). |
| **Public interface** | Internal (primary): `AiGatewayService.complete()` (non-streaming), `AiGatewayService.stream()` (SSE stream), `AiGatewayService.countTokens()` (accounting estimate), `AiGatewayService.listModels()` (capability-filtered). REST (client-facing, via the AI chat surface): chat completion endpoints as defined in `API_SPEC.md` — all routed through the gateway, never direct to a provider. Provider adapters implement `ProviderAdapter` (see §10.2). |
| **Invariants** | A model call without a quota check is a defect. A provider failure never leaks provider credentials or raw provider internals to the client (§10.4). |

### 4.12 Agents and Automation

> These are two modules with a shared runtime. They are listed together
> because they share the Agent Runtime (§10.5); their responsibilities and
> interfaces are distinct.

#### 4.12.1 Agents

| | |
|---|---|
| **Responsibility** | Agent definitions, ownership, authorisation, and lifecycle: create/configure an agent, grant it access to a conversation or workspace, agent identity in groups, agent-to-agent authorisation, and agent activity records. |
| **Dependencies** | AI Gateway (model calls), Conversations / Groups (membership), Users (ownership), Audit, Automation (triggered runs). |
| **Public interface** | REST: create/list/get/update agent, grant/revoke conversation access, agent run history. Internal: `AgentsService.assertAuthorised()`, `AgentsService.run()` (delegates to Agent Runtime, §10.5). Socket: `agent:message`, `agent:status`. |
| **Invariants** | An agent acts only within an explicit grant. An agent in a group is visibly an agent to every member. Agent-to-agent interaction requires a grant on **both** sides (§10.5). |

#### 4.12.2 Automation

| | |
|---|---|
| **Responsibility** | Workflow definitions (trigger → conditions → actions), scheduling, execution records, and failure handling. Triggers: message received, message sent, conversation event, schedule, webhook (where defined in `PRD.md`). Actions are executed through the Agent Runtime's tool layer. |
| **Dependencies** | Agents / Agent Runtime (execution), Messages / Conversations (triggers), AI Gateway (model steps), Audit. |
| **Public interface** | REST: create/list/get/update/delete workflow, enable/disable, run history, test run (dry-run where supported). Internal: `AutomationService.onEvent()` (event subscription), `AutomationService.executeRun()`. |
| **Invariants** | A workflow never executes an action its owner could not do directly. A failed run is recorded and surfaced; it is never silently retried into an irreversible action without approval (§10.8). |

### 4.13 Subscriptions / Billing

| | |
|---|---|
| **Responsibility** | Plans (Free / Plus / Pro / Business / Enterprise), entitlements, quotas, upgrades/downgrades, billing-provider integration, invoices, and enforcement points (feature gates, AI quotas, call limits, storage limits). Prices and quotas are data, not code (§1.4). |
| **Dependencies** | Users, AI Gateway (quota consumption), Media (storage quota), Calls (call limits), Audit. Billing-provider integration is an external dependency whose provider and contract are an open question (§16) — this module's **internal** quota/entitlement interface is fixed regardless of which billing provider is chosen. |
| **Public interface** | REST: current plan, available plans, change plan, billing portal link (provider-dependent), usage summary. Internal: `BillingService.getEntitlements()`, `BillingService.checkQuota()`, `BillingService.consumeQuota()` (AI tokens, storage, call minutes). |
| **Invariants** | A quota check happens before the billable action, and consumption is recorded after it. A user is never charged for an action the system refused. |

### 4.14 Admin

| | |
|---|---|
| **Responsibility** | Back-office operations: user management, plan/quota configuration, moderation actions for public communities, feature flags, announcement/broadcast tooling, and operational views of system health. Admin actions are performed **through** the owning module's service, never by direct table writes. |
| **Dependencies** | All modules (via their service interfaces), Audit (every mutating admin action is audited), Auth (admin roles). |
| **Public interface** | REST: admin-only endpoints under `/admin/*` as defined in `API_SPEC.md`. Internal: none that bypass owning modules. |
| **Invariants** | An admin action without an audit record is a defect. Admin access does not grant access to E2EE plaintext (§1.6). |

### 4.15 Audit

| | |
|---|---|
| **Responsibility** | Append-only audit records for security- and billing-relevant events: auth events, admin actions, plan changes, agent grants, automation runs, moderation actions, and AI usage summaries. Owns retention and export of audit data. |
| **Dependencies** | Database (audit tables), Config (retention). Called by every module; depends on none of them (to avoid cycles). |
| **Public interface** | Internal: `AuditService.record()` (fire-and-forget from the caller's perspective; durable via queue — a failed audit write is retried, not dropped). REST (admin only): query/export audit records. |
| **Invariants** | Audit records are append-only: no update or delete path exists in the service. Audit failure never blocks a user-facing message send, but it is alarmed (§13.5). |

### 4.16 Search

| | |
|---|---|
| **Responsibility** | Search over conversations and messages the requesting user is authorised to see: full-text query, filtering, ranking, and result authorisation. Indexing is fed by Messages via an internal event/queue, not by direct table polling by clients. |
| **Dependencies** | Messages, Conversations (authorisation), Database (PostgreSQL full-text search in Phase 1 — ADR-017). |
| **Public interface** | REST: search messages, search conversations/users (permission-gated). Internal: `SearchService.indexMessage()`, `SearchService.search()`. |
| **Invariants** | Search never returns a message from a conversation the requester cannot read. Search indexes only content the server is permitted to process (§1.6) — E2EE plaintext is never indexed server-side. |

### 4.17 Realtime gateway (Socket.IO) — cross-cutting, not a domain module

| | |
|---|---|
| **Responsibility** | Socket.IO server: handshake authentication, room membership, event routing, presence, typing, acknowledgement, and reconnect/resume (§7). It is a transport and routing layer: business rules live in the domain modules, not in gateway handlers. |
| **Dependencies** | Auth, Conversations (room membership), Redis (adapter + presence), all domain modules (for the events they emit). |
| **Public interface** | Socket.IO events as defined in `API_SPEC.md` and §7. Internal: `RealtimeGateway.emitToConversation()`, `emitToUser()`, `emitToRoom()`. |
| **Invariants** | Joining a room requires a membership check at join time and re-validation on reconnect. An event is never emitted before its durable record exists (§6.1). |

### 4.18 Workers / queue consumers

Workers are not a domain module; they are the execution side of the
Redis-backed job queue (ADR-016). Each job type is owned by its domain module
(Media owns transcoding jobs, Notifications owns fan-out jobs, AI Gateway
owns accounting jobs, Audit owns export jobs); the worker host only runs the
handlers. Job payloads are versioned (`job_version` field) and idempotent:
re-running a job must be safe (§9.6).

### 4.19 Module dependency map (summary)

```
  Clients / Admin
        |
  Realtime Gateway ──> Auth ──> Users
        |                 |
  Conversations ──> Groups / Communities
        |
  Messages ──> Media ──> Workers (queue) ──> S3 / LiveKit
        |         |
        +──> Search, Notifications
  AI Gateway ──> Agents ──> Automation
        |            |
  Subscriptions/Billing (quota, enforced by all billable modules)
  Admin ──> (all modules, via service interfaces only)
  Audit <── (all modules, append-only)
```

**Forbidden dependencies (enforced in review, see Appendix A):**

- No domain module imports another domain module's repository/ORM entity
  directly; it calls the owning module's service.
- No module except Media talks to S3. No module except Notifications talks
  to FCM/APNs. No module except AI Gateway talks to a model provider.
- No module except Calls talks to LiveKit.
- Clients never call a provider, storage, or database directly.

---

## 5. Module inventory — Flutter clients and admin

### 5.1 How to read this section

Flutter modules are **feature-first**: each feature owns its presentation
(screens/widgets), application logic (state/notifiers), and data layer
(repositories, local drift tables for that feature). Shared code lives in
`core/` and `shared/` only. Every Flutter module in this section is
**Not implemented** in Phase 1.

State management and navigation choices are **not fixed by this document**
beyond the constraints in §5.2 — the specific state-management library is an
open question (§16) and must be decided once, for all features, before
implementation. What is fixed: features do not share mutable state directly;
they communicate through repositories and explicit events.

### 5.2 Shared core (`core/` + `shared/`)

| Area | Responsibility |
|---|---|
| `core/theme` | Design tokens: colours (`#5B5BD6`, `#00B8A9`, `#0E1116` dark bg, light/dark/dynamic themes), typography (Inter / IBM Plex Sans Arabic), spacing, radii. No screen hardcodes a brand colour. |
| `core/l10n` | Arabic (RTL) + English (LTR) localisations. All strings localised; no user-visible hardcoded English or Arabic string in widgets. Direction-aware layout throughout. |
| `core/network` | HTTP client (REST), Socket.IO client, retry/auth-refresh interceptors, request-id propagation for tracing (§13). |
| `core/storage` | drift / SQLite database setup, migrations, outbox tables, sync-state tables (§8). The single local-store entry point. |
| `core/router` | Route definitions, auth guards, deep links, admin-route guards. |
| `core/errors` | Typed error model mapped from API error codes in `API_SPEC.md`; user-facing messages are localised, never raw server text. |
| `core/constants` / `core/utils` | Non-secret constants, formatting, date/time (timezone-aware), validators. No secret is stored in the client. |
| `shared/` | Reusable widgets (message bubble, avatar, buttons, inputs) built on the theme tokens, used by all features. |

**Platform layer (not a feature):** libsignal bindings, push-token
registration (FCM/APNs), CallKit / ConnectionService integration for calls,
background sync, and secure storage for tokens/keys (platform keystore /
keychain — never plain local storage). Platform code is isolated so a
platform change does not ripple through features.

### 5.3 Feature modules (mobile + web)

| Feature module | Responsibility | Depends on | Public surface |
|---|---|---|---|
| `features/auth` | Login, registration, verification, session refresh, logout, device management, E2EE identity-key handling (client side, via platform libsignal layer). | `core/network`, `core/storage`, `core/router` | Auth screens, session state, `AuthRepository`. |
| `features/chat` (1:1 + messages) | Conversation list, message list, composer, send/receive, receipts, reactions, replies, message search UI, offline outbox UI states. | `features/auth`, `core/storage` (drift cache + outbox), `core/network` (Socket.IO) | Chat screens, `ChatRepository`, `MessageRepository`. |
| `features/groups` | Group creation, member management, roles UI, invites, group settings. | `features/chat`, `core/storage` | Group screens, `GroupsRepository`. |
| `features/communities` | Community/channel browsing, joining, channel list, announcement-channel read UI, moderation UI (where permitted). | `features/chat`, `features/groups` | Community screens, `CommunitiesRepository`. |
| `features/calls` | Call UI, incoming-call handling, LiveKit room join/leave, call history. Media via LiveKit SDK; signalling via API/Socket.IO. | `features/chat`, `core/network` | Call screens, `CallsRepository`. |
| `features/media` | Media picker, upload progress, viewer, download/caching, thumbnail display. Uploads use presigned URLs (§11.2). | `features/chat`, `core/storage` | Media viewer/picker, `MediaRepository`. |
| `features/ai` | AI chat UI, streaming rendering, model picker (gateway-provided list), usage/quota display, AI-chat history. | `core/network`, `core/storage` | AI chat screens, `AiRepository`. |
| `features/agents` | Agent list, agent configuration, grants, agent-in-group indicator, agent run history. | `features/ai`, `features/chat` | Agent screens, `AgentsRepository`. |
| `features/automation` | Workflow list/editor, run history, enable/disable. | `features/agents` | Automation screens, `AutomationRepository`. |
| `features/settings` | Profile, privacy, notifications, appearance (theme), language, plan/subscription, storage, blocked users, data/export. | All (read-only views) | Settings screens, `SettingsRepository`. |
| `features/search` | Global search UI (messages, conversations, users) via the Search module. | `features/chat` | Search screen, `SearchRepository`. |

### 5.4 Admin module (Flutter web)

The admin dashboard is a Flutter web module in the same codebase
(ADR-018, Proposed):

- **Screens (planned):** dashboard/overview, users, plans and quotas,
  moderation queue, audit viewer, feature flags, announcements, system
  health (read-only views of §13 data).
- **Constraints:** admin routes are guarded by the admin role both in the
  router and on every API call; the admin module reuses `core/` and
  `shared/` and calls the same REST API as other clients — it has no
  privileged client-side path and no direct database access.
- **Separation:** admin presentation code lives under its own feature
  directory so it is not shipped in the mobile build's navigation; whether
  it is a separate web entrypoint or a route in the web app is an
  implementation detail to be fixed before implementation (§16).

### 5.5 Client architecture rules

1. **Offline-first for reading.** The conversation and message lists render
   from the drift cache (§8). The network is a sync source, not a render
   dependency.
2. **Outbox for writing.** A send is written to the drift outbox first, then
   attempted; the UI shows the outbox state (queued / sending / sent /
   failed) honestly (§8.2).
3. **No business rule lives only in the client.** The client may pre-check
   (e.g. disable a button) for responsiveness, but the server re-checks
   everything. A client check is never a security control.
4. **E2EE on the client.** Encryption/decryption happens in the client (via
   the platform libsignal layer). Plaintext never leaves the device except
   to an authorised E2EE recipient or — where the user has explicitly chosen
   an AI/agent feature — to the AI Gateway under the rules in §10.7.
5. **One source of truth per screen.** A screen reads from one repository
   stream; duplicate local copies of the same message in two features are a
   defect.

---

## 6. Data flows

Conventions for this section: **solid steps are durable** (PostgreSQL, S3);
**dashed steps are realtime/ephemeral** (Socket.IO, push). Every flow states
its failure behaviour. Sequence diagrams are ASCII; the authoritative field
and error contracts are in `API_SPEC.md` and `DATABASE_SCHEMA.md`.

### 6.1 Send a message — recipient online

**Preconditions:** sender is authenticated; sender is a member of the
conversation; conversation is not blocked for this sender; idempotency key
is supplied by the client (UUID, generated per send attempt — see §7.6).

```
  Sender client            NestJS API / Messages        PostgreSQL
       |                              |                      |
       |  POST /messages              |                      |
       |  {conversation_id,           |                      |
       |   idempotency_key,           |                      |
       |   ciphertext, type}          |                      |
       +----------------------------->|                      |
       |                              | 1. Auth + membership |
       |                              |    + block check     |
       |                              | 2. Idempotency lookup|
       |                              |    (key seen? ->     |
       |                              |     return original) |
       |                              +----->| INSERT message |
       |                              |      | (one row, server|
       |                              |      |  id + timestamp)|
       |                              |<-----+  COMMIT        |
       |                              |                      |
       |                              | 3. Fan-out (after commit only)
       |                              |
       |                       Socket.IO gateway (Redis adapter)
       |                              |
       |  < - - - message:new - - - - + - - -> Recipient client(s)
       |  (all online devices of            (each device, own socket)
       |   every recipient)                  |
       |                              | 4. Delivery receipt path (§6.2)
       |  201 {message}               |
       |<-----------------------------|
```

**Failure behaviour:**

- If the database insert fails, the client receives an error and the
  message is **not** fanned out. No recipient ever sees a message that was
  not durably stored.
- If fan-out partially fails (a recipient instance is unreachable), the
  message is still durable; the recipient recovers it via gap/backfill on
  reconnect (§8.6) and via the delivery-receipt mechanism (§6.2). Fan-out
  failure is logged and metered (§13.5).
- If the sender's request times out after the insert committed, the client
  must retry with the **same** idempotency key and receives the original
  message — never a duplicate (§7.6).

### 6.2 Send a message — recipient offline; receive / deliver / read receipts

```
  Sender / API                  PostgreSQL / Redis          Recipient
       |                              |                          |
       |  (message stored, §6.1)      |                          |
       |  Fan-out finds recipient     |                          |
       |  offline (no socket,         |                          |
       |  presence = offline)         |                          |
       |                              |                          |
       |  Enqueue notification job    |                          |
       |  (queue, ADR-016)            |                          |
       |                              + - - -> FCM / APNs - - ->| push (metadata-
       |                              |                          | minimal, §4.10)
       |                              |                          |
       |                              |        Recipient opens app
       |                              |                          |
       |                              |  Socket connect + resume |
       |                              |  (§7.4, §8.6)            |
       |                              |<-------------------------|
       |                              |                          |
       |  Backfill: messages since    |                          |
       |  last_seen_seq (§8.6)        |                          |
       |                              + - - -> message:new - - ->|
       |                              |    (in order, deduped)   |
       |                              |                          |
       |  Recipient client acks       |                          |
       |  delivery (per message)      |                          |
       |  message:delivered           |                          |
       |< - - - - - - - - - - - - - - -+ - - - - - - - - - - - - -|
       |                              |                          |
       |  Sender sees delivered tick  |  UPDATE receipt row      |
       |  < - - - message:delivered - +-----> PostgreSQL         |
       |                              |                          |
       |  Recipient opens conversation|                          |
       |  message:read                |                          |
       |< - - - - - - - - - - - - - - -+ - - - - - - - - - - - - -|
       |  Sender sees read tick       |  UPDATE receipt row      |
       |  < - - - message:read - - - -+-----> PostgreSQL         |
```

**Receipt semantics (fixed):**

- **Sent** = stored server-side. **Delivered** = at least one of the
  recipient's devices has received it (client ack). **Read** = the recipient
  opened the conversation past that message (client-reported; a read receipt
  is a client claim, validated only as "this user, this conversation").
- Receipts are per (message, recipient) rows in PostgreSQL
  (`DATABASE_SCHEMA.md`). In groups, delivery/read state is per member.
- A receipt for a message the user cannot read is rejected. Receipts are
  idempotent: re-sending the same receipt is a no-op.

### 6.3 Media upload

See §11.2 for the full flow. Summary:

```
  Client -> Media module: request upload (type, size, conversation)
  Media module -> Client: presigned PUT URL + object_id (short-lived, scoped)
  Client -> S3 (direct PUT, bytes never via API)
  Client -> Media module: confirm upload (object_id)
  Media module: verify object exists + size/type, enqueue virus-scan
              + thumbnail/transcode jobs, mark object confirmed
  Client -> Messages: send message referencing confirmed object_id
  Messages: reject if object is unconfirmed, unscanned-failed, or not owned
            by the sender (see §11.4 for scan-failure policy)
```

### 6.4 Voice / video call setup

```
  Caller client              Calls module / API           LiveKit
       |                            |                        |
       | POST /calls                |                        |
       | {conversation_id, type}    |                        |
       +--------------------------->|                        |
       |                            | 1. Membership + block  |
       |                            |    + plan check         |
       |                            | 2. Create call record  |
       |                            |    (PostgreSQL)         |
       |                            +----->| (room created /  |
       |                            |      |  token minted)   |
       |  201 {call_id,             |<-----|                  |
       |       livekit_token,       |                        |
       |       room}                |                        |
       |<---------------------------|                        |
       |                            |                        |
       | Socket: call:incoming - - -+ - - -> Callee client(s) |
       |                            |                        |
       | Callee accepts             |                        |
       | POST /calls/:id/join       |                        |
       +--------------------------->|  (same checks)         |
       |  {livekit_token, room}     +----->|                  |
       |<---------------------------|      |                  |
       |                            |                        |
       | WebRTC media: Client <---->|<----> LiveKit SFU <---->| Callee
       | (audio/video/data via SFU; signalling only via API/Socket)
       |                            |                        |
       | Call ends (hangup / timeout)| UPDATE call record     |
       |< - - - call:ended - - - - -+-----> PostgreSQL        |
```

**Failure behaviour:** if the call record cannot be created, no LiveKit
token is issued. If LiveKit is unreachable, the call fails with an explicit
error — the client must not fall back to an unauthorised peer-to-peer path.
Call history is a durable record, not a socket-only event.

### 6.5 AI streaming chat

```
  Client                   AI Gateway (NestJS)           Provider adapter
       |                            |                          |
       | POST /ai/chat (SSE)        |                          |
       | {conversation_id,          |                          |
       |  messages, model?}         |                          |
       +--------------------------->|                          |
       |                            | 1. Auth + plan quota     |
       |                            |    + rate limit           |
       |                            | 2. Route: model/capability|
       |                            |    -> adapter             |
       |                            +------------------------->| stream tokens
       |                            |< - - - SSE chunks - - - -|
       |                            | 3. Normalise to BlablaX   |
       |                            |    SSE envelope (§10.3)   |
       |  SSE: token deltas         |                          |
       |< - - - - - - - - - - - - - -|                          |
       |  SSE: [DONE] + usage       |                          |
       |<---------------------------|                          |
       |                            | 4. Persist transcript +  |
       |                            |    token accounting       |
       |                            |    (PostgreSQL, via queue)|
```

Streaming details, failover, and the rule that a provider failure mid-stream
produces a clean terminal error (not a silently truncated answer) are in
§10.3–§10.4. The transcript storage rule — what is stored, for how long, and
who can read it — is defined in `PRD.md` / `DATABASE_SCHEMA.md` and
`SECURITY.md`; this document does not invent a retention period.

### 6.6 Agent run (including agent-in-group and agent-to-agent)

```
  Trigger (message / schedule /    Agent Runtime              Tools / AI Gateway
  workflow / direct request)             |                          |
       |                                 |                          |
       +------------------------------->| 1. Load agent definition |
       |                                 | 2. Check grant (scope,    |
       |                                 |    conversation, expiry)   |
       |                                 | 3. Build context (only     |
       |                                 |    data the grant allows)  |
       |                                 | 4. Plan steps              |
       |                                 +----->| model call(s)        |
       |                                 |<-----| (via AI Gateway)     |
       |                                 | 5. For each tool step:     |
       |                                 |    permission check ->     |
       |                                 |    human approval if       |
       |                                 |    required (§10.8) ->     |
       |                                 |    sandboxed execution     |
       |                                 +----->| tool result          |
       |                                 |<-----|                      |
       |                                 | 6. Produce reply/action    |
       |                                 | 7. Persist run record +    |
       |                                 |    audit entry             |
  Result delivered as a message / event   |                          |
  (via Messages, §6.1 — agent output     |                          |
   is a message like any other)           |                          |
       |<--------------------------------|                          |
```

Agent-to-agent: the same flow runs twice (once per agent), and each agent's
grant is checked independently. There is no agent-to-agent channel that
bypasses the Messages module: agent A "talks" to agent B by sending a message
in a conversation both are authorised for, and agent B receives it as a
trigger. That constraint is what makes agent-to-agent traffic auditable.

### 6.7 Group message fan-out

Fan-out is **not** "send N copies and hope". It is:

1. **One durable write** of the message row (PostgreSQL, §6.1).
2. **Recipient resolution** — one query for the conversation's member list
   at send time (`ConversationsService.resolveRecipients()`). Membership
   changes after that instant apply to later messages, not retroactively
   to this one.
3. **Per-recipient delivery records** created in the same transaction as
   the message (or, if the group is large, in a bounded follow-up step —
   see the scaling note below).
4. **Realtime emit** to each online recipient's room(s) via the Redis
   adapter (§7.3). Emit is best-effort; durability is the database.
5. **Offline queue** — one notification job per offline recipient (or one
   batched job per conversation, as decided at implementation; the batching
   choice must not change the per-recipient delivery record).

```
  Sender -> Messages.send() -> INSERT message + delivery rows (txn)
       -> Redis pub/sub -> Socket.IO instances -> online recipients
       -> Queue -> Notifications -> FCM/APNs -> offline recipients
       -> Recipient reconnect -> backfill (§8.6) -> receipts (§6.2)
```

**Scaling note (honest):** a single transaction that inserts one delivery
row per member does not scale to very large communities/channels. The design
therefore distinguishes **groups** (bounded membership; per-member delivery
rows) from **channels** (potentially large; delivery state is per-user
"last read position" rather than per-message rows). The exact membership
threshold at which the model changes, and the channel read-model, are
specified in `DATABASE_SCHEMA.md`; this document does not invent the number
here. See also §9.3 and §15.

---

## 7. Realtime design

### 7.1 Transport and versioning

- **Transport:** Socket.IO 4.8, WebSocket as the primary transport. The
  Socket.IO protocol version and the BlablaX event schema version are
  negotiated at handshake and recorded in `API_SPEC.md`. A client on an
  unsupported event version receives a handshake error with an upgrade
  instruction — it is never silently served a mismatched schema.
- **One gateway, many instances:** Socket.IO instances share state through
  the Redis adapter (ADR-003/004). No in-memory map on one instance is
  treated as global truth.
- **REST remains the source of truth for mutations.** Socket events are for
  delivery and signalling. A client must not "send a message" by emitting a
  socket event that bypasses the REST send path's idempotency and
  authorisation; the socket send path, if one is offered in `API_SPEC.md`,
  must call the same `MessagesService.send()` as REST.

### 7.2 Connection lifecycle and authentication

```
  Client                          Socket.IO gateway
    |                                    |
    | CONNECT (WSS)                      |
    | {token (JWT), device_id,           |
    |  client_event_version}             |
    +----------------------------------->|
    |                                    | 1. Validate JWT (Auth)
    |                                    | 2. Check device/session
    |                                    | 3. Load memberships ->
    |                                    |    join rooms (§7.3)
    |                                    | 4. Mark presence online
    |                                    |    (Redis, §7.5)
    | CONNECT_OK {socket_id,             |
    |   server_time, resume_token}        |
    |<-----------------------------------|
    |                                    |
    | ... events ...                     |
    |                                    |
    | DISCONNECT (any reason)            |
    |----------------------------------->|
    |                                    | Mark presence offline
    |                                    | (after grace period,
    |                                    |  §7.5); keep resume
    |                                    |  token valid for the
    |                                    |  resume window (§7.4)
```

- **Authentication is at handshake, not per event.** A socket without a
  valid token is rejected. Token expiry mid-connection is handled by the
  client refreshing and re-handshaking; the server closes an expired
  session with a specific error code, not a silent drop.
- **One user, many sockets.** Each device has its own socket. A user-level
  event goes to all of the user's sockets; a device-level event goes to one.
- **No anonymous sockets.** There is no unauthenticated realtime channel in
  this design.

### 7.3 Rooms

| Room | Members | Purpose |
|---|---|---|
| `user:{user_id}` | All sockets of one user | User-level events: conversation updates, call invites, agent status, quota notices. |
| `conversation:{conversation_id}` | Sockets of current members of that conversation | `message:new`, receipts, typing, member changes. |
| `device:{device_id}` | One socket | Device-specific delivery (e.g. a message sent from another device). |
| `call:{call_id}` | Participants of one call | Call signalling events. |
| `admin:{scope}` (admin only) | Admin sockets with that scope | Operational events (proposed; scope-gated). |

**Room rules:**

- Join is server-side only: the server joins a socket to a room after a
  membership check. A client cannot join an arbitrary room by name.
- Membership is re-validated on reconnect and on membership-change events:
  a removed member's sockets leave the room immediately (the server emits
  the removal, then leaves the room; ordering is defined so the removed
  member does not receive messages sent after removal).
- Rooms are **routing**, not authorisation. The domain service re-checks
  authorisation before emitting; a room bug alone must not leak a message.

### 7.4 Reconnect and resume

- The client reconnects with exponential backoff and jitter (parameters in
  `API_SPEC.md`; the values are client constants, not server config).
- On reconnect the client presents its **resume token** and its
  **last-seen sequence** per conversation (see §8.6). The server:
  1. re-authenticates,
  2. re-joins rooms based on current membership,
  3. returns any missed events/messages since the last-seen sequence
     (backfill, §8.6).
- **Resume window:** a bounded period (to be fixed in `API_SPEC.md` —
  not invented here) during which a resume token is valid. After the window,
  the client does a full sync (§8.6). A resume is an optimisation; full sync
  is the correctness fallback and must always work.
- The client must handle the case where the server has no record of the
  resume token (e.g. after a deploy): it falls back to full sync without
  user-visible data loss.

### 7.5 Presence and typing

- **Presence states:** `online`, `offline`. (`away`/`busy` are product
  decisions for `PRD.md`; they are not assumed here.) Presence is stored in
  Redis with a TTL and a heartbeat; a missed heartbeat past the TTL marks
  the user offline. A short grace period on disconnect avoids flapping
  when a device briefly switches networks.
- **Presence visibility** follows blocking and privacy settings: a blocked
  user does not receive presence, and a user who disables presence sharing
  (if `PRD.md` offers it) appears offline. Presence is never a substitute
  for delivery receipts.
- **Typing indicators:** `typing:start` / `typing:stop` per conversation,
  broadcast to room members only, rate-limited (a client that spams typing
  events is throttled — §9.5), and auto-expiring server-side so a crashed
  client does not leave a permanent "typing…" indicator. Typing state lives
  only in Redis; it is never persisted to PostgreSQL.

### 7.6 Ordering, idempotency, and dedup

- **Server ordering is authoritative.** Every message carries a
  server-assigned, monotonically increasing sequence **per conversation**
  (the exact column is defined in `DATABASE_SCHEMA.md`) plus a server
  timestamp. Clients display in server-sequence order, not arrival order
  and not client-timestamp order.
- **Client ordering on arrival:** an event that arrives out of order is
  held briefly for its predecessor or triggers a gap fill (§8.6); it is
  never displayed in a position that implies a false order once the gap
  is known.
- **Idempotency keys:** every mutating client request (send message, react,
  mark read, create conversation) carries a client-generated idempotency
  key (UUID). The server stores `(key, user, operation, result)` and, on a
  repeat, returns the stored result. Keys are retained for a bounded
  period defined in `API_SPEC.md`; a repeat after expiry is treated as a
  new operation and must be handled by the client's dedup (§8.2).
- **At-least-once + client dedup (ADR-011):** the server may deliver an
  event more than once (reconnect replay, adapter retry). The client
  deduplicates by server message/event ID before rendering or persisting.
  A duplicate must never create a second row in drift, a second
  notification, or a second visible message.
- **What "exactly-once" would require, and why it is not claimed:** a
  distributed exactly-once guarantee across client, load balancer, API
  instances, and Redis is not achievable without two-phase coordination
  that would make message send unacceptably slow and fragile. The design
  is honest about at-least-once and puts the dedup burden where it is
  cheap: the client and the idempotency store.

---

## 8. Offline sync and local storage

### 8.1 Local store — chosen design (ADR-010)

The Flutter client uses **drift/SQLite** as its local store — drift on top of SQLite.

| Local table group | Purpose |
|---|---|
| `conversations` (cache) | Conversation metadata, last message preview, unread count, mute/archive flags — mirrors server state, keyed by server ID. |
| `messages` (cache) | Message rows with server ID, server sequence, ciphertext, status, receipts. The local copy is a cache; the server is authoritative. |
| `outbox` | Unsent / unacknowledged mutations: send-message, edit, reaction, read receipt. Each row has a client mutation ID (= idempotency key), payload, attempt count, and state (`queued`, `sending`, `failed`). |
| `sync_state` | Per-conversation `last_seen_seq`, per-user sync cursor, and the last full-sync timestamp. |
| `media_cache` | Local media metadata, download state, and cache-eviction bookkeeping (bytes are files on disk, tracked here — not BLOBs in SQLite, except small thumbnails where the implementation chooses to). |
| `keys` (platform) | E2EE key material lives in **platform secure storage** (keystore/keychain), not in drift, except for non-sensitive key identifiers. This is a security requirement, not an optimisation (`SECURITY.md`). |

The drift schema is versioned with migrations. A migration that cannot run
(e.g. corrupt local database) falls back to a **clear-and-resync** path that
is explicit to the user (their server-side data is unaffected); silent
local-data loss without a resync is a defect.

### 8.2 Outbox queue

```
  User taps Send
       |
       v
  1. Write to drift outbox (queued) + render optimistically
     in the message list with state "sending"
       |
       v
  2. Attempt send (REST, with idempotency key = outbox row id)
       |-- success -> mark outbox row sent, replace optimistic
       |              row with server message (server id + seq)
       |-- retryable failure (network / 5xx / timeout)
       |     -> backoff, retry; keep "sending"/"queued" state
       |-- non-retryable failure (4xx: not a member, blocked,
       |     quota, validation) -> mark failed, show error,
       |     offer retry/edit; never auto-retry a 4xx
       |
       v
  3. On app restart / reconnect: drain outbox in original order
     (per conversation), oldest first.
```

**Rules:**

- The outbox is the **only** place an unsent message exists. A message
  that is only in memory and not in the outbox is a lost message.
- Order is per conversation: messages in one conversation are sent in the
  order the user wrote them. Cross-conversation ordering is not guaranteed
  (and not needed).
- A failed outbox item is never deleted automatically. The user can retry
  or delete it explicitly. Deleting a queued item removes it from the
  outbox and from the optimistic UI — that is a user action, not silent loss.

### 8.3 Sync protocol

Two sync modes; both are client-initiated, server-authoritative:

| Mode | When | What happens |
|---|---|---|
| **Incremental sync** | App start, reconnect, foreground, push received | Client sends per-conversation `last_seen_seq` (and a global cursor). Server returns messages/events with a higher sequence, plus conversation-metadata changes and receipt updates. Client applies them in sequence order, dedups by server ID (§7.6). |
| **Full sync** | First login, resume window expired, gap that cannot be filled incrementally, local-store reset, or server signals `resync_required` | Client paginates the conversation list and recent history (cursor pagination, bounded page size in `API_SPEC.md`), replaces local cache state for the synced scope, and records a new sync cursor. Full sync is the correctness fallback and must be tested as such (`TESTING_STRATEGY.md`). |

The sync response is **authorisation-filtered**: the server returns only
conversations and messages the user can currently read. A conversation the
user has left returns no further messages and a tombstone/metadata update
so the client can remove or archive it locally.

### 8.4 Conflict resolution

**Rule (ADR-012): last-writer-wins per field, ordered by server timestamp.**

- Applies to: profile fields, group/community metadata fields, conversation
  settings (mute, archive), and message edits where `PRD.md` permits them.
- "Per field" means a conflict on `group.name` does not discard a
  concurrent change to `group.description`; each field resolves
  independently by its own server timestamp.
- "Server timestamp" means the timestamp assigned by the server when it
  accepted the write — never the client's clock. Client clocks are
  untrusted for ordering.
- **Never silent data loss:** when a write loses a conflict, the losing
  value is not discarded without a trace. The minimum handling is:
  - the losing client receives the winning value in its next sync (so its
    UI converges to the truth), and
  - where the field is user-visible and user-authored (e.g. a group name
    the user just typed), the client surfaces that the value changed
    (a notice, not a silent revert).
  - the server records the superseded write in the audit/history trail
    where `DATABASE_SCHEMA.md` provides one (message edit history is the
    clearest case).
- **Does not apply to:** message bodies as a merge problem (messages are
  append-only; an edit creates a new version, it does not merge two
  concurrent bodies — the later edit wins per the same rule, and the
  earlier version remains in edit history where `PRD.md` requires it);
  membership changes (a removal followed by a re-add is a sequence of
  events, not a field conflict); and any field where `PRD.md` defines a
  different rule — that rule wins and this section must be updated to say so.

### 8.5 Local schema and migrations

- drift schema version is incremented on every local-schema change; each
  version has a tested migration (see `TESTING_STRATEGY.md`).
- A migration runs before the app renders cached data. If a migration
  fails, the app does not render stale data as if it were current: it
  offers resync (clear local cache, full sync from server). Server-side
  data is never affected by a local migration failure.
- The local schema is **not** the server schema. It is a cache shaped for
  rendering; it must not be used as evidence for the server contract.

### 8.6 Message gaps and backfill

A gap is a missing server sequence in a conversation the client has
partially synced. Gaps are detected by sequence comparison, not by time.

```
  Client has seq ... 41, 42, [gap], 45, 46 ...
       |
       v
  1. Hold 45/46 from rendering in final order (or render with a
     "loading earlier messages" affordance — the UI choice is the
     client's, but it must not present 45 as immediately following 42).
  2. Request backfill: GET history with cursor = 42, limit = gap size.
  3. Apply 43, 44 in order; dedup by server ID.
  4. If backfill returns nothing for the gap (message deleted, or
     access revoked), the server returns a tombstone/range marker so
     the client can close the gap explicitly — a gap must never stay
     open forever waiting for a message that will never arrive.
  5. If backfill repeatedly fails, surface a sync error with retry;
     do not silently mark the conversation as up to date.
```

Backfill is also the recovery path for a missed push, a dropped socket
event, and a fan-out failure (§6.1): durability in PostgreSQL plus
sequence-based backfill is what makes at-least-once delivery safe.

---

## 9. Scalability, caching, and load management

### 9.1 Horizontal scaling

- **API / gateway instances are stateless.** No user session, socket, or
  conversation state lives only in one instance's memory. Any instance can
  serve any request. Session state is the JWT + Redis revocation data;
  socket state is the Redis adapter + PostgreSQL.
- **Scale by adding replicas** behind the ingress / load balancer. The
  load balancer does not need sticky sessions for REST; Socket.IO
  connections are long-lived to one instance, and cross-instance delivery
  is via the Redis adapter — that is the point of ADR-003/004.
- **Workers scale independently** of the API: add worker replicas for
  media, notifications, or accounting without touching API replicas.
- **LiveKit scales separately** (SFU nodes); the Calls module only needs
  to know the LiveKit endpoint and credentials.
- **What does not scale by adding replicas:** PostgreSQL write throughput
  and a single Redis instance. Those are addressed in §9.3–9.4.

### 9.2 Statelessness checklist (enforced in review)

- [ ] No in-process cache is treated as authoritative; any in-process cache
      is a performance optimisation with a TTL and a correct miss path.
- [ ] No file is written to local instance disk as durable state; uploads
      go to S3, processing inputs/outputs go to S3 or the queue.
- [ ] No scheduled job runs inside an API instance without a leader lock
      in Redis; scheduled work belongs to workers (§9.6).
- [ ] Every instance reads configuration from the environment (§12.4);
      no instance-specific config file.

### 9.3 PostgreSQL scaling and partitioning

**Current design (Phase 1 target):** a single PostgreSQL 16 primary with
one or more read replicas. Writes go to the primary; reads that can tolerate
replication lag go to a replica; reads that must be current (send-message
validation, receipt writes, quota checks) go to the primary.

| Concern | Design response |
|---|---|
| Message table growth | Messages are append-only and partitioned by time (range partitioning, e.g. monthly — the exact partition granularity is set in `DATABASE_SCHEMA.md` at implementation). Old partitions can be archived/detached without downtime. Partitioning is a schema decision, not an afterthought query optimisation. |
| Hot conversations | A very active conversation creates a hot row range (conversation row, unread counters). Counters are updated in a way that does not serialise all sends on one row where avoidable (e.g. derived unread counts from the read-position model in `DATABASE_SCHEMA.md` rather than a single incrementing counter per message — the exact mechanism is the schema's decision). |
| Read replicas and lag | Clients never read their own write from a replica and conclude it failed. After a mutation, the response contains the written state; subsequent reads that must reflect it use the primary or the response data. |
| Connection load | Connection pooling at the application (per-instance pool, bounded) and, in production, a pooler (e.g. PgBouncer — proposed, §16) between the application and PostgreSQL. The pool size is a deployment parameter, not a code constant. |
| Very large channels | Per-message delivery rows do not scale to channel size (§6.7). Channels use a read-position model; the threshold and the model are in `DATABASE_SCHEMA.md`. |
| Backups / PITR | Continuous backup with point-in-time recovery is a production requirement (§12.2), not an optimisation. A backup that has never been restore-tested is not a backup. |

**Sharding is explicitly out of scope for Phase 1.** If a single primary
plus replicas becomes insufficient, the sharding decision (by user? by
conversation? by time?) requires a new ADR with measured data. No shard key
is chosen in this document, and no code should assume one.

### 9.4 Redis: what lives there, and what happens when it is gone

| Redis use | Loss impact | Recovery |
|---|---|---|
| Socket.IO pub/sub (adapter) | In-flight fan-out to other instances is lost; durable messages are recovered by backfill (§8.6). | Reconnect + backfill. |
| Presence / typing | Presence flaps to offline; typing indicators clear. | Heartbeat rebuilds presence. |
| Cache (profiles, conversation metadata, entitlements) | Slower reads until repopulated. | Cache-aside repopulation from PostgreSQL. |
| Rate-limit counters | Limits briefly reset (a short window of over-admission). | Acceptable; counters rebuild. Must not be used as a billing control. |
| Idempotency records | A retried request after Redis loss could duplicate an operation **unless** the idempotency record is also durable. | **Therefore:** idempotency records for message sends are stored durably in PostgreSQL (see `DATABASE_SCHEMA.md`); Redis holds only a fast-path copy. If the durable record is ever dropped from the design, this row must be revisited — it is a correctness dependency, not a cache. |
| Job queue (ADR-016) | Jobs not yet claimed are at risk if the queue is Redis-only. | Queue choice must provide durability or accept-and-document job loss with a reconciliation job. The library decision (§16) must answer this explicitly. |

### 9.5 Caching strategy

- **Pattern:** cache-aside (lazy load, explicit invalidation) for
  profiles, conversation metadata, and entitlements. No cache-through
  writes that could diverge from PostgreSQL.
- **Invalidation:** the owning module invalidates its cache keys on write.
  A cache entry has a TTL as a safety net, never as the invalidation
  mechanism. A stale entitlement (e.g. a downgraded user still seeing Pro
  limits) is a billing defect; entitlement reads for enforcement go to the
  primary or to a cache with a short, explicit TTL and a documented bound.
- **What is not cached:** E2EE plaintext (never), message bodies for
  search, live call state, or anything whose staleness would be a security
  error (membership, blocks). Membership checks for a send go to
  PostgreSQL (or to a cache that is invalidated synchronously on
  membership change — the invalidation contract is part of the module's
  interface, not an optimisation detail).
- **CDN:** media downloads may be served through a CDN in production
  (proposed). The CDN caches **presigned-URL responses only with the
  URL's own lifetime** and never caches an unauthenticated media URL.
  Whether a CDN is used is a deployment decision (§12.2); the Media
  module's authorisation check happens before any CDN URL is issued.

### 9.6 Rate limits and backpressure

Rate limits are **admin-configurable** (per plan and per operation) and
enforced in the API gateway layer (NestJS guard/interceptor backed by
Redis counters), not by clients:

| Operation | Limit dimension (design — values are admin-configured, not fixed here) |
|---|---|
| Message send | per user, per conversation, per minute; burst allowance configurable |
| Socket events (typing, presence) | per socket, per second |
| Media upload requests | per user, per hour; plus per-file size limit by plan |
| AI chat / agent runs | per user, per plan (token quota — §10.6 — plus request rate) |
| Auth attempts (login/OTP) | per account and per IP, with lockout/backoff per `SECURITY.md` |
| Search | per user, per minute |
| Admin actions | per admin, per minute (audit-logged regardless) |

**Backpressure rules:**

- When the job queue depth exceeds its configured threshold, the API
  sheds load by rejecting **new deferrable work** (e.g. non-urgent media
  jobs) with `429` + `Retry-After`, and by degrading gracefully
  (notifications may be delayed; message send is never delayed by a
  notification queue — send and notify are separate steps, §6.1).
- When PostgreSQL or Redis latency exceeds its threshold, the API fails
  fast on non-essential reads rather than queueing unbounded work.
- **Message send is never queued as "accepted but not stored"** to shed
  load: either it is stored and `201` is returned, or it is rejected with
  an error the client can retry. A `202 Accepted` for a message send
  would be a lie about durability and is forbidden by this design.
- **Job semantics (ADR-016):** every job has a versioned payload, a
  maximum retry count with exponential backoff, and a dead-letter
  destination. A job that exhausts retries is visible in operations
  (§13.5) and does not vanish. Job handlers are idempotent (§4.18).

### 9.7 Read models

The write model (PostgreSQL, normalised) and the read models are kept
separate where the read shape differs:

- **Conversation list:** a derived read view (last message, unread count,
  mute state) maintained by the Messages/Conversations modules — the exact
  mechanism (materialised view, cached projection, or query-time
  derivation) is a `DATABASE_SCHEMA.md` decision, but the client never
  computes it by fetching all messages.
- **Search:** PostgreSQL full-text index (ADR-017).
- **Admin dashboards:** read queries against PostgreSQL (replica where
  safe) — admin reads never run on the primary during peak unless they
  need current data.

---

## 10. AI Gateway and Agent Runtime

### 10.1 Principles

1. **One door.** Every model call from any feature (AI chat, agent step,
   automation step) goes through the AI Gateway. No feature imports a
   provider SDK.
2. **Credentials only on the backend.** Provider API keys live in the
   backend secret store / environment (§12.4). They are never shipped in a
   client, logged, or returned in an API response.
3. **The gateway is honest about capability.** If a provider/model does not
   support a requested capability (tool calling, vision, a context length),
   the gateway returns an explicit unsupported error or routes to a model
   that does — it never silently downgrades a request to a different
   behaviour.
4. **Every model call is accounted.** Token usage is recorded against the
   user/plan that caused it (§10.6). An unaccounted model call is a
   billing defect.
5. **AI output is untrusted input.** Model text is rendered as text, never
   executed. Tool calls are validated against the agent's permissions
   before execution (§10.8).

### 10.2 Provider adapters

```
  AI Gateway
    |
    +-- ProviderAdapter (interface — §10.2)
    |      .complete(request) -> response
    |      .stream(request)   -> async iterable of chunks
    |      .capabilities()    -> {toolCalling, vision, maxContext, ...}
    |      .countTokens(text) -> estimate (provider-native where available)
    |
    +-- OpenAIAdapter          (OpenAI)
    +-- AnthropicAdapter       (Anthropic Claude)
    +-- GeminiAdapter          (Google Gemini)
    +-- CompatibleAdapter      (any OpenAI-compatible endpoint:
    |                            self-hosted vLLM / Ollama)
    |
    +-- (future adapters implement the same interface; adding one
         is a gateway change, not a feature change)
```

- **Adapter responsibilities:** authentication to the provider, request
  translation to the provider's wire format, response normalisation to
  the BlablaX envelope, streaming chunk normalisation, error translation
  to BlablaX error codes, and token counting (provider-native usage where
  the provider returns it; estimation otherwise, labelled as an estimate).
- **Adapter non-responsibilities:** routing, failover, quota, billing,
  conversation storage, or tool execution. Those belong to the gateway
  and the Agent Runtime.
- **Configuration:** which providers are enabled, which models are
  offered per plan, and default routing are **admin-configurable data**
  (via the Admin module), not code constants. A provider can be disabled
  without a deploy.
- **Self-hosted inference:** the OpenAI-compatible adapter points at a
  configured base URL (vLLM / Ollama). The deployment of that inference
  endpoint (local vs. hosted, GPU, scaling) is an infrastructure decision
  (§12.2) and is not specified in this document beyond the adapter contract.

### 10.3 Routing, failover, and streaming

**Routing (in order):**

1. Explicit model requested by the client (if the plan and gateway config
   allow it).
2. Otherwise the gateway's default route for the task type (chat, agent
   step, summarisation, etc. — task types are a gateway concept, not a
   client choice).
3. Capability filter: only models whose `capabilities()` satisfy the
   request are eligible.

**Failover:**

- On a retryable provider failure (5xx, timeout, rate-limit from the
  provider), the gateway retries once against the same provider (with
  backoff), then fails over to the next eligible provider/model **only if
  the request is idempotent and the caller has not opted out of failover**.
  Failover is recorded in the usage record (which provider actually
  answered) so billing and debugging reflect reality.
- On a non-retryable failure (4xx validation, unsupported capability,
  quota exhausted), the gateway returns the error immediately; failover
  would only repeat the same failure.
- A failover must not double-charge the user: token accounting records
  only tokens actually consumed (§10.6). A failed attempt that consumed
  provider tokens is recorded as consumed by that attempt, and the
  accounting record says so — the user is not charged for a retry the
  system chose, per the billing rule in `PRD.md` / Subscriptions (§4.13);
  the exact policy is a product decision recorded there, not invented here.

**Streaming (SSE):**

- The gateway normalises all providers to one SSE envelope (defined in
  `API_SPEC.md`): token deltas, a terminal event (`done` with usage, or
  `error` with a BlablaX error code), and nothing else. Clients render
  deltas as they arrive.
- **Mid-stream failure:** the stream ends with a terminal `error` event,
  not a silent close. The client must be able to distinguish "complete
  answer" from "truncated answer" and must show the difference to the
  user. A partially received answer is stored as partial, with that flag,
  or not stored as a complete answer — the storage rule is in
  `DATABASE_SCHEMA.md`.
- **Cancellation:** the client can cancel a stream; cancellation propagates
  to the provider call and stops accounting at the tokens actually
  generated.

### 10.4 Error handling

Provider errors are translated to BlablaX error codes (`API_SPEC.md`).
The translation must not leak provider credentials, internal URLs, or raw
provider payloads. Provider 5xx becomes a retryable BlablaX error; provider
rate-limit becomes a BlablaX rate-limit error with `Retry-After` where the
provider supplies one. All provider failures are logged with a provider
name and a correlation id, and metered per provider (§13.5) so a failing
provider is visible before users report it.

### 10.5 Agent Runtime

The Agent Runtime executes agent runs. It is a service used by the Agents
and Automation modules (§4.12), not a separate deployable in Phase 1.

```
  Agent definition (owner, model, system prompt, tools, grants, limits)
        |
        v
  +---------------- Agent Runtime ----------------+
  | 1. Load + validate definition                 |
  | 2. Check grant (scope, conversation, expiry)  |
  | 3. Build context (grant-scoped data only)     |
  | 4. Plan: model call via AI Gateway            |
  | 5. Execute steps: tool calls (sandboxed,      |
  |    permission-checked, approval-gated §10.8)   |
  | 6. Produce output (message / action result)   |
  | 7. Persist run record + audit entry           |
  +-----------------------------------------------+
```

**Agent identity and authorisation:**

- An agent has an identity distinct from its owner. In a group, messages
  from an agent are labelled as agent messages; members can see which
  agent sent them and who owns it.
- **Agent-in-group:** an agent joins a group only through an explicit
  grant by a group admin (or the group owner, per `PRD.md`). The grant
  states the scope (read messages, send messages, use tools X/Y) and an
  expiry. Removing the grant removes the agent immediately; the agent's
  past messages remain as history.
- **Agent-to-agent:** agent A may interact with agent B only if **both**
  agents have a grant covering that conversation and that interaction.
  Interaction happens through the Messages module (§6.6) — there is no
  hidden agent channel. Each agent sees only what its grant allows.
- **Loops and runaway runs:** every run has a bounded step count, a
  bounded token budget, and a bounded wall-clock time (admin-configurable
  defaults per plan). Exceeding any bound ends the run with a
  `limit_exceeded` terminal state, recorded in the run history. An agent
  cannot trigger itself in an unbounded loop: a run triggered by an agent's
  own output is counted against the same run's budget, and cross-agent
  loops are bounded by the same per-run limits plus a per-conversation
  rate limit on agent messages.

**Context building:**

- The runtime assembles context only from data the agent's grant covers:
  the conversation(s) it is granted, the messages in them, and the tools
  it is granted. It never injects another user's private data, another
  conversation's history, or the owner's credentials.
- Context size is bounded by the model's context window and by the plan's
  token budget; truncation is deterministic (most recent first, unless
  `PRD.md` defines a summarisation rule) and is recorded in the run record.

### 10.6 Token accounting and quotas

- Every gateway call returns usage (provider-reported where available,
  estimated otherwise and labelled as such). The gateway records
  `(user, agent/workflow where applicable, provider, model, prompt tokens,
  completion tokens, timestamp, request id)` durably (PostgreSQL, via the
  queue so accounting never blocks the stream — §9.6).
- **Quota check before, consumption after:** the gateway checks the
  remaining quota before calling the provider and records consumption
  after the call completes (or after cancellation/partial completion, for
  the tokens actually generated). A race that lets two concurrent calls
  both pass a nearly-exhausted quota is bounded by atomic decrement in
  Redis with durable reconciliation against PostgreSQL; the exact
  mechanism is an implementation detail of the Billing module, but the
  invariant is fixed: quota is enforced, and overuse is visible in
  accounting, not silent.
- **Plan quotas** (messages, tokens, agent runs, storage, call minutes)
  are admin-configurable (§1.4). The gateway never hardcodes a number.
- **Usage visibility:** the user can see their usage (in the client,
  `features/ai` / `features/settings`); an admin can see aggregate usage.
  Usage data is not used for any purpose beyond billing, abuse prevention,
  and operations without a product decision recorded in `PRD.md`.

### 10.7 AI, E2EE, and the plaintext boundary

This is the most important boundary in the AI design, and it is stated
without ambiguity:

- **AI chat is not E2EE.** When a user sends a message to an AI chat, the
  plaintext is sent to the backend and to the model provider. The client
  must make that clear before the first AI message (wording is a product
  decision in `PRD.md`; the architecture requires that the disclosure
  exists and is not buried).
- **An agent in an E2EE group does not receive E2EE plaintext** unless the
  group has explicitly authorised that agent and the client has made the
  consequence clear to members. The mechanism for that authorisation —
  whether the client re-encrypts for the agent, or the group is
  explicitly non-E2EE once an agent joins — is defined in `SECURITY.md`
  and is **not** improvised in this document. No implementation may
  silently decrypt group messages for an agent.
- **Model providers receive only what the gateway sends for that call.**
  The gateway never sends a user's unrelated conversation history, keys,
  or credentials to a provider.
- **Training / retention by providers:** whether a provider may retain or
  train on data is a vendor-contract question, recorded per provider in
  the gateway configuration and disclosed per `PRD.md` / `SECURITY.md`.
  This document does not assert any provider's policy.

### 10.8 Sandboxing, tool permissions, and human approval

- **Tools:** an agent's tools are a declared list (e.g. web search, send a
  message, create a task, call an internal API). A tool not in the agent's
  declaration cannot be called. Tool declarations are admin/user
  configurable per agent, versioned, and audited when changed.
- **Sandboxing:** tool execution runs in a sandbox with no ambient
  authority: no filesystem, no network, and no credential access except
  what the tool's permission explicitly grants. The sandbox mechanism
  (in-process isolation vs. separate worker vs. container) is an
  implementation decision (§16); the **permission model** is fixed here:
  a tool call is allowed only if (a) the tool is declared for the agent,
  (b) the agent's grant covers the target, and (c) any required human
  approval has been given for this call.
- **Human approval:** actions are classified (in the agent/tool
  definition) as **auto** (safe, reversible, low-impact — e.g. drafting a
  reply), **approval-required** (irreversible or externally visible —
  e.g. sending a message to a group, spending quota, calling an external
  service, deleting data), or **forbidden** (never permitted for agents).
  An approval-required action pauses the run and waits for the owner's
  explicit approval (in the client, with the full action shown); the run
  does not proceed on timeout — it ends as `awaiting_approval` and then
  expires. Approval is per action instance, not a blanket "approve all
  future actions" (a blanket approval, if `PRD.md` ever offers it, needs
  its own security review in `SECURITY.md`).
- **Audit:** every tool call, approval, denial, and expiry is recorded in
  the run history and the audit log (§4.15).

### 10.9 Automation execution

Automation (§4.12.2) reuses the Agent Runtime: a workflow run is an agent
run whose steps are workflow actions rather than free-form model steps.
The same bounds, approval rules, and audit apply. A workflow's trigger
evaluation (does this message match?) is cheap and synchronous where
possible; the run itself is queued (ADR-016) so a burst of triggers does
not block message delivery. A workflow that fails is recorded, surfaced to
its owner, and — for approval-required actions — never auto-retried into
an irreversible action.

---

## 11. Storage and media

### 11.1 What is stored where

| Data | Store | Notes |
|---|---|---|
| Users, conversations, messages, memberships, receipts, keys metadata, subscriptions, audit | PostgreSQL 16 | System of record (§3.2). |
| Message ciphertext / media metadata | PostgreSQL (metadata) + S3 (bytes) | Ciphertext is a column; media bytes are objects. |
| Media bytes (images, video, audio, files) | S3-compatible (MinIO / AWS S3) | Only via Media module (§11.2). |
| Thumbnails / transcoded variants | S3-compatible | Derived objects, keyed to the source object; regenerable. |
| Cache, presence, pub/sub, rate limits, queue | Redis 7.4 | Ephemeral (§9.4). |
| Local client cache + outbox | drift / SQLite on device | §8.1. |
| E2EE private keys | Platform secure storage on device | Never on the server, never in drift (§8.1). |

No binary media is stored in PostgreSQL. No user file is stored on an API
instance's local disk as durable state.

### 11.2 Upload flow (presigned URLs — ADR-013)

```
  Client                    Media module              S3-compatible
    |                            |                          |
    | POST /media/upload         |                          |
    | {conversation_id,          |                          |
    |  content_type, size_bytes, |                          |
    |  filename}                 |                          |
    +--------------------------->|                          |
    |                            | 1. Auth + membership     |
    |                            | 2. Plan quota + size/type|
    |                            |    check (allowlist, §11.4)|
    |                            | 3. Mint object_id +       |
    |                            |    presigned PUT URL       |
    |                            |    (short-lived, single    |
    |                            |     object, single op)     |
    | {object_id, upload_url,    |                          |
    |  expires_in}               |                          |
    |<---------------------------|                          |
    |                            |                          |
    | PUT upload_url (bytes)     |                          |
    +------------------------------------------------------>|
    |                            |                          |
    | POST /media/:id/confirm    |                          |
    +--------------------------->|                          |
    |                            | 4. HEAD object: exists?  |
    |                            |    size/type match?       |
    |                            | 5. Mark confirmed; enqueue|
    |                            |    virus-scan + thumbnail/ |
    |                            |    transcode jobs          |
    | {status: confirmed}        |                          |
    |<---------------------------|                          |
```

- The presigned URL is **single-purpose**: one object, one HTTP method,
  short expiry (minutes, not hours — exact value in `API_SPEC.md` /
  `SECURITY.md`). It carries no other permission.
- The client uploads **directly** to storage. Bytes never transit NestJS.
- A message may reference an object **only after confirmation**. The
  Messages module rejects an unconfirmed `object_id` (§6.3).
- **Resumable / multipart upload** for large files is a Media-module
  capability (presigned multipart): the flow is the same, with
  initiate → upload parts → complete, and confirmation after completion.
  Whether multipart is offered at launch is an implementation decision;
  the interface must support it without changing the message contract.

### 11.3 Download / access control

- Downloads are via **short-lived presigned GET URLs** issued by the Media
  module after an authorisation check (requester is a member of the
  conversation the object belongs to, or the owner, or an authorised
  admin for moderation where `PRD.md` permits it). The URL is not
  guessable and is not a permanent public link.
- The storage bucket is **not public**. There is no public-read media URL
  in this design.
- Avatars and other semi-public images follow the same rule: a presigned
  URL after an authorisation check, with a short lifetime. A long-lived
  public avatar URL is a product decision for `PRD.md` and would need a
  `SECURITY.md` review; it is not assumed here.

### 11.4 Virus scanning hook and content policy

- Every confirmed upload is enqueued for a **virus/malware scan** before
  it is generally downloadable. The scan is a hook: the Media module
  calls a scanner service (the specific scanner product is an
  implementation/deployment choice, §16) and records the verdict.
- **Scan-failure policy (fixed):** an object that fails the scan
  (malicious, or scan error that cannot be resolved) is **not**
  deliverable: the message referencing it is blocked or the attachment
  is withheld with an explicit error to the sender, and the object is
  quarantined/deleted per retention (§11.5). A scan error must never
  silently become "deliverable". The exact sender-facing wording is a
  product decision; the blocking behaviour is architectural.
- **Type allowlist:** only the content types and size limits defined in
  the admin-configurable media policy are accepted. The allowlist is
  enforced at upload-request time (Media module) **and** re-checked at
  confirmation (actual bytes), because a client-declared type is untrusted.
- **Content moderation** for public communities (images/text) is a
  product + `SECURITY.md` concern; the Media module provides the hook
  (scan verdict, metadata) and the moderation decision lives in the
  Admin/Communities modules.

### 11.5 Thumbnails, transcoding, and retention

- **Thumbnails** (images, video poster frames) and **transcoded variants**
  (video renditions, audio normalisation where `PRD.md` requires it) are
  **asynchronous jobs** (ADR-016), not part of the send path. A message
  with media is sendable before its thumbnail exists; the client renders
  a placeholder until the thumbnail event arrives.
- Derived objects are stored in S3 alongside the source, keyed by source
  `object_id`, and are regenerable: deleting a derived object is safe;
  deleting a source object deletes its derivatives.
- **Retention:**
  - **Confirmed, referenced objects:** retained while referenced (and per
    the data-retention policy in `PRD.md` / `SECURITY.md`).
  - **Unconfirmed uploads:** reaped after a short bounded period (hours —
    exact value in `SECURITY.md`/operations config). An unconfirmed object
    is never billed as stored media and never appears in a user's storage
    usage.
  - **Deleted messages:** the object's retention follows the message
    deletion semantics in `PRD.md` (hard delete vs. soft delete) and the
    retention policy; the Media module owns the reaping job, and reaping
    is logged.
  - **Quarantined (scan-failed) objects:** deleted after the quarantine
    retention defined in `SECURITY.md`; they are never served.
- Retention periods are **configuration**, not code constants. No retention
  period is invented in this document.

---

## 12. Deployment, environments, and CI/CD

> **Status reminder:** there is no production deployment in Phase 1. This
> section is the target topology and the rules the first deployment must
> satisfy. It is not a claim that any environment exists.

### 12.1 Local development — Docker Compose

Local development runs the full stack with Docker Compose. Services:

| Compose service | Image / role (conceptual) | Notes |
|---|---|---|
| `api` | NestJS 11 application (Node.js 22) | Hot-reload in dev; same `Dockerfile` shape as production, different target/command. |
| `postgres` | PostgreSQL 16 | Named volume for data; migrations run on start (dev only — see §12.3). Seed data is dev-only and clearly marked. |
| `redis` | Redis 7.4 | No persistence required locally (ephemeral is fine; production differs — §12.2). |
| `minio` | MinIO (S3-compatible) | Local object storage; bucket created on start; console for inspection. |
| `livekit` | LiveKit SFU (+ bundled TURN in dev) | Local media server; dev keys only, never production keys. |
| `worker` | Same NestJS image, worker entrypoint | Runs queue consumers (ADR-016). May be the same process as `api` in the smallest dev setup, but the Compose file defines it as a separate service so the topology matches production. |
| `web` (optional) | Flutter web build served statically | For testing the web client against the local API. |
| `mailhog` / equivalent (optional, proposed) | Local SMTP capture | Only if email verification is implemented with SMTP; otherwise omitted. The choice is recorded when Auth's delivery mechanism is fixed (§16). |

**Local rules:**

- One command brings the stack up; one command tears it down. The exact
  commands are in the repository's README at implementation time — they are
  not invented in this document.
- Local credentials are dev-only, documented as such, and never reused in
  any shared environment.
- The local stack must be usable without any cloud account (no AWS, no
  paid provider) — that is the point of MinIO and the local LiveKit.

### 12.2 Production — Kubernetes topology

```
  [ Cloud load balancer / Ingress (TLS) ]
        |
  [ Ingress controller ]
        |
  +-----+---------------------------------------------------+
  | Kubernetes cluster (namespace: blablax-prod)             |
  |                                                         |
  |  Deployment: api        (replicas: N, HPA on CPU /      |
  |                          request latency; PodDisruption  |
  |                          Budget >= 1 available)         |
  |  Deployment: worker     (replicas: M, HPA on queue      |
  |                          depth)                         |
  |  Deployment: livekit    (SFU nodes; separate scaling)   |
  |  StatefulSet / managed: postgres (primary + replica;    |
  |                          managed PostgreSQL preferred —  |
  |                          see note below)                 |
  |  StatefulSet / managed: redis (managed Redis preferred; |
  |                          see note below)                 |
  |  Object storage: AWS S3 (bucket per environment,        |
  |                          versioning + lifecycle rules)  |
  |  CronJobs: retention reaping, audit export, backups     |
  |           verification, certificate renewal checks      |
  +---------------------------------------------------------+
        |
  [ FCM / APNs ] [ Model providers ] [ Billing provider ]
        (egress only, via backend)
```

**Production rules:**

- **Managed data services are preferred** for PostgreSQL and Redis in
  production (cloud-managed, with backup/PITR, failover, and patching),
  unless a documented reason requires self-hosting. The decision is
  recorded at provisioning time; the application does not care which, as
  long as the connection contract (§12.4) is the same.
- **No single replica of anything stateful or user-facing** without a
  documented exception. The API, workers, and ingress all run with at
  least two replicas in production.
- **Rollouts are rolling, with readiness gates** (§13.4). A deploy that
  fails readiness does not receive traffic.
- **Database migrations run as a Job before the new API version serves
  traffic**, are backwards-compatible (expand-then-contract: the new code
  works with the old schema, then the schema changes, then the old code
  is removed in a later release), and are reversible or have a documented
  rollback. A migration that cannot roll back is flagged in its review.
- **Secrets** come from the platform secret store (Kubernetes Secrets
  backed by the cloud secret manager, or the equivalent) and are mounted
  as environment variables / files. They are never in the container image,
  the repository, or a ConfigMap.
- **Backups:** PostgreSQL continuous backup + PITR, tested by restore
  rehearsal on a schedule (the schedule is an operations runbook item, not
  a number in this document). S3 versioning/lifecycle per §11.5.
- **LiveKit in production:** a dedicated LiveKit deployment (or LiveKit
  Cloud — the choice is a provisioning decision, §16) with TURN, TLS, and
  its own scaling. The Calls module's only coupling to it is the endpoint
  + API key/secret in configuration.

### 12.3 Environments

| Environment | Purpose | Data | Deploy trigger |
|---|---|---|---|
| `dev` (local) | Developer machine, Docker Compose (§12.1) | Synthetic / seed only | Manual |
| `staging` | Pre-production verification: same topology as prod (scaled down), same migrations, same config shape | Synthetic / anonymised; **never** production user data | Merge to the staging branch / manual promotion (CI/CD, §12.5) |
| `prod` | Live users | Production | Tagged release, manual approval, rolling rollout |

**Environment rules:**

- Staging is **not** "prod with fewer replicas and real data". It is a
  separate environment with separate credentials, separate buckets, and
  separate provider keys.
- Configuration differs **only** by environment variables (§12.4). The
  same container image runs in staging and prod; an image that only works
  in one environment is a defect.
- Feature flags (Admin module) may differ per environment, but a flag
  that is on in staging and off in prod must be an explicit, visible
  difference, not an accident of config drift.

### 12.4 Configuration — environment variables, no hardcoded secrets

- **All configuration is via environment variables** (validated at boot
  by the Config module — the application fails fast with a named error if
  a required variable is missing, rather than starting in a half-
  configured state).
- **No secret is hardcoded** anywhere: not in code, not in the repository,
  not in a Docker image, not in a client. Provider keys, database
  passwords, JWT secrets, LiveKit secrets, and S3 credentials are secrets.
- **No price, quota, or plan limit is hardcoded** (§1.4). Those are data
  in PostgreSQL, editable via Admin.
- **Client configuration** (API base URL, LiveKit URL, feature flags that
  are safe to expose) is supplied at build/run time per environment and
  contains no secret. A client build must not embed a backend secret.
- The **variable inventory** (name, required/optional, environment,
  secret-or-not) is maintained alongside the Config module at
  implementation time and is not invented in this document — the rule
  (env vars, validated, no hardcoded secrets) is fixed; the list is a
  build artefact that must exist before the first staging deploy.

### 12.5 CI/CD outline

```
  Pull request
    |
    +--> lint + typecheck (TS 5.9, strict)
    +--> unit tests (backend + Flutter)        [TESTING_STRATEGY.md]
    +--> integration tests (API + PostgreSQL + Redis via Compose)
    +--> contract tests (API_SPEC.md / OpenAPI, if generated)
    +--> security scan (dependencies, secrets scan, SAST)
    +--> build images (api, worker) — no secrets in image
    |
  Merge to main
    |
    +--> build + push images (tagged by commit)
    +--> deploy to staging (migrations as Job, then rolling rollout)
    +--> smoke tests against staging (health, login, send/receive,
    |    media upload, AI gateway stubbed — see TESTING_STRATEGY.md)
    |
  Tagged release (manual approval)
    |
    +--> deploy to prod (same images as staging; migrations first;
    |    rolling rollout; readiness gates)
    +--> post-deploy verification (health, error rate, key flows)
    +--> rollback on failure (previous image + migration rollback
         plan, §12.2)
```

**CI/CD rules:**

- A pull request cannot merge with a failing test or a failing security
  scan. That gate is enforced by the repository, not by convention.
- **The same image is promoted** from staging to prod; prod is never built
  from a different commit than the staging image that passed.
- Migrations are a separate, reviewed step — a migration is not smuggled
  inside an application deploy.
- Rollback is a first-class path: every release has a known rollback
  (previous image, and a migration rollback or a forward-fix decision
  recorded before deploy). A release without a rollback plan does not ship.

---

## 13. Observability

### 13.1 Structured logging

- All backend logs are **structured JSON**, one event per line, with at
  minimum: `timestamp`, `level`, `service` (`api` / `worker` / `gateway`),
  `trace_id`, `request_id` (or `socket_id` / `job_id`), `user_id`
  (where available — hashed or omitted where `SECURITY.md` requires it),
  `module`, `event`, and `message`.
- **What is never logged:** E2EE plaintext, message ciphertext (beyond
  metadata such as size/type where needed for debugging — and even that
  only with a documented justification), provider API keys, JWTs,
  passwords, OTPs, or LiveKit secrets. A log line that contains a secret
  is a security incident, not a debugging aid.
- Log levels are `debug` (dev only), `info`, `warn`, `error`. Production
  runs at `info` by default; `debug` is enabled per-service, temporarily,
  via configuration.
- Flutter clients log locally (on-device, bounded, user-clearable) and
  report **crashes and non-sensitive errors** to the crash-reporting
  mechanism chosen at implementation (§16). Client logs never include
  message plaintext or keys.

### 13.2 Metrics

Metrics are exposed in Prometheus exposition format (ADR-015, Proposed)
from `/metrics` (not publicly accessible — scraped inside the cluster /
private network). Minimum metric set:

| Area | Metrics (examples — the full list is the implementation's) |
|---|---|
| HTTP | Request count, latency histogram, and error rate by route and status. |
| WebSocket | Active connections, connects/disconnects, events emitted/received, fan-out failures, resume vs. full-sync counts. |
| Messages | Sends, delivery receipts, read receipts, send latency (store → fan-out), outbox/dedup hits, gap/backfill counts. |
| Media | Upload requests, confirmations, scan verdicts, thumbnail/transcode job durations, orphaned-object reaps. |
| Calls | Call starts, joins, durations, LiveKit token issues, call failures by reason. |
| AI Gateway | Calls by provider/model, latency, token usage, failover counts, quota rejections, streaming errors. |
| Agents / Automation | Runs started/completed/failed, approval waits/expiries, tool calls by tool, loop-limit hits. |
| Queue / Workers | Queue depth, job duration, retries, dead-letter counts by job type. |
| Database / Redis | Connection-pool usage, query latency (slow-query log), replication lag, Redis memory/evictions. |
| Billing | Quota consumptions, plan changes, billing-provider errors (no amounts in metric labels). |

**Cardinality rule:** no metric label carries a user id, conversation id,
message id, or any unbounded value. High-cardinality values go in logs/traces,
never in metric labels.

### 13.3 Tracing (OpenTelemetry — ADR-015, Proposed)

- Traces propagate across: client request → API → PostgreSQL / Redis /
  S3 / LiveKit / provider → worker (via job metadata). A `trace_id` is
  generated at the ingress / API entry and carried in logs and in
  downstream calls.
- **A dropped message must be traceable:** the trace for a send covers
  auth, membership check, insert, fan-out emit, and (where applicable)
  the notification job. If any span is missing, the instrumentation is
  incomplete and is a defect to fix, not a gap to work around.
- Sampling: tail-based or head-based sampling configured per environment;
  errors are always sampled. The sampling configuration is an operations
  decision, not a code constant.

### 13.4 Health checks

| Endpoint | Meaning |
|---|---|
| `GET /health/live` | Liveness: the process is running. Failing it restarts the pod. It checks nothing external. |
| `GET /health/ready` | Readiness: the instance can serve traffic — PostgreSQL reachable, Redis reachable, and (for the API) the configuration is valid. Failing it removes the pod from the load balancer. |
| `GET /health` | Human/operations summary: version, uptime, dependency status (each dependency reported individually so a single failure is identifiable). |

Health endpoints require no authentication, return no sensitive data, and
are the **only** unauthenticated GETs the API offers.

### 13.5 Alerting (what pages, what waits)

Alerting rules are defined at implementation/deployment time, but the
**alerting principles** are fixed here:

- **Page (immediate):** API error rate above threshold, readiness failing
  on all replicas, PostgreSQL primary unreachable, Redis unreachable,
  message-send failure rate above threshold, audit-write failures,
  provider-wide AI failure (all providers failing).
- **Ticket / next-business-day:** elevated queue depth, dead-letter jobs,
  single-provider AI failure with successful failover, replication lag
  above threshold, scan-service errors, storage approaching quota.
- **Never alert on a single user's failure** as if it were a system
  incident; user-level errors are logs and support data, not pages.
- **Every alert has a runbook link.** An alert without a runbook is
  incomplete. Runbooks live with operations documentation, not in this
  architecture document.

### 13.6 Audit vs. observability

Audit (§4.15) is a **product/security record** (who did what, when);
observability is an **operations record** (how the system behaved).
They are separate stores with separate retention. An audit record is never
used as a substitute for a metric, and a log line is never used as a
substitute for an audit record.

---

## 14. Technology choices and rejected alternatives

### 14.1 Technology choices

| Layer / concern | Choice (baseline) | Version | Why |
|---|---|---|---|
| Mobile + web + admin client | Flutter | (pinned in the Flutter project at implementation; this document does not invent a version number) | One codebase for Android, iOS, web, and admin; one design system and one RTL implementation (ADR-009). |
| Backend framework | NestJS | 11 | Structured modules, TypeScript-first, guards/interceptors fit the auth and audit model; modular monolith (§4). |
| Language | TypeScript | 5.9 | Type safety across API, gateway, and workers; one language for the backend. |
| Runtime | Node.js | 22 LTS | LTS stability; matches NestJS 11 support. |
| Database | PostgreSQL | 16 | Transactions, JSONB, full-text search, partitioning; the system of record (ADR-002). |
| Cache / coordination | Redis | 7.4 | Pub/sub for Socket.IO, presence, rate limits, queue backing (ADR-003). |
| Realtime | Socket.IO | 4.8 | Rooms, reconnection, Redis adapter built in (ADR-004). |
| Object storage | S3-compatible: MinIO (local) / AWS S3 (prod) | S3 API | Portability; no binaries in PostgreSQL (ADR-005). |
| Voice / video | LiveKit SFU (WebRTC) | (pinned at provisioning; not invented here) | Production SFU without building one (ADR-006). |
| Push | FCM + APNs | (provider-managed) | The platform push paths for Android/iOS; no self-built push. |
| Local store (client) | drift / SQLite | (pinned in the Flutter project at implementation) | Typed, migratable offline cache + outbox in one store (ADR-010). |
| E2EE | Signal Protocol via libsignal | (pinned per platform binding at implementation) | Reviewed standard; no invented crypto (ADR-008). |
| AI providers | OpenAI, Anthropic Claude, Google Gemini, OpenAI-compatible self-hosted (vLLM / Ollama) | (provider-managed / pinned at deployment) | Provider independence via adapters (ADR-007). |
| Local dev | Docker Compose | (pinned at implementation) | Full stack without a cloud account (ADR-014). |
| Production hosting | Kubernetes | (pinned at provisioning) | Rolling deploys, scaling, health gates (ADR-014). |
| Logging | Structured JSON logs | — | Debuggability; trace correlation (§13.1). |
| Tracing | OpenTelemetry (Proposed, ADR-015) | (pinned at implementation) | Cross-service traces for message delivery (§13.3). |
| Metrics | Prometheus exposition format (Proposed, ADR-015) | — | Standard scraping; the metric set in §13.2. |
| Job queue | Redis-backed queue (Proposed, ADR-016) | Library TBD (§16) | Async media, notification, and accounting work off the request path. |
| Search | PostgreSQL full-text search first (Proposed, ADR-017) | PostgreSQL 16 built-in | One fewer system while the corpus is small; Search module owns the interface. |

### 14.2 Rejected alternatives

| Alternative | Rejected for this architecture | Why — and what would change the answer |
|---|---|---|
| Microservices per domain (Phase 1) | Rejected for Phase 1 | Operational and transactional cost exceeds the benefit at this scale; the modular monolith preserves the split seam (ADR-001). Revisit with measured team/scale data and a new ADR. |
| Raw WebSockets instead of Socket.IO | Rejected | Would require rebuilding rooms, reconnection, and multi-instance fan-out. Revisit only if Socket.IO's protocol becomes a constraint. |
| MongoDB / document store as system of record | Rejected | Message fan-out, receipts, and billing need transactions and relational integrity; PostgreSQL provides them without a second store. |
| Storing media bytes in PostgreSQL | Rejected | Bloats the database, harms backup/restore, and couples media scale to database scale. S3 is the right store for bytes. |
| Self-built WebRTC SFU | Rejected | Congestion control, simulcast, TURN, and recording are a separate product (ADR-006). |
| Direct client → provider AI calls | Rejected | Would leak provider credentials, bypass quota/accounting, and make failover impossible (ADR-007). |
| Single AI provider (no gateway) | Rejected | Locks pricing, quality, and availability to one vendor; the gateway is the product's leverage. |
| Invented / custom E2EE protocol | Rejected | Unsafe and unnecessary; Signal Protocol via libsignal is the standard (ADR-008). |
| Exactly-once delivery guarantee | Rejected as a claim | Not achievable honestly over unreliable networks; at-least-once + dedup is the contract (ADR-011). |
| Client-side-only offline store (no server sync protocol) | Rejected | Two devices and reinstalls need a server-authoritative sync; local-only state diverges silently. |
| Dedicated search engine from day one (e.g. Elasticsearch) | Deferred, not rejected outright (ADR-017) | Justified only by measured search latency/ranking/scale need; PostgreSQL first, with the Search module as the seam. |
| Separate admin stack (e.g. React admin) | Deferred (ADR-018) | One client stack is the Phase 1 choice; a separate admin stack is a future ADR if the admin surface outgrows Flutter web. |
| Shared database tables across modules | Rejected | Breaks module ownership and makes a future split impossible; cross-module access is via service interfaces (Appendix A). |

---

## 15. Risks and trade-offs

| # | Risk / trade-off | Impact if realised | Mitigation in this design | Residual / owner |
|---|---|---|---|---|
| R1 | **Fan-out failure is silent** — a message is stored but a recipient never gets it and never notices. | Missed messages; loss of trust in the core product. | Durable-first send (§6.1) + sequence-based backfill (§8.6) + fan-out failure metrics (§13.2). The client must surface a sync gap, not hide it. | Residual: a client that ignores gaps. Mitigated by testing (§8.6, `TESTING_STRATEGY.md`). |
| R2 | **E2EE / AI boundary is misunderstood** — an agent or AI feature silently receives E2EE plaintext. | Privacy breach; the product's core promise fails. | Explicit boundary in §1.6 and §10.7; authorisation-gated agent access; `SECURITY.md` owns the mechanism. No silent decryption path exists in this design. | Residual: implementation error. Mitigated by security review gate before any agent-in-group feature ships. |
| R3 | **Group scale** — per-member delivery rows and fan-out do not scale to very large groups/channels. | Slow sends, hot partitions, timeouts. | Group vs. channel read models (§6.7, §9.3); threshold in `DATABASE_SCHEMA.md`. | Residual: the threshold is untested at scale. Load testing is required before large-community launch (`TESTING_STRATEGY.md`). |
| R4 | **Single PostgreSQL primary** is the write bottleneck. | Send latency grows; availability risk. | Read replicas, partitioning, pooler, derived read models (§9.3). Sharding is a future ADR, not a Phase 1 bet. | Residual: a true write-scale ceiling exists; it must be measured, not assumed. |
| R5 | **Redis loss** is treated as data loss by a future implementer. | Duplicates, lost idempotency, lost jobs. | §9.4 table: durable idempotency in PostgreSQL; queue durability question forced at library choice (§16). | Residual: queue-library decision. ADR-016 is Proposed, not Accepted, for this reason. |
| R6 | **Provider dependence in AI** — one provider's outage or policy change breaks AI features. | AI chat/agents unavailable or degraded. | Gateway + failover (§10.3); provider-independent interface; self-hosted adapter as a fallback path. | Residual: failover changes model behaviour; the user must be told which model answered where it matters (`PRD.md`). |
| R7 | **Agent runaway / loop / cost** — an agent triggers itself or another agent repeatedly, consuming quota. | Cost spike; spam in groups; abuse vector. | Bounded steps/tokens/time per run, per-conversation agent rate limits, approval gates (§10.5, §10.8). | Residual: a novel loop shape. Mitigated by run-history visibility and admin kill-switch (Admin module). |
| R8 | **Push as a delivery crutch** — the team treats push as reliable delivery. | Messages "delivered" that were only pushed; missed messages on devices with push disabled. | Push is a wake-up, not delivery (§6.2). Delivery is the socket/backfill path + receipts. | Residual: none if the rule is followed; it is a review checklist item. |
| R9 | **Local-store divergence** — drift cache and server drift apart after a bug or a failed migration. | Stale or missing messages on one device. | Full sync as the correctness fallback (§8.3); clear-and-resync path (§8.5); sequence-based gap detection (§8.6). | Residual: a client bug that marks sync complete without completing it. Tested in `TESTING_STRATEGY.md`. |
| R10 | **Admin power without audit** — an admin action is taken without a record, or admin access is used to read private content. | Accountability failure; privacy breach. | Every mutating admin action is audited (§4.14); admin does not grant E2EE plaintext access (§1.6). | Residual: audit-store compromise. Mitigated by append-only audit + access controls in `SECURITY.md`. |
| R11 | **Media scan bypass** — an unscanned or scan-failed object is served. | Malware distribution via the product. | Blocking scan-failure policy (§11.4); confirmation gate (§11.2). | Residual: scanner product choice and its own false negatives. The scanner decision is §16. |
| R12 | **Modular monolith degrades into a big ball of mud.** | Future split becomes impossible; changes ripple unpredictably. | Module inventory + forbidden dependencies (§4.19, Appendix A); review enforcement. | Residual: discipline. The module boundaries are reviewed, not just documented. |

**Trade-offs accepted explicitly:**

- **Consistency over availability for sends:** a send that cannot be
  durably stored is rejected, even if that means a user sees an error
  during an outage. The alternative (accept-and-hope) would trade a
  visible error for silent loss.
- **At-least-once over exactly-once:** duplicates are possible on the wire
  and are deduped by clients; the system does not pretend otherwise
  (ADR-011).
- **Simplicity over scale for search and sharding:** PostgreSQL search and
  a single primary are the Phase 1 choices; scale is bought with
  measurement and a future ADR, not with premature infrastructure.
- **One deployable over microservices:** operational simplicity now, with
  a preserved split seam for later (ADR-001).

---

## 16. Open questions

These are **undecided**. No implementation should assume an answer. Each
question names who decides it and what is blocked until it is decided.

| # | Question | Decided by | Blocks |
|---|---|---|---|
| Q1 | Which Redis-backed job-queue library (and its durability guarantee — §9.4)? | Backend / DevOps at implementation | Workers, media jobs, notification fan-out, AI accounting (§4.18, §9.6). ADR-016 stays Proposed until answered. |
| Q2 | Which Flutter state-management approach, applied consistently to all features? | Flutter lead before any feature implementation | All Flutter feature modules (§5). |
| Q3 | Which billing provider (if any external provider is used), and its webhook/portal contract? | Product / Backend | Subscriptions/Billing external integration (§4.13). The internal quota interface is not blocked. |
| Q4 | Which virus/malware scanner product or service, and its latency/SLA? | Security / DevOps | Media scan hook (§11.4). The blocking policy is fixed; the product is not. |
| Q5 | LiveKit deployment: self-hosted on Kubernetes vs. LiveKit Cloud? | DevOps / Product (cost) | Calls production topology (§12.2). Local dev uses local LiveKit either way. |
| Q6 | Managed PostgreSQL/Redis vs. self-hosted in Kubernetes? | DevOps at provisioning | Production topology (§12.2). The application contract is the same either way. |
| Q7 | PostgreSQL connection pooler (e.g. PgBouncer): yes/no, and pool sizes? | Backend / DevOps at load testing | §9.3 connection load. |
| Q8 | The group/channel size threshold at which the delivery model changes (§6.7), and the channel read-position model details? | Backend, in `DATABASE_SCHEMA.md` | Group fan-out at scale; `DATABASE_SCHEMA.md` must answer it before Groups/Communities implementation. |
| Q9 | Resume window duration and reconnect backoff parameters (§7.4)? | Backend, in `API_SPEC.md` | Realtime client implementation. |
| Q10 | Idempotency-key retention period (§7.6)? | Backend, in `API_SPEC.md` | Message send implementation. |
| Q11 | Admin module: separate Flutter web entrypoint or a route in the web app (§5.4)? | Flutter lead | Admin implementation. |
| Q12 | Crash/error reporting mechanism for Flutter clients (§13.1)? | Flutter / DevOps | Client observability. |
| Q13 | CDN for media downloads: yes/no, which CDN, cache rules (§9.5)? | DevOps | Media download path in production. |
| Q14 | Agent tool sandbox mechanism (in-process vs. worker vs. container) — §10.8? | Backend / Security | Agent tool execution. The permission model is fixed; the mechanism is not. |
| Q15 | E2EE group + agent mechanism: how does an authorised agent receive group content, and what do members see? (§10.7) | Security / Product, in `SECURITY.md` | Agent-in-group for E2EE groups. **No implementation may proceed on an assumed answer.** |
| Q16 | Retention periods (media orphans, audit, AI transcripts, backups) — exact values? | Product / Security / Legal, in `PRD.md` / `SECURITY.md` | Retention jobs (§11.5, §4.15). This document deliberately states no number. |
| Q17 | Presence states beyond online/offline (`away`, `busy`)? | Product, in `PRD.md` | Presence (§7.5). |
| Q18 | Local email delivery for Auth (SMTP service vs. provider) and the local-dev capture tool (§12.1)? | Backend, when Auth's delivery mechanism is fixed | Auth verification flows in staging/prod. |

When a question is answered, record the answer in the deciding document
named above **and** update this section (mark the question answered, link
the ADR or the document section). Do not answer a question by editing code
alone.

---

## 17. Cross-references and document control

### 17.1 Companion documents

| Document | What it owns (authoritative for) | This document's relationship to it |
|---|---|---|
| `PRD.md` | Product scope, user stories, plans, quotas as product requirements, retention as product policy, AI/agent product behaviour and user-facing wording. | Architecture implements the PRD; it does not redefine product scope. Where the PRD is silent, §16 records the gap. |
| `DATABASE_SCHEMA.md` | Tables, columns, indexes, constraints, partitioning, sequences, and the channel read model. | Architecture states the invariants and the access rules; the schema states the fields. |
| `API_SPEC.md` | REST endpoints, Socket.IO events, request/response shapes, error codes, pagination, rate-limit values, resume/idempotency parameters. | Architecture states the module and flow design; the API spec states the wire contract. |
| `SECURITY.md` | Threat model, E2EE key lifecycle, authentication, authorisation, abuse, incident handling, audit retention, provider data policies. | Architecture states trust boundaries and the plaintext boundary; security states the controls and the mechanisms. |
| `ROADMAP.md` | Phase plan, milestones, and build order. | Architecture is the target the roadmap builds toward; the roadmap states when each module is built. |
| `TESTING_STRATEGY.md` | Test levels, test data, and the tests that prove the invariants in this document (dedup, backfill, failover, approval gates, scan blocking). | Architecture states what must hold; testing states how it is proven. |

### 17.2 If documents disagree

1. Stop and record the disagreement (do not silently pick a winner in code).
2. The document that **owns** the topic (table above) wins until the
   owning document is corrected.
3. Correct the non-owning document and note the change in its changelog /
   decision log.

### 17.3 Document control

| Version | Date | Change |
|---|---|---|
| v0.1 | 2026-12-01 | Initial Phase 1 architecture document. Documentation only; nothing described here is claimed as implemented. |

Future versions record: the ADR added or superseded, the open question
answered, and the companion document updated alongside it. A version that
changes an Accepted ADR must name the superseding ADR.

---

## Appendix A — Naming, boundaries, and conventions

### A.1 Module boundaries (enforced in review)

- A NestJS module owns its tables. Another module reads that data only
  through the owning module's service methods.
- A module's service methods are its public interface. A controller is the
  HTTP surface; a gateway handler is the socket surface; neither contains
  business rules that belong in a service.
- Cross-module events go through the queue or the realtime gateway — never
  by a direct import of another module's internals.
- The `common/` module (guards, filters, interceptors, logger) is the
  only module every other module may depend on without listing it.

### A.2 Naming

- **REST:** resource nouns, plural (`/conversations`, `/messages`),
  versioned base path as defined in `API_SPEC.md`. No verbs in paths.
- **Socket.IO events:** `domain:action` (`message:new`, `call:ended`,
  `group:member_added`), past tense for things that happened, imperative
  for client requests where `API_SPEC.md` defines one.
- **Socket rooms:** `user:{id}`, `conversation:{id}`, `call:{id}`,
  `device:{id}` (§7.3).
- **Database:** `snake_case` tables and columns, as defined in
  `DATABASE_SCHEMA.md`.
- **Jobs:** `domain.action` with a `job_version` field
  (e.g. `media.thumbnail.v1` — the exact names are the implementation's,
  but the versioning rule is fixed).
- **Configuration:** `UPPER_SNAKE_CASE` environment variables, validated
  at boot (§12.4).

### A.3 Error handling convention

- Domain errors are typed errors with a stable BlablaX error code
  (defined in `API_SPEC.md`); HTTP status follows the code, not the other
  way round.
- A 4xx error is the client's problem and is not retried automatically;
  a 5xx / timeout is retryable with the same idempotency key (§7.6).
- An error response never leaks internals (stack traces, provider
  payloads, credentials, SQL).

### A.4 Time and IDs

- All server timestamps are UTC. Clients display in the user's timezone.
- Server-assigned IDs are the ordering and identity authority (§7.6).
  Client-generated IDs are idempotency keys and optimistic local IDs
  only; they never become the server identity of a message.
- Clock skew: the server never trusts a client timestamp for ordering,
  expiry, or conflict resolution (§8.4).

---

## Appendix B — Glossary

| Term | Meaning in this document |
|---|---|
| Agent | A configured AI entity with a model, tools, and grants, able to act in conversations or via workflows (§10.5). |
| Agent Runtime | The service that executes agent runs: context, planning, tool calls, approval, and recording (§10.5). |
| AI Gateway | The single backend entry point for model calls, with provider adapters, routing, failover, streaming, and accounting (§10). |
| Backfill | Fetching missed messages by server sequence after a gap is detected (§8.6). |
| Channel | A conversation type inside a community, often large and often announcement-only (§4.8, §6.7). |
| Community | A grouping of channels with shared membership and moderation (§4.8). |
| Conversation | A 1:1, group, channel, or AI-chat message thread (§4.4). |
| Double Ratchet | The Signal Protocol mechanism for ongoing message encryption after session setup (§1.6). |
| drift | The Dart SQLite ORM used for the Flutter local store (§8.1). |
| Fan-out | Delivering one stored message to each recipient (§6.7). |
| Idempotency key | A client-generated UUID per mutation, letting a retry return the original result instead of duplicating the effect (§7.6). |
| LiveKit SFU | The Selective Forwarding Unit that relays WebRTC audio/video for calls (§3.2). |
| Outbox | The drift table of unsent client mutations, drained in order (§8.2). |
| Presigned URL | A short-lived, single-purpose URL authorising one storage operation (§11.2). |
| Read model | A data shape optimised for reading (e.g. conversation list) as opposed to the normalised write model (§9.7). |
| Resume token | A token letting a reconnected socket resume without a full sync, valid for a bounded window (§7.4). |
| Sender Keys | The Signal Protocol mechanism for group encryption (§1.6). |
| SFU | Selective Forwarding Unit — a media server that forwards (not mixes) WebRTC streams. |
| SSE | Server-Sent Events — the streaming transport for AI responses (§10.3). |
| X3DH | Extended Triple Diffie-Hellman — the Signal Protocol session-establishment mechanism (§1.6). |

---

*End of document — BlablaX Architecture v0.1, Phase 1, 2026-12-01.
Status: documentation only. Nothing in this document is a claim that any
runtime feature is implemented, deployed, or available to users.*
