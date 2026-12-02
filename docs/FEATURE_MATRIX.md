# BlablaX — Feature Matrix

**Version:** v0.2 — Phases 2–10 update (2026-12-01)
**Date:** 2026-12-01
**Product:** BlablaX — messaging + AI communication ecosystem
**Status of this document:** Phase 1 documentation deliverable, updated for Phases 2–10 on 2026-12-01. This matrix is a statement of what is specified, what is built, and what is not built. It is not a roadmap promise and not a test report.

## Phase 2–10 update (2026-12-01)

Backend Phases 2–10 are recorded here from `backend/BUILD_STATUS.md` test/build evidence (exact counts are cited in the affected row notes). New counts: 9 Implemented and tested (documentation only, §1 — unchanged), 26 Implemented but not fully tested, 52 Partially implemented, 64 Not implemented, 28 Not implemented; Blocked by external credentials or infrastructure — 179 rows total. Latest backend evidence: `npm test` 25 suites passed, 2 skipped, 138 tests passed, 6 skipped, 0 failures; `npm run build` succeeds (`backend/BUILD_STATUS.md`, Phase 9–10). The 2 skipped suites / 6 skipped tests are the live-Postgres/Redis integration suites — no live Postgres, Redis, Docker, S3, LiveKit, FCM/APNs, or AI provider exists on the build VM, so every Postgres/Redis/live-provider path is implemented but untested against a live service, and nothing persists without env configuration. E2EE is design-only (messages are NOT end-to-end encrypted); calls join returns 503 `LIVEKIT_NOT_CONFIGURED`; push send returns 503 `PUSH_NOT_CONFIGURED`; `npm audit` is blocked by a registry-proxy 403, so no vulnerability counts are claimed. Mobile/APK: **in progress — a separate agent is still running trying to install Flutter and build an APK, outcome pending**; `mobile/BUILD_STATUS.md` (2026-12-01) records Flutter NOT installed and the scaffold NOT compiled and says nothing about that attempt, so no mobile claim is made here. No runtime row is marked Implemented and tested: per §25 that requires the full `TESTING_STRATEGY.md` plan executed (including, for E2EE rows, the external audit, and for AI rows, a live provider call) — none of that has happened.

## Shared baseline (applies to the whole matrix)

Use exactly this baseline; do not invent a conflicting stack.

- **Product:** BlablaX — messaging (1:1, groups, communities/channels, voice/video, media) plus AI chat, AI agents, agent-in-group / agent-to-agent (authorized), and workflow automation.
- **Clients:** Flutter mobile / web.
- **Backend:** NestJS 11, PostgreSQL 16, Redis 7.4, Socket.IO, S3, LiveKit, FCM/APNs.
- **AI Gateway:** OpenAI, Anthropic Claude, Google Gemini, OpenAI-compatible self-hosted.
- **Encryption:** E2EE via Signal Protocol / libsignal.
- **Plans:** Free / Plus / Pro / Business / Enterprise. No hardcoded prices anywhere in this file.
- **Phase status:** Phase 1 is documentation only (2026-12-01).

## Honesty statement (read this first)

**Phase 1 was documentation only. Phases 2–10 added backend runtime code with unit/integration test evidence (see the Phase 2–10 update above) — but no runtime feature in this matrix is complete, tested end to end, or shipped to users.**

- The status **Implemented and tested** is used in this file **only** for the 9 Phase 1 documentation deliverables in §1, and **only** in this specific sense: *the document exists and was reviewed*. It means the document was written and reviewed. It does **not** mean the feature the document describes is built, working, tested, or available to any user.
- **No runtime feature in this file carries the status "Implemented and tested".** 26 runtime rows carry **Implemented but not fully tested** and 52 carry **Partially implemented**, each only on the test/build evidence cited in its row note (exact suite and test counts, commands run). A row is never moved on code existence alone.
- Every other runtime row is **Not implemented**, or **Not implemented; Blocked by external credentials or infrastructure** where an external dependency also applies (see Legend). The v0.1 statement that no runtime row was Partially implemented no longer applies — see the Phase 2–10 update above.
- Nothing in this matrix should be quoted as evidence that a runtime feature works. The only evidence that can move a runtime row is the evidence listed in §24, "How a status changes".

### Verification note (2026-12-01)

Sign-off verification (2026-12-01): all 9 Phase 1 documents were verified present in `docs/` — PRD.md, ARCHITECTURE.md, ROADMAP.md, TESTING_STRATEGY.md, FEATURE_MATRIX.md, API_SPEC.md, DATABASE_SCHEMA.md, SECURITY.md, and DESIGN_SYSTEM.md. An earlier draft wrongly listed `DEPLOYMENT.md` as one of the 9; that was an error — `DEPLOYMENT.md` was never in the assigned 9-document set and no such file exists. Deployment/operations content is covered in `ARCHITECTURE.md` (Deployment section). `DESIGN_SYSTEM.md` is one of the 9 deliverables (§1).

## §1 — Documentation (the 9 Phase 1 deliverables)

The 9 Phase 1 documentation deliverables. **Implemented and tested** here means only: the document exists and was reviewed. It does not mean any feature described in the document is built. See the Verification note above: re-verify each file in `docs/` at Phase 1 sign-off.

| Feature | Status | Evidence / Notes | Doc reference | Owner |
|---|---|---|---|---|
| PRD.md — Product Requirements Document: vision, personas, goals/non-goals, success metrics, requirements | Implemented and tested | Phase 1 deliverable. Status means the document exists and was reviewed. It is a specification, not a working product. `PRD.md` was present in `docs/` at the time of writing; the remaining files in this table were in production in parallel and must be re-verified at sign-off. | PRD.md | TBD |
| ARCHITECTURE.md — System architecture: Flutter clients, NestJS 11 backend, PostgreSQL 16, Redis 7.4, Socket.IO, S3, LiveKit, FCM/APNs, AI Gateway, E2EE | Implemented and tested | Phase 1 deliverable. Status means the document exists and was reviewed. It is a design specification, not a running system. Re-verify file presence at sign-off. | ARCHITECTURE.md | TBD |
| ROADMAP.md — Phased delivery plan, milestones, dependencies, and what is explicitly out of scope per phase | Implemented and tested | Phase 1 deliverable. Status means the document exists and was reviewed. A plan is not delivery. Re-verify file presence at sign-off. | ROADMAP.md | TBD |
| TESTING_STRATEGY.md — Test strategy: unit, integration, E2E, E2EE verification, load, and acceptance criteria | Implemented and tested | Phase 1 deliverable. Status means the document exists and was reviewed. A test strategy is not test execution; no test run is claimed. Re-verify file presence at sign-off. | TESTING_STRATEGY.md | TBD |
| FEATURE_MATRIX.md — This file: feature-by-feature status matrix | Implemented and tested | Phase 1 deliverable. Status means the document exists and was reviewed. This matrix itself claims no runtime feature is implemented. | FEATURE_MATRIX.md | TBD |
| API_SPEC.md — API contract: REST endpoints, Socket.IO events, AI Gateway interfaces, error model, versioning | Implemented and tested | Phase 1 deliverable. Status means the document exists and was reviewed. A contract is not an implementation; no endpoint is claimed to respond. Verified present in `docs/` at Phase 1 sign-off (2026-12-01). | API_SPEC.md | TBD |
| DATABASE_SCHEMA.md — Data model: PostgreSQL 16 schema, Redis usage, S3 object model, migrations approach | Implemented and tested | Phase 1 deliverable. Status means the document exists and was reviewed. A schema document is not a provisioned database. This file was verified present in `docs/` at the final check (it was delivered under this name, not `DATA_MODEL.md`). | DATABASE_SCHEMA.md | TBD |
| SECURITY.md — Security design: threat model, E2EE design (Signal Protocol / libsignal), key management, abuse handling, audit plan | Implemented and tested | Phase 1 deliverable. Status means the document exists and was reviewed. A security design is not a verified implementation and is not a passed audit. Re-verify file presence and exact filename at sign-off. | SECURITY.md | TBD |
| DESIGN_SYSTEM.md — Design system: BlablaX brand identity, tokens, typography, light/dark/dynamic themes, Arabic RTL + English LTR, components, empty/loading/error/offline states, accessibility | Implemented and tested | Phase 1 deliverable. Status means the document exists and was reviewed. A design system is not a built UI; no screen or component is claimed implemented. Verified present in `docs/` at Phase 1 sign-off (2026-12-01). | DESIGN_SYSTEM.md | TBD |

**Section count:** 9 rows — 9 Implemented and tested (documentation sense only), 0 any other status.

---

## §2 — Auth & accounts

| Feature | Status | Evidence / Notes | Doc reference | Owner |
|---|---|---|---|---|
| Email/password sign-up and sign-in | Implemented but not fully tested | Backend register/login/refresh/logout with rotating refresh tokens tested (`auth.service.spec.ts`; Phase 1: `npm test` 8 suites / 32 tests, 0 failures; register smoke test returned 200 with JWTs). In-memory fallback on this VM — live Postgres untested; no client. Part of the Phase 9–10 run: 25 suites passed, 2 skipped, 138 tests passed, 6 skipped. | PRD.md, ARCHITECTURE.md | TBD |
| Phone-number sign-up and OTP verification | Not implemented | No phone sign-up or OTP flow exists. Requires an SMS/OTP provider to verify (see §23). | PRD.md, ARCHITECTURE.md | TBD |
| Social sign-in (Apple / Google) | Not implemented; Blocked by external credentials or infrastructure | No social sign-in exists. Blocked on Apple Developer account and Google OAuth credentials. | PRD.md, ARCHITECTURE.md | TBD |
| Session management (JWT access/refresh tokens, revocation, multi-device sessions) | Implemented but not fully tested | Sessions list/revoke + rotating refresh tested (`auth.service.spec.ts`); boot smoke test listed 2 sessions (register + login). In-memory fallback (sessions lost on restart); no live-Postgres verification. | ARCHITECTURE.md | TBD |
| Password reset and account recovery | Not implemented | No reset or recovery flow exists. Requires a working email delivery path to verify. | PRD.md | TBD |
| Profile creation and editing (display name, username, avatar, bio) | Implemented but not fully tested | Backend `GET/PATCH /users/me` + privacy settings tested (`users.service.spec.ts`, Phase 1). No avatar upload wired; no profile screens (no client). | PRD.md | TBD |
| Account deletion and data export | Not implemented | No deletion or export flow exists. Deletion must also cover E2EE key material and media in S3; none of that exists. | PRD.md, SECURITY.md | TBD |
| Two-factor authentication — authenticator app (TOTP) | Implemented but not fully tested | TOTP via otplib (`two-factor.spec.ts`, 9 tests, Phase 9–10): setup returns secret + otpauth URI + 10 single-use bcrypt-hashed recovery codes, confirm/verify/disable, 5 failures → 15-min lockout; login on a 2FA account returns 401 `TWO_FACTOR_REQUIRED` with no tokens. In-memory only (no `user_two_factor` table; DDL proposed in the service header); TOTP secret AES-256-GCM-encrypted with an env key, no KMS. No client wiring verified. | SECURITY.md, PRD.md | TBD |
| Two-factor authentication — SMS | Not implemented; Blocked by external credentials or infrastructure | No SMS 2FA exists. Blocked on an SMS provider account and credentials. | SECURITY.md | TBD |
| Device management (list devices/sessions, revoke a device) | Implemented but not fully tested | Session list/revoke covers device sessions (`auth.service.spec.ts`). No per-device names/types; push-device registration exists separately (see §9). | SECURITY.md, ARCHITECTURE.md | TBD |

**Section count:** 10 rows — 5 Implemented but not fully tested, 3 Not implemented, 2 Not implemented + Blocked.

---

## §3 — 1:1 messaging

| Feature | Status | Evidence / Notes | Doc reference | Owner |
|---|---|---|---|---|
| Send and receive text messages (realtime via Socket.IO) | Implemented but not fully tested | Send/list tested (`messages.service.spec.ts`); live WebSocket e2e over real Socket.IO (`realtime.gateway.e2e.spec.ts`): handshake auth, room join, typing over the wire, offline-queue drain on reconnect exactly once. In-memory fallback; no live Postgres/Redis; no client. Phase 9–10: 25 suites passed, 2 skipped, 138 tests passed, 6 skipped. | PRD.md, ARCHITECTURE.md | TBD |
| Message delivery receipts (sent / delivered / read) | Implemented but not fully tested | sent → delivered → read + receipts endpoint tested (`messages-search-receipts.spec.ts`, Phase 5–8: 17 suites passed, 2 skipped, 77 tests passed, 6 skipped). Durable read signal is `messages.read_by`; the per-participant breakdown is in-memory only (no `message_deliveries` table; DDL in `MIGRATION_NOTE_002.md`). | PRD.md | TBD |
| Typing indicators and presence (online / last seen) | Implemented but not fully tested | Typing broadcast + presence on connect/disconnect tested in the WS gateway spec and live e2e (`realtime.gateway.spec.ts`, `realtime.gateway.e2e.spec.ts`). Presence leak on crash (no TTL/reaper); Redis-backed only when `REDIS_URL` is set, untested live. | PRD.md | TBD |
| Message editing | Implemented but not fully tested | Sender-only edit tested (`messages.service.spec.ts`, Phase 1). No edit history; no E2EE interaction (messages are not encrypted — see the E2EE row below). | PRD.md | TBD |
| Message deletion (delete for me / delete for everyone) | Implemented but not fully tested | Soft-delete tested (`messages.service.spec.ts`, Phase 1). Delete-for-me vs delete-for-everyone is not modelled as separate behaviours. | PRD.md | TBD |
| Replies and quoted messages | Implemented but not fully tested | `replyToId` is stored on send (`Message`, `SendMessageDto`) and carried through channel posts. No quote rendering or threading UI (no client). | PRD.md | TBD |
| Emoji reactions | Not implemented | No reaction picker, storage, or rendering exists. | PRD.md | TBD |
| Message forwarding | Not implemented | No forwarding flow exists. | PRD.md | TBD |
| Disappearing messages / message timers | Not implemented | No timer, expiry, or deletion-on-expiry exists. | PRD.md, SECURITY.md | TBD |
| Drafts (unsent message text preserved per conversation) | Not implemented | No draft storage exists. | PRD.md | TBD |
| Message pinning in 1:1 chats | Not implemented | No pinning exists. | PRD.md | TBD |
| E2EE of 1:1 messages (Signal Protocol / libsignal) | Not implemented | No E2EE message encryption exists — messages are NOT end-to-end encrypted. Server stores/distributes only public key bundles (`src/e2ee/`, `e2ee.spec.ts` 10 tests); libsignal verified standalone (`scripts/verify-libsignal.mjs`) but NOT imported by the Nest app (ESM/CommonJS incompatibility, `src/e2ee/E2EE_DESIGN.md`). See also §19 — the E2EE implementation and its external audit are both outstanding. | SECURITY.md, ARCHITECTURE.md | TBD |

**Section count:** 12 rows — 6 Implemented but not fully tested, 6 Not implemented.

---

## §4 — Groups

| Feature | Status | Evidence / Notes | Doc reference | Owner |
|---|---|---|---|---|
| Create a group; add and remove members | Partially implemented | Group creation + adding members exist and are tested (conversation type `group`, `addParticipant`; Phase 1 suites). No remove-participant route exists in `ConversationsController` — removal is not implemented. | PRD.md | TBD |
| Group roles (admin / member) and role permissions | Partially implemented | Participant roles `owner` / `admin` / `member` are modelled and stored (creator is `owner`); `addParticipant` accepts a role. No enforcement in conversations — any participant can add members, and there is no role-change endpoint. (Communities do enforce owner/admin for member adds — see §5.) | PRD.md, ARCHITECTURE.md | TBD |
| Group info, avatar, description, and invite link | Partially implemented | Group title + participants exist (`Conversation.title`). No avatar, description, or invite link. | PRD.md | TBD |
| Group messaging (delivery/read semantics in groups) | Implemented but not fully tested | Group conversations use the same tested send/list/receipts path as 1:1 (see §3; `messages-search-receipts.spec.ts`). No client. | PRD.md | TBD |
| Mentions (@user) and replies in groups | Partially implemented | Replies exist via `replyToId` (see §3). No @mention parsing or mention notification exists. | PRD.md | TBD |
| Group message pinning and announcements | Not implemented | No pinning or announcement-only mode exists. | PRD.md | TBD |
| Group member limits and large-group handling | Not implemented | No limits, pagination, or large-group behaviour exists. | PRD.md, ARCHITECTURE.md | TBD |
| Group E2EE (Signal Protocol / libsignal) | Not implemented | No group E2EE exists; Sender Keys are not implemented. Group key distribution is specified in SECURITY.md, not built. Messages are NOT end-to-end encrypted (see §3 E2EE row). | SECURITY.md, ARCHITECTURE.md | TBD |

**Section count:** 8 rows — 1 Implemented but not fully tested, 4 Partially implemented, 3 Not implemented.

---

## §5 — Communities / channels

| Feature | Status | Evidence / Notes | Doc reference | Owner |
|---|---|---|---|---|
| Create a community with sub-channels | Implemented but not fully tested | Community/channel create/list tested (`communities.spec.ts`, Phase 5–8: 17 suites passed, 2 skipped, 77 tests passed, 6 skipped). Community/channel metadata is in-memory only (no tables; DDL proposed in `MIGRATION_NOTE_002.md`). | PRD.md | TBD |
| Channel types (announcement channel, discussion channel) | Not implemented | Channels exist, but with no announcement/discussion type distinction (a channel is a conversation of type `channel`) and no per-type posting rules. | PRD.md | TBD |
| Channel membership and roles (owner / admin / moderator / member) | Implemented but not fully tested | Channel membership/roles reuse conversation participants; adding members is enforced owner/admin-only and tested (`communities.spec.ts`); joining a community adds the user to its existing channel conversations (a bug found and fixed by these tests). No `moderator` role distinct from admin. | PRD.md | TBD |
| Channel posting and commenting | Partially implemented | Posting to a channel is tested (`postToChannel` reuses `MessagesService`, `communities.spec.ts`). No separate comment/thread model exists. | PRD.md | TBD |
| Channel moderation (remove post/member, slow mode) | Partially implemented | Message delete + admin report list/resolve exist and are tested (see §18). No slow mode and no channel-specific mute/ban. See also §18 and §19. | PRD.md, SECURITY.md | TBD |
| Public vs private channels and discovery | Not implemented | No discovery, search, or join flow for channels exists. | PRD.md | TBD |
| Channel notification and mute controls | Not implemented | No per-channel notification controls exist. Global (per-user) notification preferences exist — see §9. | PRD.md | TBD |
| Channel E2EE / access control | Not implemented | No channel encryption or access-control enforcement exists. | SECURITY.md, ARCHITECTURE.md | TBD |

**Section count:** 8 rows — 2 Implemented but not fully tested, 2 Partially implemented, 4 Not implemented.

---

## §6 — Voice / video calls

| Feature | Status | Evidence / Notes | Doc reference | Owner |
|---|---|---|---|---|
| 1:1 voice call | Partially implemented | Call state machine tested (`calls.spec.ts`, 7 tests, Phase 9–10): create (ringing), get, list, leave, end. Join returns 503 `LIVEKIT_NOT_CONFIGURED` — no LiveKit SDK, server, or credentials, so no media flows. Blocked on LiveKit for any real call. | PRD.md, ARCHITECTURE.md | TBD |
| 1:1 video call | Partially implemented | Call state machine tested (`calls.spec.ts`, 7 tests, Phase 9–10): create (ringing), get, list, leave, end. Join returns 503 `LIVEKIT_NOT_CONFIGURED` — no LiveKit SDK, server, or credentials, so no media flows. Blocked on LiveKit for any real call. | PRD.md, ARCHITECTURE.md | TBD |
| Group voice call | Partially implemented | Call state machine tested (`calls.spec.ts`, 7 tests, Phase 9–10): create (ringing), get, list, leave, end. Join returns 503 `LIVEKIT_NOT_CONFIGURED` — no LiveKit SDK, server, or credentials, so no media flows. Blocked on LiveKit for any real call. | PRD.md, ARCHITECTURE.md | TBD |
| Group video call | Partially implemented | Call state machine tested (`calls.spec.ts`, 7 tests, Phase 9–10): create (ringing), get, list, leave, end. Join returns 503 `LIVEKIT_NOT_CONFIGURED` — no LiveKit SDK, server, or credentials, so no media flows. Blocked on LiveKit for any real call. | PRD.md, ARCHITECTURE.md | TBD |
| Screen sharing in calls | Not implemented; Blocked by external credentials or infrastructure | No screen sharing exists. Blocked on LiveKit deployment and credentials. | PRD.md, ARCHITECTURE.md | TBD |
| Call signalling via Socket.IO | Not implemented | No Socket.IO call signalling (offer/answer, ring) exists. A REST call state machine exists and is tested (`calls.spec.ts`, 7 tests) — see the 1:1 voice call row. | ARCHITECTURE.md | TBD |
| Call recording | Not implemented; Blocked by external credentials or infrastructure | No call recording exists. Blocked on LiveKit and on S3 storage for recordings. | PRD.md, ARCHITECTURE.md | TBD |
| Call history and missed-call handling | Partially implemented | `GET /calls?conversation_id=` lists calls (`calls.spec.ts`). No missed-call records or handling. | PRD.md | TBD |
| Push for incoming calls (CallKit / FCM / APNs) | Not implemented; Blocked by external credentials or infrastructure | No incoming-call push exists. Blocked on FCM/APNs credentials and Apple Developer account. | ARCHITECTURE.md | TBD |
| Noise suppression / echo cancellation | Not implemented; Blocked by external credentials or infrastructure | No audio processing exists. Depends on the LiveKit media path. | ARCHITECTURE.md | TBD |

**Section count:** 10 rows — 5 Partially implemented, 1 Not implemented, 4 Not implemented + Blocked.

---

## §7 — Media & files

| Feature | Status | Evidence / Notes | Doc reference | Owner |
|---|---|---|---|---|
| Send images | Partially implemented | Type/size validation + presign tested (`media.service.spec.ts`, Phase 1); presign records `media_assets` metadata and `POST /media/:id/complete` (idempotent, owner-checked) tested (`media-complete.spec.ts`, Phase 5–8). Presign returns 400 without S3 credentials — no real upload to S3/MinIO was ever verified. Blocked on S3-compatible storage for real delivery. | PRD.md, ARCHITECTURE.md | TBD |
| Send video | Partially implemented | Type/size validation + presign tested (`media.service.spec.ts`, Phase 1); presign records `media_assets` metadata and `POST /media/:id/complete` (idempotent, owner-checked) tested (`media-complete.spec.ts`, Phase 5–8). Presign returns 400 without S3 credentials — no real upload to S3/MinIO was ever verified. Blocked on S3-compatible storage for real delivery. | PRD.md, ARCHITECTURE.md | TBD |
| Send voice messages | Partially implemented | Type/size validation + presign tested (`media.service.spec.ts`, Phase 1); presign records `media_assets` metadata and `POST /media/:id/complete` (idempotent, owner-checked) tested (`media-complete.spec.ts`, Phase 5–8). Presign returns 400 without S3 credentials — no real upload to S3/MinIO was ever verified. Blocked on S3-compatible storage for real delivery. A voice message travels as an audio file through the same flow; no recording exists. | PRD.md, ARCHITECTURE.md | TBD |
| Send documents / files | Partially implemented | Type/size validation + presign tested (`media.service.spec.ts`, Phase 1); presign records `media_assets` metadata and `POST /media/:id/complete` (idempotent, owner-checked) tested (`media-complete.spec.ts`, Phase 5–8). Presign returns 400 without S3 credentials — no real upload to S3/MinIO was ever verified. Blocked on S3-compatible storage for real delivery. | PRD.md, ARCHITECTURE.md | TBD |
| Media gallery and in-chat viewer | Not implemented | No gallery or viewer exists. Backend `GET /media` (list my uploads) and `GET /media/:id` exist, but no gallery UI. | PRD.md | TBD |
| Media compression and thumbnails | Not implemented | No compression or thumbnail generation exists. | ARCHITECTURE.md | TBD |
| File size limits per plan | Not implemented | No per-plan size enforcement exists. Size/type validation exists (`media.service.spec.ts`) but the limits are not per-plan; plan quotas cover AI tokens only (see §17). | PRD.md | TBD |
| Media E2EE (encrypted media at rest / in transit) | Not implemented; Blocked by external credentials or infrastructure | No encrypted media handling exists. Blocked on S3 storage and on the E2EE implementation (§19). | SECURITY.md, ARCHITECTURE.md | TBD |

**Section count:** 8 rows — 4 Partially implemented, 3 Not implemented, 1 Not implemented + Blocked.

---

## §8 — Search

| Feature | Status | Evidence / Notes | Doc reference | Owner |
|---|---|---|---|---|
| Search messages within a conversation | Implemented but not fully tested | `GET /messages/search?q=...` tested (`messages-search-receipts.spec.ts`, Phase 5–8): scoped to conversations the caller participates in; Pg parameterised `ILIKE` / in-memory substring. Live-Postgres path untested; substring only, no ranked FTS; `%`/`_` act as LIKE wildcards. | PRD.md | TBD |
| Global search across conversations | Implemented but not fully tested | The same `GET /messages/search` endpoint searches across all of the caller's conversations (see the row above) — there is no separate global endpoint. Same limits apply. | PRD.md, ARCHITECTURE.md | TBD |
| Search media / files / links shared | Not implemented | No shared-media search exists. Search is message-content substring only. | PRD.md | TBD |
| Search contacts, groups, and channels | Not implemented | No user-facing directory search exists. Admin `GET /admin/users?q=` exists (see §18). | PRD.md | TBD |
| Search filters (date, sender, message type) | Not implemented | No search filters exist. | PRD.md | TBD |
| Search in AI chat history | Not implemented | No AI-history search exists — there is no AI chat history store (see §12). | PRD.md | TBD |

**Section count:** 6 rows — 2 Implemented but not fully tested, 4 Not implemented.

---

## §9 — Notifications

| Feature | Status | Evidence / Notes | Doc reference | Owner |
|---|---|---|---|---|
| Push notifications — mobile | Not implemented; Blocked by external credentials or infrastructure | No push delivery exists: `POST /notifications/send-test` returns 503 `PUSH_NOT_CONFIGURED` (`notifications.spec.ts`, Phase 9–10). No FCM/APNs SDK is installed and no credentials exist. Blocked on FCM and APNs credentials. | ARCHITECTURE.md, PRD.md | TBD |
| Push notifications — web | Not implemented | No web push exists. | ARCHITECTURE.md | TBD |
| In-app notification centre | Partially implemented | Backend list + mark-read + device registration + preferences tested (`notifications.spec.ts`, 6 tests, Phase 9–10); state is in-memory only. No client centre UI exists. | PRD.md | TBD |
| Notification preferences per chat (mute, custom sound) | Not implemented | No per-chat notification settings exist. Preferences are global per user (`NotificationPreferences` keyed by userId). | PRD.md | TBD |
| Email notifications | Not implemented; Blocked by external credentials or infrastructure | No email notifications exist. Blocked on an email delivery provider and credentials. | PRD.md | TBD |
| Mention and reply notifications | Not implemented | No mention/reply notification logic exists. Depends on §4, which is not implemented. | PRD.md | TBD |
| Notification badges / unread counts | Not implemented | No badge or unread-count endpoint exists. Read state exists via `readBy` / receipts (see §3). | PRD.md | TBD |

**Section count:** 7 rows — 1 Partially implemented, 4 Not implemented, 2 Not implemented + Blocked.

---

## §10 — Offline sync

| Feature | Status | Evidence / Notes | Doc reference | Owner |
|---|---|---|---|---|
| Offline message queue (send while offline, deliver on reconnect) | Implemented but not fully tested | Live WebSocket e2e: offline-queued messages delivered on reconnect exactly once (`realtime.gateway.e2e.spec.ts`, Phase 9–10). Redis-backed when `REDIS_URL` is set (untested live); in-memory fallback loses the queue on restart. | PRD.md, ARCHITECTURE.md | TBD |
| Message history sync on reconnect | Partially implemented | The message list endpoint plus the offline-queue drain cover missed messages on reconnect; no dedicated sync protocol or sync test exists. | ARCHITECTURE.md | TBD |
| Offline read-state sync | Partially implemented | `markRead` / `markDelivered` + receipts exist and are tested (see §3); no offline read-state sync protocol exists. | ARCHITECTURE.md | TBD |
| Local encrypted message cache (Flutter) | Not implemented | No local cache exists. Depends on the E2EE design (§19), which is not implemented. | SECURITY.md, ARCHITECTURE.md | TBD |
| Conflict resolution (edits/deletes made while offline) | Not implemented | No conflict-resolution rules are implemented. | ARCHITECTURE.md | TBD |
| Background sync / fetch | Not implemented | No background sync exists. | ARCHITECTURE.md | TBD |

**Section count:** 6 rows — 1 Implemented but not fully tested, 2 Partially implemented, 3 Not implemented.

---

## §11 — AI Gateway (per provider)

| Feature | Status | Evidence / Notes | Doc reference | Owner |
|---|---|---|---|---|
| OpenAI provider adapter | Partially implemented | Adapter exists (`src/ai/providers/`, wired into `AiModule`); admin `providers()` lists its configured state; the gateway refuses clearly with `ProviderKeyMissingError` when no key is configured (`ai-gateway.service.spec.ts`, 6 tests, Phase 2). No live provider call was ever made; no keys exist on this VM. Blocked on a provider API key for any real call. | ARCHITECTURE.md, PRD.md | TBD |
| Anthropic Claude provider adapter | Partially implemented | Adapter exists (`src/ai/providers/`, wired into `AiModule`); admin `providers()` lists its configured state; the gateway refuses clearly with `ProviderKeyMissingError` when no key is configured (`ai-gateway.service.spec.ts`, 6 tests, Phase 2). No live provider call was ever made; no keys exist on this VM. Blocked on a provider API key for any real call. | ARCHITECTURE.md, PRD.md | TBD |
| Google Gemini provider adapter | Partially implemented | Adapter exists (`src/ai/providers/`, wired into `AiModule`); admin `providers()` lists its configured state; the gateway refuses clearly with `ProviderKeyMissingError` when no key is configured (`ai-gateway.service.spec.ts`, 6 tests, Phase 2). No live provider call was ever made; no keys exist on this VM. Blocked on a provider API key for any real call. | ARCHITECTURE.md, PRD.md | TBD |
| OpenAI-compatible self-hosted provider adapter | Partially implemented | Adapter exists (`src/ai/providers/`, wired into `AiModule`); admin `providers()` lists its configured state; the gateway refuses clearly with `ProviderKeyMissingError` when no endpoint is configured (`ai-gateway.service.spec.ts`, 6 tests, Phase 2). No live call was ever made. Blocked on a provisioned self-hosted endpoint and its credentials for any real call. | ARCHITECTURE.md, PRD.md | TBD |
| Provider routing and model selection | Implemented but not fully tested | Routing + model registry tested (`src/ai/__tests__/` routing suite; `ai-gateway.service.spec.ts`). Never exercised against a live provider. | ARCHITECTURE.md | TBD |
| Provider fallback and retry | Implemented but not fully tested | Failover tested in the gateway spec (refuses / falls back without faking a reply); retry behaviour unit-tested. Never exercised against a live provider outage. | ARCHITECTURE.md | TBD |
| Provider API key management, per-provider rate limits, and cost tracking | Partially implemented | Usage tracking + quotas tested (`quota-enforcement.spec.ts`, Phase 5–8); `AiRateLimitGuard` (60/min per user) tested (`security.spec.ts`, Phase 9–10). Keys are env vars only — no rotation, no KMS, no billing/metering path. Blocked on provider API keys for any real cost tracking. | ARCHITECTURE.md | TBD |

**Section count:** 7 rows — 2 Implemented but not fully tested, 5 Partially implemented.

---

## §12 — AI chat (streaming, memory, RAG, multimodal)

| Feature | Status | Evidence / Notes | Doc reference | Owner |
|---|---|---|---|---|
| 1:1 AI chat (text) | Partially implemented | `POST /ai/chat` + gateway tested with stub/no-key refusal (`ai.controller.spec.ts`: valid JWT → 200 on `/ai/models`; chat without keys fails honestly with 502, never a fake reply). No live provider call; no client (the mobile AI repository is a deliberate stub). Blocked on AI provider API keys (§11) for any real reply. | PRD.md, ARCHITECTURE.md | TBD |
| Streaming responses (SSE) | Partially implemented | `POST /ai/stream` (SSE) exists with a gateway SSE util. No live stream was ever verified against a real provider. Blocked on AI provider API keys. | ARCHITECTURE.md | TBD |
| Conversation memory (short-term, within a chat) | Partially implemented | The gateway accepts caller-supplied `messages[]` on each call (stateless); there is no server-side conversation memory store. Blocked on AI provider API keys for any real conversation. | PRD.md, ARCHITECTURE.md | TBD |
| Long-term memory / user profile memory | Not implemented; Blocked by external credentials or infrastructure | No long-term memory exists. Blocked on AI provider API keys and on a storage design for memory. | PRD.md | TBD |
| RAG over user documents / knowledge | Not implemented; Blocked by external credentials or infrastructure | No RAG pipeline exists — design-only (`src/ai/RAG_DESIGN.md`): needs an embeddings provider + pgvector; no code. Blocked on AI provider API keys and on vector-store infrastructure. | PRD.md, ARCHITECTURE.md | TBD |
| Multimodal input — image | Not implemented; Blocked by external credentials or infrastructure | No image input to AI exists. Blocked on AI provider API keys and on media handling (§7). | PRD.md | TBD |
| Multimodal input — voice / audio | Not implemented; Blocked by external credentials or infrastructure | No voice input to AI exists. Blocked on AI provider API keys and on media handling (§7). | PRD.md | TBD |
| AI chat history, export, and deletion | Not implemented | No AI chat history, export, or deletion exists. Usage records (`ai_usage`) exist but are not a chat history and have no export/delete. | PRD.md, SECURITY.md | TBD |

**Section count:** 8 rows — 3 Partially implemented, 1 Not implemented, 4 Not implemented + Blocked.

---

## §13 — AI agents (types, tools, permissions)

| Feature | Status | Evidence / Notes | Doc reference | Owner |
|---|---|---|---|---|
| Prebuilt agent types (as defined in PRD — e.g. assistant, summariser, researcher, helper) | Partially implemented | An `AgentKind` taxonomy exists (`personal_assistant`, `research`, `writing`, `translation`, `coding`, `scheduling`, `customer_support`, `custom`) with CRUD tested (`agents.controller.spec.ts`, Phase 5–8). Kinds are labels — no distinct prebuilt behaviour, tools, or prompts per kind. Blocked on AI provider API keys (§11) for any run. | PRD.md | TBD |
| Custom agent creation (name, instructions, model choice) | Implemented but not fully tested | Agent CRUD (create/list/get/update/enable/disable/delete), owner-scoped, tested (`agents.controller.spec.ts`, `agent-runtime.spec.ts`, Phase 5–8). Runs are single-step only. | PRD.md | TBD |
| Agent tools — web search | Not implemented; Blocked by external credentials or infrastructure | No agent web-search tool exists — the `executeTool` stub refuses clearly instead of faking a result. Blocked on a search provider and its credentials. | PRD.md, ARCHITECTURE.md | TBD |
| Agent tools — file / document access | Not implemented; Blocked by external credentials or infrastructure | No agent file-access tool exists — the `executeTool` stub refuses clearly instead of faking a result. Blocked on S3 storage (§7). | PRD.md, ARCHITECTURE.md | TBD |
| Agent tools — calendar / external integrations | Not implemented; Blocked by external credentials or infrastructure | No agent integration tools exist — the `executeTool` stub refuses clearly instead of faking a result. Blocked on the credentials of each external service. | PRD.md | TBD |
| Agent tools — code execution / sandbox | Not implemented; Blocked by external credentials or infrastructure | No code-execution tool exists — the `executeTool` stub refuses clearly instead of faking a result. Blocked on sandbox infrastructure. | PRD.md, ARCHITECTURE.md | TBD |
| Agent permissions and scopes (what an agent may do) | Partially implemented | `runAgent` scope/E2EE/owner checks are tested via run refusals (`agent-runtime.spec.ts`, Phase 5–8). No general permission/scope model is enforced beyond those run checks. | PRD.md, SECURITY.md | TBD |
| Agent usage limits per plan | Partially implemented | Plan quota is enforced via the gateway (`quota-enforcement.spec.ts`); there are no agent-specific usage limits and no billing (§17). | PRD.md | TBD |
| Agent audit log (actions taken by agents) | Implemented but not fully tested | `GET /agents/:id/audit` + agent audit entries tested (`agent-runtime.spec.ts`, Phase 5–8). Audit store is in-memory only. | SECURITY.md, PRD.md | TBD |

**Section count:** 9 rows — 2 Implemented but not fully tested, 3 Partially implemented, 4 Not implemented + Blocked.

---

## §14 — Agent-in-group

| Feature | Status | Evidence / Notes | Doc reference | Owner |
|---|---|---|---|---|
| Add an AI agent to a group (authorized) | Partially implemented | An agent run is scoped to a conversation: `runAgent` checks conversation scope and refuses wrong-conversation runs (`agent-runtime.spec.ts`). There is no add/invite flow and no group membership for agents. | PRD.md | TBD |
| Agent mention invocation (@agent) in a group | Not implemented | No mention invocation exists. | PRD.md | TBD |
| Agent auto-reply rules in a group | Not implemented | No auto-reply rules exist. | PRD.md | TBD |
| Agent permissions inside a group (read scope, post scope) | Partially implemented | The run scope checks apply in group conversations (see the row above); there is no read/post scope model for agents in groups. | PRD.md, SECURITY.md | TBD |
| Agent removal / revocation from a group | Partially implemented | Disabling an agent is tested (`agents.controller.spec.ts`) and stops its runs. There is no group-specific removal flow. | PRD.md, SECURITY.md | TBD |
| Agent message attribution (messages labelled as from an agent) | Not implemented | No agent labelling exists. | PRD.md | TBD |

**Section count:** 6 rows — 3 Partially implemented, 3 Not implemented.

---

## §15 — Agent-to-agent

| Feature | Status | Evidence / Notes | Doc reference | Owner |
|---|---|---|---|---|
| Authorized agent-to-agent messaging | Not implemented | No agent-to-agent messaging exists. The authorization requirement is specified in PRD, not built. | PRD.md, SECURITY.md | TBD |
| Agent-to-agent task delegation | Not implemented | No delegation flow exists. | PRD.md | TBD |
| Agent-to-agent permission model (which agents may talk to which) | Not implemented | No permission model exists. | SECURITY.md, PRD.md | TBD |
| Agent-to-agent conversation audit | Not implemented | No audit trail exists. | SECURITY.md | TBD |
| Agent-to-agent rate limits and abuse controls | Not implemented | No rate limits or abuse controls exist. | SECURITY.md | TBD |
| Human approval gate for agent-to-agent actions | Not implemented | No approval gate exists for agent-to-agent actions — no agent-to-agent delivery exists. A human approval flow exists for single-agent tool runs (approve/deny, single-use, 15-min, tested in `agent-runtime.spec.ts`) but it does not cover agent-to-agent actions. | PRD.md, SECURITY.md | TBD |

**Section count:** 6 rows — 6 Not implemented.

---

## §16 — Automation / workflows

| Feature | Status | Evidence / Notes | Doc reference | Owner |
|---|---|---|---|---|
| Workflow builder (trigger → actions) | Not implemented | No workflow builder exists. Agent runs are single-step only (one model call, at most one tool call per run) — that is not a workflow engine. | PRD.md | TBD |
| Triggers (message received, schedule, keyword) | Not implemented | No triggers exist. | PRD.md | TBD |
| Actions (send message, call agent, create task) | Not implemented | No workflow actions exist. Depends on messaging (§3) and agents (§13), both not implemented. | PRD.md | TBD |
| Scheduled / recurring workflows | Not implemented | No scheduling exists. | PRD.md | TBD |
| Workflow templates | Not implemented | No templates exist. | PRD.md | TBD |
| Workflow run history and logs | Not implemented | No run history exists. | PRD.md | TBD |
| Workflow permissions and plan limits | Not implemented | No workflow permissions or plan limits are enforced. | PRD.md, SECURITY.md | TBD |

**Section count:** 7 rows — 7 Not implemented.

---

## §17 — Subscriptions / billing (per tier)

No prices are stated in this file. Tier rows describe entitlements as specified, not a working billing system.

| Feature | Status | Evidence / Notes | Doc reference | Owner |
|---|---|---|---|---|
| Free tier entitlements | Partially implemented | Plan quota dimensions are defined (`src/subscriptions/plans.ts`, no prices); `PlanService` resolves the user's stored plan; `POST /admin/users/:id/plan` tested (`admin-rbac.spec.ts`); quota enforced per real plan (`quota-enforcement.spec.ts`, Phase 5–8). Enforcement covers AI token quota only — no messaging/media/agent feature gates. | PRD.md | TBD |
| Plus tier entitlements | Partially implemented | Plan quota dimensions are defined (`src/subscriptions/plans.ts`, no prices); `PlanService` resolves the user's stored plan; `POST /admin/users/:id/plan` tested (`admin-rbac.spec.ts`); quota enforced per real plan (`quota-enforcement.spec.ts`, Phase 5–8). Enforcement covers AI token quota only — no messaging/media/agent feature gates. | PRD.md | TBD |
| Pro tier entitlements | Partially implemented | Plan quota dimensions are defined (`src/subscriptions/plans.ts`, no prices); `PlanService` resolves the user's stored plan; `POST /admin/users/:id/plan` tested (`admin-rbac.spec.ts`); quota enforced per real plan (`quota-enforcement.spec.ts`, Phase 5–8). Enforcement covers AI token quota only — no messaging/media/agent feature gates. | PRD.md | TBD |
| Business tier entitlements | Partially implemented | Plan quota dimensions are defined (`src/subscriptions/plans.ts`, no prices); `PlanService` resolves the user's stored plan; `POST /admin/users/:id/plan` tested (`admin-rbac.spec.ts`); quota enforced per real plan (`quota-enforcement.spec.ts`, Phase 5–8). Enforcement covers AI token quota only — no messaging/media/agent feature gates. | PRD.md | TBD |
| Enterprise tier entitlements | Partially implemented | Plan quota dimensions are defined (`src/subscriptions/plans.ts`, no prices); `PlanService` resolves the user's stored plan; `POST /admin/users/:id/plan` tested (`admin-rbac.spec.ts`); quota enforced per real plan (`quota-enforcement.spec.ts`, Phase 5–8). Enforcement covers AI token quota only — no messaging/media/agent feature gates. | PRD.md | TBD |
| Payment processing (subscribe / upgrade / downgrade) | Not implemented; Blocked by external credentials or infrastructure | No payment processing exists. Blocked on a payment provider account and credentials (provider not yet selected). | PRD.md, ARCHITECTURE.md | TBD |
| Invoicing, receipts, and tax handling | Not implemented; Blocked by external credentials or infrastructure | No invoicing exists. Blocked on a payment provider. | PRD.md | TBD |
| Trials, coupons, and grace period | Not implemented; Blocked by external credentials or infrastructure | No trials, coupons, or grace-period handling exists. Blocked on a payment provider. | PRD.md | TBD |
| Plan enforcement (feature gates, quotas, usage metering) | Partially implemented | AI quota is enforced per plan and tested (see the tier rows above). No feature gates, usage metering, or billing exist. | PRD.md, ARCHITECTURE.md | TBD |

**Section count:** 9 rows — 6 Partially implemented, 3 Not implemented + Blocked.

---

## §18 — Admin dashboard (each admin area)

| Feature | Status | Evidence / Notes | Doc reference | Owner |
|---|---|---|---|---|
| User management (search, suspend, delete users) | Implemented but not fully tested | Admin list/search/ban/unban/plan-change tested (`admin-rbac.spec.ts`, Phase 5–8: 401 unauthenticated, 403 non-admin). No user deletion endpoint; no client dashboard. | PRD.md | TBD |
| Content moderation queue | Partially implemented | Reports list/resolve tested (`admin-rbac.spec.ts`). No queue UI or workflow beyond resolve. | PRD.md, SECURITY.md | TBD |
| Abuse reports and handling | Implemented but not fully tested | Report endpoint (`POST /users/report`) + admin resolve tested (`users.service.spec.ts`, `admin-rbac.spec.ts`). No client intake flow. | SECURITY.md, PRD.md | TBD |
| AI usage and cost dashboard | Partially implemented | Admin totals endpoints tested (`GET /admin/ai/usage`, `GET /admin/stats`). No dashboard UI; costs are estimates from token counts, not billing data. | ARCHITECTURE.md, PRD.md | TBD |
| Subscription and revenue dashboard | Not implemented; Blocked by external credentials or infrastructure | No subscription/revenue view exists. Blocked on a payment provider (no billing data exists to display). | PRD.md | TBD |
| System health and incident view | Partially implemented | `GET /admin/health` (live `SELECT 1` / `PING`) and the `/health` live/ready split exist and are tested (`security.spec.ts`, `metrics.spec.ts`). No incident view. | ARCHITECTURE.md | TBD |
| Feature flags / remote config | Not implemented | No feature-flag system exists. | ARCHITECTURE.md | TBD |
| Audit log viewer | Partially implemented | `GET /admin/audit-log` tested (`admin-rbac.spec.ts`); merges admin-action + agent-runtime + security entries. In-memory only — not a durable compliance record. | SECURITY.md | TBD |
| Admin roles and access control (RBAC for admins) | Implemented but not fully tested | `JwtAuthGuard` + `RolesGuard` (admin/moderator) tested: 401 unauthenticated, 403 non-admin (`admin-rbac.spec.ts`, Phase 5–8). | SECURITY.md, ARCHITECTURE.md | TBD |

**Section count:** 9 rows — 3 Implemented but not fully tested, 4 Partially implemented, 1 Not implemented, 1 Not implemented + Blocked.

---

## §19 — Security (E2EE, 2FA, audit, abuse)

| Feature | Status | Evidence / Notes | Doc reference | Owner |
|---|---|---|---|---|
| E2EE for 1:1 messages (Signal Protocol / libsignal) | Not implemented | No E2EE implementation exists — messages are NOT end-to-end encrypted. Server stores/distributes only public key bundles (`src/e2ee/`, `e2ee.spec.ts` 10 tests); libsignal verified standalone (`scripts/verify-libsignal.mjs`) but NOT imported by the Nest app (ESM/CommonJS incompatibility, `src/e2ee/E2EE_DESIGN.md`). Design is specified in SECURITY.md. | SECURITY.md, ARCHITECTURE.md | TBD |
| E2EE for groups | Not implemented | No group E2EE implementation exists; Sender Keys are not implemented. | SECURITY.md | TBD |
| E2EE for media and files | Not implemented | No media E2EE implementation exists. Depends on §7, which is not implemented. | SECURITY.md | TBD |
| Key management and device key verification (safety numbers) | Partially implemented | Server stores/distributes public key bundles with one-time-prekey consume-once semantics (`e2ee.spec.ts`, 10 tests); validation is shape-only (33-byte `0x05`-prefixed keys, 64-byte signatures). No safety-number verification, no key backup, no client. | SECURITY.md | TBD |
| Brute-force and rate-limit protections (login, OTP, API) | Implemented but not fully tested | Global 600/min/IP, auth 30/min per IP+account, AI 60/min per user guards tested incl. 429 + `Retry-After` (`security.spec.ts`, 9 tests, Phase 9–10); TOTP 5-failure 15-min lockout. In-memory per-process — not consistent across instances; no Redis backing. | SECURITY.md, ARCHITECTURE.md | TBD |
| Audit logging (security events) | Partially implemented | Security audit service records auth failures as metadata-only entries (never a password/code), merged into `GET /admin/audit-log` (`security.spec.ts`). In-memory only. | SECURITY.md | TBD |
| Abuse detection and spam controls | Not implemented | No abuse detection exists. | SECURITY.md, PRD.md | TBD |
| Reporting and blocking users | Implemented but not fully tested | Block/report endpoints tested (`users.service.spec.ts`, Phase 1). | PRD.md, SECURITY.md | TBD |
| Data retention and deletion controls | Not implemented | No retention or deletion controls exist. | SECURITY.md, PRD.md | TBD |
| External security audit of the E2EE implementation | Not implemented; Blocked by external credentials or infrastructure | No audit has taken place — there is no implementation to audit. Blocked on engaging an external audit firm. An audit cannot pass before the E2EE implementation exists. | SECURITY.md, TESTING_STRATEGY.md | TBD |

**Section count:** 10 rows — 2 Implemented but not fully tested, 2 Partially implemented, 5 Not implemented, 1 Not implemented + Blocked.

---

## §20 — i18n / RTL / accessibility

| Feature | Status | Evidence / Notes | Doc reference | Owner |
|---|---|---|---|---|
| English UI | Not implemented | No shipped UI exists in any language. The mobile scaffold has EN/AR ARB files (62 keys each, identical key sets) but the app is uncompiled — nothing verified (`mobile/BUILD_STATUS.md`). | PRD.md | TBD |
| Arabic UI (RTL) | Not implemented | No Arabic UI exists. Same uncompiled ARB caveat as the English UI row. | PRD.md | TBD |
| RTL layout across chat, calls, and settings | Not implemented | No RTL layout exists. Depends on the Flutter client, which is not implemented. | PRD.md, ARCHITECTURE.md | TBD |
| Additional languages (per PRD) | Not implemented | No additional-language support exists. Language scope is defined in PRD, not built. | PRD.md | TBD |
| Date / time / number localisation | Not implemented | No localisation of dates, times, or numbers exists. | PRD.md | TBD |
| Accessibility — screen reader, contrast, font scaling | Not implemented | No accessibility implementation exists. Requirements are specified in PRD, not built. | PRD.md, TESTING_STRATEGY.md | TBD |
| Accessibility — voice control / keyboard navigation (web) | Not implemented | No voice-control or keyboard-navigation support exists. | PRD.md | TBD |

**Section count:** 7 rows — 7 Not implemented.

---

## §21 — Observability

| Feature | Status | Evidence / Notes | Doc reference | Owner |
|---|---|---|---|---|
| Structured logging | Partially implemented | `StructuredLogger` is wired as the app logger (`main.ts`); `LoggingInterceptor` counts requests/errors (`metrics.spec.ts`). No log aggregation or retention. | ARCHITECTURE.md | TBD |
| Error tracking (crash reporting) | Not implemented; Blocked by external credentials or infrastructure | No error tracking exists. Blocked on an error-tracking service account and credentials (provider not yet selected). | ARCHITECTURE.md | TBD |
| Metrics and dashboards (latency, error rate, Socket.IO) | Partially implemented | `MetricsService` in-process counters + `GET /admin/metrics` (admin-only) tested (`metrics.spec.ts`, 4 tests, Phase 9–10). No Prometheus exposition, no persistence, no dashboard. | ARCHITECTURE.md | TBD |
| Distributed tracing | Not implemented | No tracing exists. | ARCHITECTURE.md | TBD |
| Alerting (uptime, error budget) | Not implemented | No alerting exists. | ARCHITECTURE.md | TBD |
| AI provider usage / cost monitoring | Partially implemented | `UsageService` totals + metrics count AI calls (`metrics.spec.ts`); admin usage totals exist (see §18). No alerts or cost dashboards; costs are token-count estimates, not billing data. | ARCHITECTURE.md | TBD |
| Audit of observability data retention | Not implemented | No retention policy is enforced for observability data, because no observability data exists. | SECURITY.md, ARCHITECTURE.md | TBD |

**Section count:** 7 rows — 3 Partially implemented, 3 Not implemented, 1 Not implemented + Blocked.

---

## §22 — Deployment / DevOps

| Feature | Status | Evidence / Notes | Doc reference | Owner |
|---|---|---|---|---|
| Backend deployment (NestJS 11), containerised | Partially implemented | `Dockerfile` + `docker-compose.yml` are written and `npm run build` succeeds (Phase 9–10), but the compose stack was never run (no Docker on this VM) and there is no deployment or running environment. | ARCHITECTURE.md | TBD |
| PostgreSQL 16 provisioning and migrations | Partially implemented | `migrations/001_init.sql` + `npm run migrate` are implemented; migrate exits 1 with a clear error when `DATABASE_URL` is unset or unreachable (verified, Phase 3–4). It was never applied to a live Postgres, and the Pg repositories are untested live (integration suites skip). No provisioned database exists. | DATABASE_SCHEMA.md, ARCHITECTURE.md | TBD |
| Redis 7.4 provisioning | Partially implemented | Redis client + presence/queue stores are implemented with fail-fast config (`redis-client.ts`, `presence-store.ts`, `offline-queue-store.ts`); never connected to a live Redis (integration suite skips). No provisioned Redis exists. | ARCHITECTURE.md | TBD |
| S3-compatible object storage provisioning | Not implemented; Blocked by external credentials or infrastructure | No object storage is provisioned. Blocked on an S3-compatible storage account and credentials. | ARCHITECTURE.md | TBD |
| LiveKit deployment | Not implemented; Blocked by external credentials or infrastructure | No LiveKit deployment exists. Blocked on LiveKit hosting and credentials. | ARCHITECTURE.md | TBD |
| CI/CD pipeline (build, test, deploy) | Partially implemented | CI workflow exists (`.github/workflows/ci.yml`): Node 22, `npm ci`, `npm test`, `npm run build` for the backend; the Flutter job is explicitly skipped (no SDK in the environment). No CI run has been evidenced on this VM, and there is no deploy step. | ARCHITECTURE.md, TESTING_STRATEGY.md | TBD |
| Environment management (dev / staging / prod) and secrets management | Partially implemented | `.env.example` with no real values; configuration from env; no secrets are in the repo. No secrets manager or KMS; no staging/prod environments. | ARCHITECTURE.md, SECURITY.md | TBD |
| Domain, TLS, and CDN setup | Not implemented; Blocked by external credentials or infrastructure | No domain, TLS certificate, or CDN is set up. Blocked on domain registration and TLS/CDN provisioning. | ARCHITECTURE.md | TBD |
| App store release — iOS | Not implemented; Blocked by external credentials or infrastructure | No iOS release exists. Blocked on an Apple Developer account. No APK exists: a separate agent is still running trying to install Flutter and build an APK — outcome pending; `mobile/BUILD_STATUS.md` (2026-12-01) records Flutter NOT installed and the scaffold NOT compiled and says nothing about that attempt. | ARCHITECTURE.md, ROADMAP.md | TBD |
| App store release — Android (Google Play) | Not implemented; Blocked by external credentials or infrastructure | No Android release exists. Blocked on a Google Play developer account. No APK exists: a separate agent is still running trying to install Flutter and build an APK — outcome pending; `mobile/BUILD_STATUS.md` (2026-12-01) records Flutter NOT installed and the scaffold NOT compiled and says nothing about that attempt. | ARCHITECTURE.md, ROADMAP.md | TBD |

**Section count:** 10 rows — 5 Partially implemented, 5 Not implemented + Blocked.

---

## §23 — Summary counts by status

Counts below were counted from the rows actually written in §§1–22 of this file (v0.2, 2026-12-01 — Phase 2–10 update). If any row changes, these counts must be recounted.

| Status | Rows | What it covers in v0.2 |
|---|---|---|
| Implemented and tested | 9 | The 9 Phase 1 documentation deliverables in §1 only — in the document sense defined in the Honesty statement (document exists and was reviewed). No runtime feature. |
| Implemented but not fully tested | 26 | Runtime rows whose whole feature is implemented in the backend and demonstrated with passing unit/integration tests (evidence cited per row), but not verified end to end, against live infrastructure, or with a client. Latest run: `npm test` 25 suites passed, 2 skipped, 138 tests passed, 6 skipped (Phase 9–10). |
| Partially implemented | 52 | Runtime rows where a named, tested part exists and the missing part is stated in the row note (per §25). Includes rows whose working part is tested but whose live path is blocked (e.g. calls state machine without LiveKit media; AI adapters without provider keys) — the blocker is named in the note. |
| Not implemented | 64 | Runtime rows with no implemented part. |
| Not implemented; Blocked by external credentials or infrastructure | 28 | Runtime rows that are both not implemented **and** blocked on an external credential or infrastructure (dual status — see Legend). Down from 45 in v0.1: 17 blocked rows moved to Partially implemented in the Phase 2–10 update (their blockers are still named in their notes). |
| **Total rows** | **179** | **9 documentation + 170 runtime rows** |

Breakdown of the 45 blocked rows by blocker (a row appears once here, under its primary blocker; some rows have more than one blocker, noted in their Evidence / Notes):

| Blocker | Rows |
|---|---|
| AI provider API keys (OpenAI / Anthropic / Google Gemini / self-hosted endpoint) | 4 (§12: 4 — long-term memory, RAG, multimodal image, multimodal voice). The other 9 rows blocked on AI keys in v0.1 (§11: 5; §12: 3; §13: 1) are now Partially implemented or Implemented but not fully tested, with the key blocker still named in their notes. |
| LiveKit deployment / credentials | 4 (§6: 3 — screen sharing, call recording, noise suppression; §22: 1 — LiveKit deployment). The 4 call rows blocked on LiveKit in v0.1 are now Partially implemented (state machine tested, join returns 503); call recording is counted here and also needs S3. |
| S3-compatible storage | 3 (§7: 1 — media E2EE; §13 agent file access: 1; §22: 1). The 4 media send rows blocked on S3 in v0.1 are now Partially implemented (validation + presign + complete tested, no live upload verified). |
| FCM / APNs credentials | 2 (§6 incoming-call push: 1; §9 mobile push: 1) |
| Payment provider account | 4 (§17: 3; §18 subscription dashboard: 1) |
| Apple Developer account | 2 (§2 social sign-in: 1; §22 iOS release: 1 — §6 incoming-call push also needs Apple/APNs and is counted under FCM / APNs) |
| Google Play developer account | 1 (§22 Android release) |
| SMS provider | 1 (§2 SMS 2FA) |
| Email delivery provider | 1 (§9 email notifications) |
| Search provider (agent web search) | 1 (§13 agent web search) |
| External integrations / sandbox infrastructure | 2 (§13 calendar integrations: 1; code-execution sandbox: 1) |
| External security audit firm | 1 (§19 E2EE audit) |
| Error-tracking service | 1 (§21 error tracking) |
| Domain / TLS / CDN | 1 (§22 domain, TLS, CDN) |

Note: each blocked row is assigned once in the table above, under its primary blocker, so the rows in this breakdown sum to 28 — the same 28 blocked rows as in the summary table. In v0.1 this breakdown summed to 45; 17 rows moved out of the blocked set in the Phase 2–10 update (see the AI keys, LiveKit, and S3 rows above). A row with a second blocker names it in its Evidence / Notes column (for example, call recording needs both LiveKit and S3; incoming-call push needs both FCM/APNs and an Apple Developer account).

## §24 — Blockers: external credentials / infrastructure needed

Nothing in this section is provisioned. Each item below names what is needed, which rows it unblocks (removes the **Blocked** label from — the rows remain **Not implemented** until §25 evidence exists), and what "provisioned" means.

| # | Blocker | Needed | Rows it unblocks | Provisioned means |
|---|---|---|---|---|
| B1 | AI provider keys — OpenAI | OpenAI API key, stored in secrets management, with billing enabled and a spend limit set | §11 OpenAI adapter; §12 AI chat rows; §13 prebuilt agents; §11 key management / cost tracking | Key issued, stored securely, and a test call succeeds from a non-production environment. Key value is never written in this file or any doc. |
| B2 | AI provider keys — Anthropic Claude | Anthropic API key, stored in secrets management, with billing enabled and a spend limit set | §11 Anthropic adapter; §12 AI chat rows; §13 prebuilt agents | As B1, for Anthropic. |
| B3 | AI provider keys — Google Gemini | Google AI API key, stored in secrets management, with billing enabled and a spend limit set | §11 Gemini adapter; §12 AI chat rows; §13 prebuilt agents | As B1, for Google. |
| B4 | OpenAI-compatible self-hosted endpoint | A provisioned self-hosted inference endpoint (URL, credentials, model list) | §11 self-hosted adapter | Endpoint reachable from the backend environment and a test call succeeds. |
| B5 | Apple Developer account | Apple Developer Program membership, App ID, certificates, and APNs key | §2 social sign-in (Apple); §6 incoming-call push; §22 iOS release | Membership active and credentials stored in secrets management. |
| B6 | Google Play developer account | Google Play developer account | §22 Android release | Account active. |
| B7 | FCM / APNs credentials | Firebase project with FCM server credentials; APNs key/certificate (see B5) | §9 mobile push; §6 incoming-call push | Test push delivers to a registered device. |
| B8 | S3-compatible object storage | S3-compatible bucket(s), access credentials, and lifecycle/retention policy | §7 media rows; §22 storage provisioning; §6 call recording; §13 agent file access | Bucket provisioned and a test upload/download succeeds with the intended access policy. |
| B9 | LiveKit deployment | LiveKit server/cloud deployment, API key and secret | §6 all call rows; §22 LiveKit deployment | LiveKit reachable and a test room/call connects. |
| B10 | Payment provider | Payment provider account (provider not yet selected — selecting it is itself outstanding work), API keys, webhook endpoint, tax configuration | §17 payment, invoicing, trials; §18 subscription dashboard | Provider selected, account active in test mode, and a test checkout completes end to end in a non-production environment. |
| B11 | Domain / TLS / CDN | Registered domain, DNS, TLS certificates, CDN configuration | §22 domain, TLS, CDN | Domain resolves and serves over valid TLS. |
| B12 | SMS provider | SMS/OTP provider account and credentials | §2 SMS 2FA; §2 phone OTP (noted as a dependency, not marked blocked — re-mark if OTP verification is attempted before this is provisioned) | Test OTP delivers to a real number. |
| B13 | Email delivery provider | Email delivery provider account, sending domain, SPF/DKIM | §9 email notifications; §2 password reset (dependency) | Test email delivers and passes authentication checks. |
| B14 | External security audit (E2EE) | Engaged external audit firm, scope agreed (Signal Protocol / libsignal implementation) | §19 E2EE audit | Audit firm engaged and scope signed. The audit itself cannot pass before the E2EE implementation exists. |
| B15 | Error-tracking service | Error-tracking service account and credentials (provider not yet selected) | §21 error tracking | Test error is captured and visible in the service. |
| B16 | Agent tool providers (search, integrations, sandbox) | Search provider credentials; credentials for each external integration; sandbox infrastructure for code execution | §13 agent tools (web search, calendar/integrations, code execution) | Each provider credential issued and a test call succeeds; sandbox runs untrusted code in isolation. |

**Not a blocker in v0.1:** PostgreSQL 16, Redis 7.4, NestJS 11, Flutter, and Socket.IO are listed in the shared baseline as the chosen stack, not as provisioned infrastructure. No database, cache, or backend environment is claimed to exist (§22 rows are all **Not implemented**).

## §25 — How a status changes: evidence required to move a row

A row moves only on evidence. Claims without evidence do not move a row. "It works on my machine", "the code is written", and "the document says it should" are not evidence.

| From → To | Evidence required (all of it) |
|---|---|
| Not implemented → Partially implemented | A named, reviewable part of the feature exists and is demonstrated; the Evidence / Notes column states exactly which part exists and which part does not. If the only existing part is a specification, the note must say "spec-only" and cite the exact document section. A partial runtime implementation requires a runnable demo of the working part plus the tests that cover it. |
| Partially implemented → Implemented but not fully tested | The whole feature is implemented and demonstrated end to end in a non-production environment, with the gaps in test coverage named in the row. A demo recording or a reviewer-witnessed demo, plus a link to the code and the test run, is required. |
| Implemented but not fully tested → Implemented and tested | The test plan in `TESTING_STRATEGY.md` for that feature has been executed and passed: unit and integration tests green, E2E happy path and main failure paths verified, and (for E2EE rows) the external security audit passed. The test report is linked in the row, with date, environment, and result. A single passing run is not enough if the strategy requires more. |
| Not implemented → Implemented but not fully tested | Not a normal move. A feature that has never been partially implemented does not jump to "implemented but not fully tested" without the §24 demonstration evidence above. Record the intermediate state. |
| Any status → Not implemented | Allowed at any time if the evidence turns out to be wrong, missing, or no longer reproducible. Record the reason, the date, and what was previously claimed, in the row. Moving a row backward is a correction, not a failure to report. |
| Blocked label removed (row stays Not implemented) | The credential or infrastructure in §24 is provisioned and the provisioning evidence in the §24 table is recorded (what was provisioned, where it is stored, date). Removing the blocked label does not move the row toward implemented. |
| Documentation row changes | A documentation row may only move away from **Implemented and tested** if the document is found to be missing, renamed without a redirect, or unreviewed. Correct the row, the file, or both — and recount §23 in the same change. |

**Evidence rules for every move:**

- **Tests:** name the test suite, the run, and the result. "Tests pass" without a run reference is not evidence.
- **Review:** name the reviewer and the date. A self-review of one's own implementation is not sufficient for **Implemented and tested** on security rows (§19) — those require the external audit in B14.
- **Demo:** a demo must be reproducible by someone other than the author, in an environment other than the author's machine, or it does not count.
- **E2EE rows (§19, and E2EE rows in §§3, 4, 5, 7):** no E2EE row may reach **Implemented and tested** without the external security audit (B14) passing for that scope. Internal tests alone are not enough.
- **AI rows (§§11–15):** no AI row may reach **Implemented and tested** without a live call against the real provider (or the real self-hosted endpoint) in a non-production environment, with cost and rate-limit behaviour observed — not a mocked provider.
- **Billing rows (§17):** no billing row may reach **Implemented and tested** without a test-mode transaction against the real payment provider, including a refund/void path where applicable.
- **Store rows (§22):** no store row may reach **Implemented and tested** without the app having passed the store's review in the relevant track (or, before submission, a documented successful submission package).

## Cross-references

- `PRD.md` — what BlablaX must do, for whom, and what success looks like. The primary specification reference for most rows in this matrix.
- `ARCHITECTURE.md` — how BlablaX is built: Flutter clients, NestJS 11, PostgreSQL 16, Redis 7.4, Socket.IO, S3, LiveKit, FCM/APNs, AI Gateway, E2EE. The primary reference for infrastructure, realtime, AI Gateway, and call rows.
- `ROADMAP.md` — when work is sequenced, what depends on what, and what is out of scope per phase. The reference for store-release rows and for any row whose delivery depends on another phase.
- `TESTING_STRATEGY.md` — how a row is proven: the test levels and acceptance criteria that §25 requires before any row may move to **Implemented and tested**.
- `API_SPEC.md` — the API contract referenced by messaging, AI Gateway, and admin rows (verified present in `docs/` at Phase 1 sign-off).
- `DATABASE_SCHEMA.md` — the data model referenced by messaging, search, sync, and billing rows (verified present in `docs/` at the final check).
- `DESIGN_SYSTEM.md` — one of the 9 Phase 1 deliverables (§1): brand, tokens, themes, components, RTL/accessibility.
- `SECURITY.md` — the security design referenced by every E2EE, auth, agent-permission, and audit row (verified present in `docs/` at Phase 1 sign-off).
- `FEATURE_MATRIX.md` — this file. The single place where the status of every feature is recorded. If another document disagrees with this matrix about whether a feature is implemented, this matrix governs until the disagreement is resolved with evidence under §25 — and the disagreement itself should be recorded in the affected row.

---

*End of FEATURE_MATRIX.md — v0.2, Phases 2–10 update, 2026-12-01. 179 rows: 9 documentation rows (document sense only), 26 Implemented but not fully tested, 52 Partially implemented, 64 Not implemented, 28 Not implemented; Blocked. No runtime row is Implemented and tested. Nothing in this file claims a runtime feature works end to end, against live infrastructure, or for real users.*
