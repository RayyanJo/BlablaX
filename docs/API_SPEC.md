# BlablaX — API Specification

| Field | Value |
|---|---|
| **Document** | `API_SPEC.md` |
| **Version** | **v0.1 — Phase 1** |
| **Date** | **2026-12-01** |
| **Status** | **Specification only — NOT live, NOT implemented, NOT tested** |
| **Product** | BlablaX — messaging + AI communication ecosystem |
| **Audience** | Backend engineers, frontend/mobile engineers, QA, security reviewers |

> **Honesty notice — read first.** This document is a design specification written in Phase 1 (documentation only). It describes the API BlablaX *intends* to expose. No endpoint in this document is claimed to exist, to be deployed, to have been tested, or to return the example responses shown. Every request/response example is illustrative: it shows the intended shape, not a recorded live response. Where a decision has not been made, this document says so explicitly in §16 Open Questions rather than inventing a value.
>
> The base URL below uses an example domain. It is a placeholder host, not a live service. Do not attempt to call it.

---

## Table of contents

1. [Scope and non-goals](#1-scope-and-non-goals)
2. [Stack baseline](#2-stack-baseline)
3. [Base URL, versioning and environments](#3-base-url-versioning-and-environments)
4. [Conventions](#4-conventions)
5. [Authentication and authorisation](#5-authentication-and-authorisation)
6. [Errors](#6-errors)
7. [Rate limiting](#7-rate-limiting)
8. [Auth endpoints](#8-auth-endpoints)
9. [Users, profile, contacts and blocks](#9-users-profile-contacts-and-blocks)
10. [Conversations](#10-conversations)
11. [Messages](#11-messages)
12. [Media](#12-media)
13. [Groups](#13-groups)
14. [Communities](#14-communities)
15. [Channels](#15-channels)
16. [Calls (LiveKit / WebRTC)](#16-calls-livekit--webrtc)
17. [Notifications](#17-notifications)
18. [AI Gateway](#18-ai-gateway)
19. [Agents](#19-agents)
20. [Workflows / automation](#20-workflows--automation)
21. [Subscriptions and billing](#21-subscriptions-and-billing)
22. [Admin](#22-admin)
23. [WebSocket API (Socket.IO)](#23-websocket-api-socketio)
24. [AI streaming (SSE)](#24-ai-streaming-sse)
25. [Webhooks — design outline only](#25-webhooks--design-outline-only)
26. [Security, validation and upload limits](#26-security-validation-and-upload-limits)
27. [OpenAPI note](#27-openapi-note)
28. [Open questions](#28-open-questions)
29. [Cross-references](#29-cross-references)
30. [Changelog](#30-changelog)

---

## 1. Scope and non-goals

### 1.1 In scope

This specification covers the intended public HTTP REST API (under `/v1`) and the intended Socket.IO WebSocket API for:

- Authentication, sessions, devices and 2FA.
- Users, profiles, contacts and blocks.
- 1:1, group, community and channel messaging.
- Message lifecycle: send, edit, delete, react, read receipts, search.
- Media upload (presigned S3-compatible flow), completion and thumbnails.
- Groups, communities and channels.
- Voice/video calls via LiveKit (signalling/token issuance only — media itself is WebRTC via LiveKit).
- Push-notification preferences and device registration (FCM + APNs).
- AI Gateway: model listing, chat completions (including SSE streaming), usage.
- AI Agents: CRUD, enable/disable, run, history.
- Workflows / automation.
- Subscriptions and billing metadata (plans, subscribe, usage, invoices). Payment processing is external; see §21.
- Admin: users, moderation/reports, providers/models, agents, feature flags, audit logs, health.

### 1.2 Non-goals

This specification does **not** define:

- The internal service-to-service API, database schema details (see `DATABASE_SCHEMA.md`), or deployment topology (see `ARCHITECTURE.md`).
- The Signal Protocol wire format, key-exchange messages, or ciphertext layout beyond the server-visible contract in §11.7. The server never sees E2EE plaintext or private keys (see §2.3).
- Any payment-provider API. Card data is never sent to, stored by, or returned from the BlablaX API.
- Any client SDK. Examples use raw HTTP / Socket.IO only.
- Final product decisions listed as open in §28.

### 1.3 How to read the endpoint tables

Each endpoint entry gives: method + path, auth/role requirement, an illustrative request body, an illustrative response (status + JSON), and notes. Field names, enum values and status codes are part of the specification; example UUIDs, timestamps, tokens and counts are illustrative only. A field marked **TBD** or listed in §28 is undecided and must not be treated as final.

---

## 2. Stack baseline

Use exactly this baseline. Do not invent a conflicting stack elsewhere in this specification.

| Layer | Technology |
|---|---|
| Backend framework | **NestJS 11** |
| Language | **TypeScript 5.9** |
| Runtime | **Node.js 22 LTS** |
| Primary database | **PostgreSQL 16** |
| Cache / realtime state | **Redis 7.4** |
| WebSockets | **Socket.IO 4.8** |
| Object storage | **S3-compatible storage** |
| Voice/video media | **WebRTC via LiveKit** |
| Push notifications | **FCM + APNs** |
| E2EE | **Signal Protocol via libsignal** |

### 2.1 Plans

Plans are: **Free / Plus / Pro / Business / Enterprise**. No prices are stated in this specification. Price, currency, trial length and regional availability are commercial decisions outside this document; no hardcoded price appears anywhere in it. Plan-gated behaviour is described only as "requires plan X or above" where the product decision is already recorded; where it is not, it is an open question (§28).

### 2.2 E2EE baseline

- End-to-end encrypted conversations use the Signal Protocol via libsignal.
- The server never sees E2EE plaintext content or private keys.
- The server stores and relays only what is required to deliver ciphertext: ciphertext blobs, key-exchange / pre-key material supplied by clients, message envelopes and metadata needed for delivery, ordering and receipts (see §11.7).
- Any endpoint that accepts a message body must distinguish E2EE conversations (ciphertext only) from non-E2EE / AI conversations (plaintext to the AI gateway only where the user has explicitly used an AI feature). The server must not log message content.

---

## 3. Base URL, versioning and environments

### 3.1 Base URL

```text
https://api.blablax.example/v1
```

- `api.blablax.example` is an **example domain only** — a placeholder host, **not a live service**. It is used so that paths in this document are complete and unambiguous. The real production, staging and development hosts are not defined in this specification (see §28, Q1).
- All REST paths in this document are relative to `/v1`, e.g. `POST /auth/login` means `POST https://api.blablax.example/v1/auth/login`.
- The WebSocket endpoint is defined in §23.1.

### 3.2 Versioning

- **URL versioning.** The major version is part of the path (`/v1`). A breaking change requires a new major version (`/v2`); it must not silently change `/v1` behaviour.
- **Minor / additive changes** (new optional fields, new endpoints, new enum values) may be added to `/v1` without a version bump, provided existing clients continue to work. Clients must ignore unknown JSON fields and unknown enum values.
- **Deprecation.** A deprecated endpoint or field is announced with a `Deprecation` response header and a `Sunset` date, and is recorded in the changelog (§30). No deprecation policy dates are set in v0.1.
- **This document's version** (`v0.1`) is the specification version, not an API version. The API major version is `v1`.

### 3.3 Environments

No environment URLs, credentials or deployment targets are defined in this specification. Environment-specific behaviour (for example, whether email verification is enforced in development) is an implementation/deployment decision and must be documented at implementation time, not assumed from this document.

---

## 4. Conventions

### 4.1 Transport and encoding

- All requests and responses are **JSON** (`Content-Type: application/json; charset=utf-8`), except:
  - media bytes uploaded directly to S3-compatible storage (see §12), and
  - AI chat-completion streaming, which is **Server-Sent Events (SSE)** (see §24).
- All timestamps are **ISO 8601 in UTC**, e.g. `2026-12-01T12:16:46.000Z`. Clients must parse, not string-compare, timestamps.
- All times returned by the API are server times. Clients must not trust device clocks for ordering; use the server-assigned `created_at` / `server_seq` (see §23.8).
- All text is UTF-8. Message text is Unicode; length limits count Unicode code points unless stated otherwise (see §26.3).

### 4.2 Identifiers

- All resource identifiers are **UUIDv7** strings, e.g. `019a1f2e-0000-7000-8000-000000000001`. UUIDv7 is time-ordered; do not rely on that ordering for business ordering — use explicit `created_at` / cursor fields.
- Example UUIDs in this document are illustrative and are not real resources.
- Client-generated identifiers (idempotency keys, client message IDs) are described in §4.5 and §11.1. They are not UUIDv7 unless stated.

### 4.3 Request headers

| Header | Required | Purpose |
|---|---|---|
| `Authorization: Bearer <access_token>` | For authenticated endpoints | JWT access token (15-minute lifetime; see §5). Omit on public endpoints. |
| `Content-Type: application/json` | For requests with a JSON body | — |
| `Accept: application/json` | Recommended | — |
| `Idempotency-Key: <key>` | Recommended for `POST` creates (see §4.5) | Safe retry of a create. |
| `X-Device-Id: <uuid>` | Recommended | Binds the request to a device session (see §5.4). |
| `X-Client-Version: <string>` | Recommended | Client name/version for debugging and compatibility checks. |

Unknown headers are ignored.

### 4.4 Pagination — cursor-based

All list endpoints use **cursor pagination**. Offset pagination (`?page=` / `?offset=`) is not supported.

**Request parameters**

| Parameter | Type | Default | Rules |
|---|---|---|---|
| `cursor` | string, opaque | — | Cursor returned as `next_cursor` by a previous response. Do not construct or parse it. |
| `limit` | integer | `50` | Minimum `1`, maximum `100`. Values outside the range are clamped or rejected with `VALIDATION_ERROR` (see §6); the exact behaviour is an open question (§28, Q9). |

**Response shape**

```json
{
  "data": [ "...items..." ],
  "pagination": {
    "next_cursor": "eyJjcmVhdGVkX2F0IjoiMjAyNi0xMi0wMVQxMjoxNjowMFoiLCJpZCI6IjAxOWExZjJlLTAwMDAtNzAwMC04MDAwLTAwMDAwMDAwMDAwMSJ9",
    "has_more": true
  }
}
```

- `next_cursor` is `null` and `has_more` is `false` on the last page.
- A cursor is opaque and may expire; if it does, the API returns `VALIDATION_ERROR` and the client restarts from the first page.
- List ordering is defined per endpoint (usually newest-first or oldest-first) and is stated in that endpoint's notes. Do not assume a global default.
- `data` is always an array, even when empty.

### 4.5 Idempotency

- For `POST` endpoints that create a resource (notably `POST /conversations/{id}/messages`, `POST /auth/register`, payment-related creates), clients should send an `Idempotency-Key` header: a client-generated opaque string, unique per logical operation, recommended to be a UUIDv4, retained by the client across retries of the same operation.
- Replaying the same key with the same body returns the original response (same status and body) without creating a duplicate.
- Replaying the same key with a *different* body returns `409 CONFLICT` with code `IDEMPOTENCY_KEY_REUSED` (see §6).
- Retention window for idempotency keys and whether `GET`/`DELETE` honour them are open questions (§28, Q9).
- Idempotency does not replace the client message ID for messages (see §11.1): both may be used together.

### 4.6 Response envelope

**Success** — the body is the resource, a list envelope (§4.4), or a named object. There is no generic `success: true` wrapper in v0.1. Error responses always use the error envelope in §6.1.

**Empty responses** — `204 No Content` returns no body.

### 4.7 Nulls, optional fields and enums

- A field absent from a response was not set / is not applicable; a field present with value `null` was explicitly cleared or is unknown. Clients must handle both.
- Enum values are lowercase `snake_case` strings unless stated otherwise. Unknown enum values received from the server must be handled gracefully (treat as unknown, do not crash).
- Boolean fields default to `false` unless stated.

### 4.8 Language and localisation

- Error `message` strings are human-readable English in v0.1. Localised messages are not specified. Clients must key behaviour off `code`, never off `message` text.
- User-visible content (display names, bios) is stored as supplied by the user.

---

## 5. Authentication and authorisation

### 5.1 Token model

| Token | Lifetime | Purpose | Storage expectation |
|---|---|---|---|
| **Access token** | **15 minutes** | Bearer JWT authorising API calls. Sent as `Authorization: Bearer <token>`. | In memory on the client; never in `localStorage` for web clients where a safer store exists (implementation guidance; see `SECURITY.md`). |
| **Refresh token** | Rotating; exact lifetime TBD (§28, Q2) | Exchanged for a new access token (and a new refresh token) at `POST /auth/refresh`. | Device-bound, stored securely by the client; a refresh token is single-use — rotation invalidates the previous one. |
| **TOTP / 2FA** | Step-up only | Second factor at login and for sensitive actions where noted. | Authenticator app (TOTP). Recovery codes are an open question (§28, Q2). |

- Access tokens are JWTs. Claims, signing algorithm and key rotation are defined in `SECURITY.md` and at implementation time; this specification does not fix them beyond the 15-minute lifetime.
- **Device-bound sessions.** A session is bound to a device (`device_id`). A refresh token issued for one device must not be usable from another device. See §5.4 and §8.7.
- **Token revocation.** Logout (§8.4) and password change revoke refresh tokens for the affected session(s). Whether logout revokes all sessions or only the current one is controlled by the request body (see §8.4).

### 5.2 Authorisation model

- **Authentication** (who you are) is the Bearer access token.
- **Authorisation** (what you may do) is role- and membership-based:
  - **Roles (global):** `user`, `moderator`, `admin`, `super_admin`. Every account is at least `user`.
  - **Conversation / group / community / channel roles:** `owner`, `admin`, `moderator`, `member` — scoped to that resource, not global. A global `admin` is not automatically an owner of a private group.
  - **Scopes:** v0.1 does not define OAuth-style scopes. Endpoints state the required role or membership. Whether fine-grained scopes are added later is an open question (§28, Q8).
- An endpoint's `Auth` column states the minimum requirement. `Authenticated` means any valid access token. `Owner` / `Admin (resource)` means the caller holds that role *in that resource*.
- Admin endpoints (§22) require global `admin` or `super_admin` as stated per endpoint. `super_admin` is required only where explicitly stated.

### 5.3 Two-factor authentication (TOTP) — step-up

- 2FA is **TOTP** (authenticator app). SMS 2FA is not specified.
- When 2FA is enabled on an account, login (§8.2) returns a step-up challenge instead of tokens; the client completes it at `POST /auth/2fa/verify` (§8.5).
- Sensitive actions may additionally require a fresh 2FA step-up where noted on the endpoint (currently: account deletion §8.9, and admin actions where stated). The exact list of step-up-gated actions is an open question (§28, Q2).
- 2FA setup is `POST /auth/2fa/setup` (§8.5). The server returns a TOTP secret / QR provisioning URI **once**; it must be shown to the user and never logged or returned again.

### 5.4 Devices and sessions

- Each login from a new device creates a device record and a session. A device is identified by a client-supplied `device_id` (UUIDv7 or UUIDv4 — client-generated, stable per device install) plus metadata (platform, model, app version).
- `GET /auth/sessions` lists the caller's sessions; `DELETE /auth/sessions/{session_id}` revokes one; `DELETE /auth/sessions` (or logout-all) revokes all others (see §8.7).
- Push-device registration (`POST /notifications/devices`) is separate from auth sessions but should reference the same `device_id` where possible.

### 5.5 Password rules (specification-level)

- Minimum password length and complexity are validation rules, not security guarantees; the concrete policy is in §26.3 and `SECURITY.md`. Passwords are never returned by the API, never logged, and are stored only as a salted hash server-side (hashing algorithm is an implementation decision in `SECURITY.md`).
- Password reset is via an emailed token/link; the API never returns a reset token in a response body (see §8.8).

---

## 6. Errors

### 6.1 Standard error format

Every error response uses this envelope, with the appropriate HTTP status:

```json
{
  "error": {
    "code": "VALIDATION_ERROR",
    "message": "display_name must be between 1 and 64 characters.",
    "details": [
      { "field": "display_name", "issue": "must be between 1 and 64 characters" }
    ],
    "request_id": "019a1f2e-0000-7000-8000-000000000002",
    "timestamp": "2026-12-01T12:16:46.000Z"
  }
}
```

| Field | Type | Notes |
|---|---|---|
| `error.code` | string | Stable machine-readable code from the catalogue (§6.3). Clients key behaviour off this. |
| `error.message` | string | Human-readable English; may change; never key behaviour off it. |
| `error.details` | array of `{field, issue}` or `null` | Field-level detail for validation errors; `null` or omitted otherwise. |
| `error.request_id` | string | Correlates the error with server logs. Include it in bug reports. |
| `error.timestamp` | string (ISO 8601) | Server time the error was produced. |

### 6.2 HTTP status mapping

| HTTP status | Meaning | When used |
|---|---|---|
| `200 OK` | Success | Reads, updates, non-creating actions. |
| `201 Created` | Success | A new resource was created; body is the resource. |
| `204 No Content` | Success, no body | Deletes and actions with no return value. |
| `400 Bad Request` | Client error | Malformed JSON, invalid field values (`VALIDATION_ERROR`). |
| `401 Unauthorized` | Client error | Missing, expired or invalid access token (`UNAUTHORIZED`, `TOKEN_EXPIRED`). |
| `403 Forbidden` | Client error | Authenticated but not permitted (`FORBIDDEN`, `NOT_A_MEMBER`, `PLAN_REQUIRED`, `E2EE_REQUIRED`). |
| `404 Not Found` | Client error | Resource does not exist or the caller may not know it exists (`NOT_FOUND`). |
| `409 Conflict` | Client error | State conflict: duplicate, idempotency reuse, version conflict (`CONFLICT`, `ALREADY_EXISTS`, `IDEMPOTENCY_KEY_REUSED`). |
| `413 Payload Too Large` | Client error | Body or upload exceeds the limit (§26.4). |
| `422 Unprocessable Entity` | Client error | Semantically invalid request that passed syntax validation (reserved for provider/AI errors where noted). |
| `429 Too Many Requests` | Client error | Rate limit exceeded (see §7). |
| `500 Internal Server Error` | Server error | Unexpected server failure (`INTERNAL_ERROR`). No internal detail is leaked. |
| `502 Bad Gateway` | Server error | Upstream provider (AI / push / LiveKit / billing) failure surfaced as `UPSTREAM_ERROR`. |
| `503 Service Unavailable` | Server error | Service temporarily unavailable / degraded (`SERVICE_UNAVAILABLE`). |

**Security note on 404 vs 403.** For a resource the caller is not a member of, the API may return `404 NOT_FOUND` rather than `403 FORBIDDEN` so that membership is not leaked. Which endpoints do this is stated in their notes; clients must treat both as "not accessible".

### 6.3 Error catalogue

| `code` | HTTP | Meaning |
|---|---|---|
| `VALIDATION_ERROR` | 400 | One or more fields failed validation. See `details`. |
| `UNAUTHORIZED` | 401 | Missing or invalid access token. |
| `TOKEN_EXPIRED` | 401 | Access token has expired; use the refresh flow. |
| `INVALID_CREDENTIALS` | 401 | Email/username + password did not match (login). |
| `TWO_FACTOR_REQUIRED` | 401 | Login requires a TOTP step-up; no tokens issued yet. |
| `TWO_FACTOR_INVALID` | 401 | TOTP code invalid or expired. |
| `REFRESH_TOKEN_INVALID` | 401 | Refresh token invalid, expired, already rotated, or bound to another device. |
| `FORBIDDEN` | 403 | Authenticated but the caller lacks the required role/permission. |
| `NOT_A_MEMBER` | 403 | Caller is not a member of the conversation/group/community/channel. |
| `PLAN_REQUIRED` | 403 | The requested feature requires a higher plan. |
| `E2EE_REQUIRED` | 403 | The conversation requires E2EE; a plaintext body was supplied. |
| `NOT_FOUND` | 404 | Resource not found (or not visible to the caller). |
| `ALREADY_EXISTS` | 409 | A resource with the same unique key already exists. |
| `CONFLICT` | 409 | State conflict (e.g. edit of a deleted message, already a member). |
| `IDEMPOTENCY_KEY_REUSED` | 409 | `Idempotency-Key` reused with a different body. |
| `VERSION_CONFLICT` | 409 | Optimistic-concurrency conflict (where a version/`etag` is used). |
| `PAYLOAD_TOO_LARGE` | 413 | Request body or upload exceeds the limit. |
| `RATE_LIMITED` | 429 | Rate limit exceeded; see `Retry-After`. |
| `UPSTREAM_ERROR` | 502 | An upstream provider failed; retry may succeed. |
| `SERVICE_UNAVAILABLE` | 503 | Service temporarily unavailable. |
| `INTERNAL_ERROR` | 500 | Unexpected server error. |

New codes may be added additively; clients must handle unknown codes by falling back to the HTTP status.

---

## 7. Rate limiting

- Rate limits apply per account and/or per IP, per endpoint group. Exact limits (requests per minute per group) are **not fixed in v0.1** — they are deployment configuration and an open question (§28, Q9). Clients must not assume a specific number.
- When a limit is exceeded the API returns `429 Too Many Requests` with code `RATE_LIMITED` and the headers below. Clients must back off and must not retry in a tight loop.

**Rate-limit headers (on all responses where applicable; always on 429)**

| Header | Example | Meaning |
|---|---|---|
| `X-RateLimit-Limit` | `100` | Requests allowed in the current window. |
| `X-RateLimit-Remaining` | `42` | Requests remaining in the current window. |
| `X-RateLimit-Reset` | `1733060206` | Unix epoch seconds when the window resets. |
| `Retry-After` | `30` | Seconds to wait before retrying (on 429). |

- Auth endpoints (login, refresh, password reset) have stricter limits than general endpoints, to limit credential-stuffing and enumeration. The exact values are TBD.
- WebSocket connections and AI streaming have their own limits (see §23.9 and §24.5); exceeding them may close the stream/connection with an error event rather than an HTTP 429.

---

## 8. Auth endpoints

Base path: `/auth`. All endpoints in this section are under `/v1/auth`.

### 8.1 Register — `POST /auth/register`

| | |
|---|---|
| **Auth** | Public (no token). Rate-limited strictly. |
| **Idempotency** | `Idempotency-Key` recommended. |

**Request**

```json
{
  "email": "ibrahim@example.com",
  "username": "ibrahim",
  "password": "correct horse battery staple — see §26.3 for the real policy",
  "display_name": "Ibrahim",
  "device_id": "019a1f2e-0000-7000-8000-000000000003",
  "device_name": "Ibrahim's iPhone",
  "platform": "ios"
}
```

| Field | Required | Notes |
|---|---|---|
| `email` | Yes | Valid email address; uniqueness is case-insensitive. |
| `username` | Yes | Unique handle; format rules in §26.3. |
| `password` | Yes | See §26.3. Never logged or returned. |
| `display_name` | No | Defaults to `username` if omitted. 1–64 characters. |
| `device_id` | Yes | Client-generated stable device identifier. |
| `device_name`, `platform` | No | `platform` enum: `ios`, `android`, `web`, `desktop`, `other`. |

**Response — `201 Created`**

```json
{
  "user": {
    "id": "019a1f2e-0000-7000-8000-000000000001",
    "username": "ibrahim",
    "display_name": "Ibrahim",
    "email": "ibrahim@example.com",
    "avatar_url": null,
    "plan": "free",
    "created_at": "2026-12-01T12:16:46.000Z"
  },
  "access_token": "eyJhbGciOi... (illustrative)",
  "refresh_token": "019a1f2e-... (illustrative; opaque)",
  "expires_in": 900,
  "requires_email_verification": true
}
```

**Notes**

- `expires_in` is seconds until the access token expires (900 = 15 minutes).
- Whether registration immediately issues tokens or requires email verification first is **TBD** (§28, Q2). The example shows tokens issued with `requires_email_verification: true`; the final flow may instead return `202 Accepted` with no tokens until verification. Do not build a client that assumes either.
- Duplicate email/username returns `409 ALREADY_EXISTS`. To limit account enumeration, the exact duplicate field may be withheld; see §26.2.
- A welcome / verification email is sent out-of-band; its delivery is not part of this API.

### 8.2 Login — `POST /auth/login`

| | |
|---|---|
| **Auth** | Public. Rate-limited strictly. |

**Request**

```json
{
  "identifier": "ibrahim@example.com",
  "password": "correct horse battery staple",
  "device_id": "019a1f2e-0000-7000-8000-000000000003",
  "device_name": "Ibrahim's iPhone",
  "platform": "ios"
}
```

- `identifier` is an email address or username.

**Response — `200 OK` (no 2FA)**

```json
{
  "user": { "id": "019a1f2e-0000-7000-8000-000000000001", "username": "ibrahim", "display_name": "Ibrahim", "plan": "free" },
  "access_token": "eyJhbGciOi... (illustrative)",
  "refresh_token": "019a1f2e-... (illustrative; opaque)",
  "expires_in": 900,
  "two_factor_required": false
}
```

**Response — `401` (2FA step-up required)**

```json
{
  "error": {
    "code": "TWO_FACTOR_REQUIRED",
    "message": "Two-factor authentication is required for this account.",
    "details": null,
    "request_id": "019a1f2e-0000-7000-8000-000000000002",
    "timestamp": "2026-12-01T12:16:46.000Z"
  }
}
```

**Notes**

- On 2FA accounts the response is `401 TWO_FACTOR_REQUIRED` and **no tokens are issued**. The client then calls `POST /auth/2fa/verify` (§8.5). How the pending login is correlated to the verify call (short-lived challenge token vs. re-supplying credentials) is **TBD** (§28, Q2) — the verify endpoint below shows one intended shape and must not be treated as final on this point.
- Wrong credentials return `401 INVALID_CREDENTIALS`. The response must not reveal whether the identifier or the password was wrong.
- Successful login creates a device-bound session (§5.4).

### 8.3 Refresh — `POST /auth/refresh`

| | |
|---|---|
| **Auth** | Public, but requires a valid (unrotated) refresh token in the body. |

**Request**

```json
{
  "refresh_token": "019a1f2e-... (opaque)",
  "device_id": "019a1f2e-0000-7000-8000-000000000003"
}
```

**Response — `200 OK`**

```json
{
  "access_token": "eyJhbGciOi... (illustrative; new)",
  "refresh_token": "019a1f2e-... (illustrative; new, rotated)",
  "expires_in": 900
}
```

**Notes**

- Refresh tokens rotate: each successful refresh invalidates the previous refresh token and issues a new one. Reuse of an already-rotated token returns `401 REFRESH_TOKEN_INVALID` and, as a security measure, may revoke the whole token family — the exact reuse-detection behaviour is defined in `SECURITY.md` and is TBD in this specification (§28, Q2).
- A refresh token presented from a different `device_id` than the one it was bound to returns `401 REFRESH_TOKEN_INVALID`.
- Clients should refresh proactively before the 15-minute access token expires; on `401 TOKEN_EXPIRED` they should refresh once and retry the original request.

### 8.4 Logout — `POST /auth/logout`

| | |
|---|---|
| **Auth** | Authenticated. |

**Request**

```json
{
  "refresh_token": "019a1f2e-... (opaque)",
  "logout_all_devices": false
}
```

**Response — `204 No Content`**

**Notes**

- Revokes the supplied refresh token (and the current session). If `logout_all_devices` is `true`, revokes all refresh tokens / sessions for the account.
- The access token itself is short-lived (15 minutes) and is not individually revocable in v0.1; revocation is by refresh-token/session. Whether a server-side access-token denylist is added is an open question (§28, Q2).

### 8.5 Two-factor authentication — setup / verify / disable

#### 8.5.1 Setup — `POST /auth/2fa/setup`

| | |
|---|---|
| **Auth** | Authenticated. |

**Request** — empty body `{}`.

**Response — `200 OK`**

```json
{
  "secret": "JBSWY3DPEHPK3PXP (illustrative; shown once only)",
  "otpauth_url": "otpauth://totp/BlablaX:ibrahim@example.com?secret=JBSWY3DPEHPK3PXP&issuer=BlablaX (illustrative)",
  "qr_code_data_url": null
}
```

**Notes**

- The secret is returned **once**. The client must display it / render the QR code and then confirm it with `POST /auth/2fa/verify` (with a `purpose` of `setup`, see below) before 2FA is actually enabled. Until confirmed, 2FA is not enforced.
- Whether the server returns a QR image, a data URL, or only the `otpauth_url` is TBD.
- Recovery codes: whether they are issued at setup, how many, and how they are used are **TBD** (§28, Q2).

#### 8.5.2 Verify — `POST /auth/2fa/verify`

| | |
|---|---|
| **Auth** | Authenticated, **or** the pending-login flow described in §8.2. The exact auth for the login step-up is TBD. |

**Request**

```json
{
  "code": "123456",
  "purpose": "login"
}
```

| Field | Required | Notes |
|---|---|---|
| `code` | Yes | 6-digit TOTP code from the authenticator app. |
| `purpose` | Yes | Enum: `login`, `setup`, `step_up`. |

**Response — `200 OK` (purpose `login`)**

```json
{
  "user": { "id": "019a1f2e-0000-7000-8000-000000000001", "username": "ibrahim", "plan": "free" },
  "access_token": "eyJhbGciOi... (illustrative)",
  "refresh_token": "019a1f2e-... (illustrative; opaque)",
  "expires_in": 900,
  "two_factor_required": false
}
```

**Response — `200 OK` (purpose `setup` or `step_up`)**

```json
{
  "verified": true,
  "two_factor_enabled": true
}
```

**Notes**

- Invalid/expired code: `401 TWO_FACTOR_INVALID`.
- Rate-limit TOTP attempts strictly; repeated failures may temporarily lock the step-up (exact lockout policy TBD, §28, Q2).

#### 8.5.3 Disable — `POST /auth/2fa/disable`

| | |
|---|---|
| **Auth** | Authenticated. May require a fresh TOTP step-up — TBD. |

**Request**

```json
{ "code": "123456" }
```

**Response — `200 OK`**

```json
{ "two_factor_enabled": false }
```

### 8.6 Email verification — `POST /auth/verify-email` and `POST /auth/resend-verification`

| | |
|---|---|
| **Auth** | `verify-email`: public (token in body). `resend-verification`: authenticated or public-with-email — TBD (§28, Q2). |

**Request — verify**

```json
{ "token": "019a1f2e-... (opaque, from email link)" }
```

**Response — `200 OK`**

```json
{ "email_verified": true }
```

**Request — resend**

```json
{ "email": "ibrahim@example.com" }
```

**Response — `202 Accepted`**

```json
{ "message": "If an account exists for this email, a verification email has been sent." }
```

**Notes**

- The resend response is deliberately generic to avoid account enumeration.
- Whether unverified accounts may use the API at all (and for how long) is TBD (§28, Q2).

### 8.7 Sessions and devices — `GET /auth/sessions`, `DELETE /auth/sessions/{session_id}`

#### List sessions — `GET /auth/sessions`

| | |
|---|---|
| **Auth** | Authenticated. |
| **Pagination** | Cursor pagination (§4.4); default ordering newest-first. |

**Response — `200 OK`**

```json
{
  "data": [
    {
      "id": "019a1f2e-0000-7000-8000-000000000004",
      "device_id": "019a1f2e-0000-7000-8000-000000000003",
      "device_name": "Ibrahim's iPhone",
      "platform": "ios",
      "ip_address": "203.0.113.10",
      "last_active_at": "2026-12-01T12:16:46.000Z",
      "created_at": "2026-11-20T09:00:00.000Z",
      "current": true
    }
  ],
  "pagination": { "next_cursor": null, "has_more": false }
}
```

**Notes**

- `ip_address` is illustrative; whether it is stored/returned and for how long is a privacy decision — see `SECURITY.md` and §28, Q10.
- `current` marks the session that made this request.

#### Revoke a session — `DELETE /auth/sessions/{session_id}`

| | |
|---|---|
| **Auth** | Authenticated. A caller may revoke their own sessions only. |

**Response — `204 No Content`**

**Notes**

- Revoking the current session logs the caller out on that device; the access token remains valid until expiry (15 minutes) unless a denylist is added (see §8.4).
- Revoking a non-existent / another user's session returns `404 NOT_FOUND`.

### 8.8 Password reset — `POST /auth/password/forgot`, `POST /auth/password/reset`, `POST /auth/password/change`

#### Forgot — `POST /auth/password/forgot`

| | |
|---|---|
| **Auth** | Public. Rate-limited strictly. |

**Request**

```json
{ "email": "ibrahim@example.com" }
```

**Response — `202 Accepted`**

```json
{ "message": "If an account exists for this email, a password reset email has been sent." }
```

**Notes**

- Generic response to avoid enumeration. The reset token is sent by email only and is **never** returned by the API.

#### Reset — `POST /auth/password/reset`

| | |
|---|---|
| **Auth** | Public (token in body). |

**Request**

```json
{
  "token": "019a1f2e-... (opaque, from email)",
  "new_password": "new correct horse battery staple"
}
```

**Response — `200 OK`**

```json
{ "password_reset": true }
```

**Notes**

- A successful reset revokes all refresh tokens / sessions for the account (so a compromised session is ended). Whether this is all sessions or only others is TBD (§28, Q2).
- Invalid/expired token: `400 VALIDATION_ERROR` or `401 UNAUTHORIZED` — the exact code is TBD; do not rely on it in v0.1.

#### Change (while logged in) — `POST /auth/password/change`

| | |
|---|---|
| **Auth** | Authenticated. May require TOTP step-up — TBD. |

**Request**

```json
{
  "current_password": "correct horse battery staple",
  "new_password": "new correct horse battery staple"
}
```

**Response — `200 OK`**

```json
{ "password_changed": true }
```

### 8.9 Account deletion — `DELETE /auth/account`

| | |
|---|---|
| **Auth** | Authenticated. **TOTP step-up required where 2FA is enabled** (see §5.3). |

**Request**

```json
{
  "password": "correct horse battery staple",
  "totp_code": "123456",
  "confirmation": "DELETE"
}
```

**Response — `202 Accepted`**

```json
{
  "account_deletion": "scheduled",
  "effective_at": "2026-12-31T12:16:46.000Z",
  "message": "Account deletion has been scheduled. See the data-retention policy for what is removed and when."
}
```

**Notes**

- Deletion is **scheduled, not immediate**, with a grace period (length TBD, §28, Q10). The response field `effective_at` is illustrative of the shape, not a committed grace period.
- What is deleted, anonymised or retained (messages in group conversations, audit logs, billing records) is a data-retention decision defined in `SECURITY.md` / the privacy policy, not in this specification. This endpoint must not be assumed to erase the user's messages from other participants' devices or from E2EE ciphertext already delivered.
- Wrong password: `401 INVALID_CREDENTIALS`. Missing/invalid TOTP: `401 TWO_FACTOR_INVALID`.

---

## 9. Users, profile, contacts and blocks

Base path: `/users`. All endpoints are authenticated unless stated.

### 9.1 Get own profile — `GET /users/me`

**Response — `200 OK`**

```json
{
  "id": "019a1f2e-0000-7000-8000-000000000001",
  "username": "ibrahim",
  "display_name": "Ibrahim",
  "email": "ibrahim@example.com",
  "email_verified": true,
  "avatar_url": "https://cdn.blablax.example/avatars/019a1f2e-0000-7000-8000-000000000001.jpg (illustrative)",
  "bio": "Hello, BlablaX.",
  "plan": "free",
  "role": "user",
  "two_factor_enabled": false,
  "created_at": "2026-11-20T09:00:00.000Z",
  "updated_at": "2026-12-01T12:16:46.000Z"
}
```

**Notes**

- `email` is returned only for the caller's own profile. `GET /users/{user_id}` (below) never returns another user's email.
- `avatar_url` is a CDN/S3 URL; the host is illustrative. Avatar upload uses the media flow (§12).

### 9.2 Get a user — `GET /users/{user_id}`

**Auth:** Authenticated.

**Response — `200 OK`**

```json
{
  "id": "019a1f2e-0000-7000-8000-000000000005",
  "username": "friend",
  "display_name": "Friend",
  "avatar_url": null,
  "bio": "Hi there.",
  "created_at": "2026-11-20T09:00:00.000Z"
}
```

**Notes**

- No email, plan or role is returned for other users.
- A user who has blocked the caller, or whom the caller has blocked, may return `404 NOT_FOUND` (to avoid leaking existence) — exact behaviour TBD (§28, Q3).
- Unknown user: `404 NOT_FOUND`.

### 9.2a Public profile (QR) — `GET /users/{user_id}/public` (implemented 2026-12-04)

The QR-scan / add-friend profile: the minimum needed to show who a scanned code belongs to. Authenticated; any signed-in user may query any user.

**Response — `200 OK`**

```json
{
  "id": "019a1f2e-0000-7000-8000-000000000005",
  "displayName": "Friend",
  "bio": "Hi there.",
  "avatarUrl": "https://cdn.blablax.example/avatars/019a1f2e-0000-7000-8000-000000000005.jpg"
}
```

**Notes**

- Returns ONLY `id`, `displayName`, `bio`, `avatarUrl`. `bio` / `avatarUrl` are omitted entirely when the user has none. NEVER email, phone, role or plan — unlike `GET /users/{user_id}` (§9.2), which still returns the wider (email-free) record.
- Unknown user: `404 NOT_FOUND`.

### 9.3 Search users — `GET /users/search?q={query}`

**Auth:** Authenticated. Cursor pagination (§4.4).

**Query parameters:** `q` (required, 1–64 characters), `cursor`, `limit`.

**Response — `200 OK`**

```json
{
  "data": [
    { "id": "019a1f2e-0000-7000-8000-000000000005", "username": "friend", "display_name": "Friend", "avatar_url": null }
  ],
  "pagination": { "next_cursor": null, "has_more": false }
}
```

**Notes**

- Search matches username and display name (exact matching rules TBD). Search is rate-limited. Results exclude blocked users and the caller (TBD).

### 9.4 Update own profile — `PATCH /users/me`

**Auth:** Authenticated.

**Request**

```json
{
  "display_name": "Ibrahim Updated",
  "bio": "New bio.",
  "avatar_url": "https://cdn.blablax.example/avatars/019a1f2e-0000-7000-8000-000000000001.jpg (illustrative)"
}
```

**Notes**

- All fields optional; only supplied fields change. `username` change, if supported, is a separate decision — **TBD** (§28, Q3). Do not assume `PATCH /users/me` can change `username` or `email`.
- `avatar_url` must be a URL previously obtained through the media upload flow (§12); arbitrary external URLs may be rejected (`400 VALIDATION_ERROR`).
- Validation (implemented 2026-12-03, `UpdateProfileDto`): `display_name` at most 100 characters; `bio` at most 500 characters; no minimum length on either. Note: this differs from the general table in §26.3 (1–64 / 0–512), which is not what the code enforces — §26.3 still needs reconciling.

**Response — `200 OK`**: the updated own-profile object (same shape as §9.1).

### 9.5 Contacts — `GET /users/me/contacts`, `POST /users/me/contacts`, `DELETE /users/me/contacts/{user_id}`

#### List contacts — `GET /users/me/contacts`

**Auth:** Authenticated. Cursor pagination; ordering TBD (alphabetical by display name is the intended default, not yet final).

**Response — `200 OK`**

```json
{
  "data": [
    {
      "user": { "id": "019a1f2e-0000-7000-8000-000000000005", "username": "friend", "display_name": "Friend", "avatar_url": null },
      "added_at": "2026-11-21T10:00:00.000Z"
    }
  ],
  "pagination": { "next_cursor": null, "has_more": false }
}
```

#### Add a contact — `POST /users/me/contacts`

**Request**

```json
{ "user_id": "019a1f2e-0000-7000-8000-000000000005" }
```

**Response — `201 Created`**: the contact object (same shape as above).

**Notes**

- Adding a contact is **not** a friend request in v0.1: it adds the user to the caller's contact list only. Whether contacts require mutual acceptance is **TBD** (§28, Q3).
- Adding a non-existent user: `404 NOT_FOUND`. Adding an already-added contact: `409 CONFLICT` (or idempotent `200` — TBD).

#### Remove a contact — `DELETE /users/me/contacts/{user_id}`

**Response — `204 No Content`**. Removing a non-contact is idempotent (`204`).

### 9.6 Blocks — `GET /users/me/blocks`, `POST /users/me/blocks`, `DELETE /users/me/blocks/{user_id}`

#### List blocks — `GET /users/me/blocks`

**Auth:** Authenticated. Cursor pagination.

**Response — `200 OK`**

```json
{
  "data": [
    {
      "user": { "id": "019a1f2e-0000-7000-8000-000000000006", "username": "spammy", "display_name": "Spammy", "avatar_url": null },
      "blocked_at": "2026-11-22T10:00:00.000Z"
    }
  ],
  "pagination": { "next_cursor": null, "has_more": false }
}
```

#### Block a user — `POST /users/me/blocks`

**Request**

```json
{ "user_id": "019a1f2e-0000-7000-8000-000000000006" }
```

**Response — `201 Created`**: the block object (same shape as above).

**Notes**

- Blocking must prevent: new 1:1 conversations from the blocked user, messages from them in shared groups (delivery vs. visibility — TBD, §28, Q3), and their ability to see the caller's profile beyond the public minimum. The exact enforcement surface is defined in `SECURITY.md` / `PRD.md` and is not fully fixed here.
- Blocking a user the caller is not in contact with is allowed.

#### Unblock — `DELETE /users/me/blocks/{user_id}`

**Response — `204 No Content`**. Unblocking a non-blocked user is idempotent (`204`).

### 9.7 Presence / status — see WebSocket §23.6

Presence is a realtime concern and is specified in the WebSocket API, not as a REST endpoint in v0.1. Whether a REST `GET /users/{user_id}/presence` exists is an open question (§28, Q3).

---

## 10. Conversations

Base path: `/conversations`. A conversation is a 1:1, group, community-channel or channel thread. Groups, communities and channels have their own management endpoints (§13–§15); this section covers the conversation object itself and its membership/read state as seen by a participant.

### 10.1 Conversation object (shared shape)

```json
{
  "id": "019a1f2e-0000-7000-8000-000000000010",
  "type": "direct",
  "title": "Friend",
  "avatar_url": null,
  "is_e2ee": true,
  "participants": [
    { "user_id": "019a1f2e-0000-7000-8000-000000000001", "role": "member", "joined_at": "2026-11-20T09:00:00.000Z" }
  ],
  "last_message": {
    "id": "019a1f2e-0000-7000-8000-000000000011",
    "sender_id": "019a1f2e-0000-7000-8000-000000000005",
    "type": "text",
    "preview": "Hello (illustrative preview; E2EE previews are defined in §11.7)",
    "created_at": "2026-12-01T12:16:46.000Z"
  },
  "unread_count": 2,
  "muted_until": null,
  "archived": false,
  "pinned": false,
  "created_at": "2026-11-20T09:00:00.000Z",
  "updated_at": "2026-12-01T12:16:46.000Z"
}
```

| Field | Notes |
|---|---|
| `type` | Enum: `direct`, `group`, `community_channel`, `channel`. |
| `is_e2ee` | Whether the conversation is end-to-end encrypted. 1:1 and group conversations are E2EE by default in the product intent; channels/communities may differ — see §11.7 and §28, Q4. |
| `last_message.preview` | For E2EE conversations the server must not have plaintext; how a preview is produced (client-supplied, or omitted) is TBD (§28, Q4). |
| `muted_until` | ISO 8601 timestamp or `null`. `null` = not muted. |
| `archived`, `pinned` | Caller-scoped flags. |

### 10.2 List conversations — `GET /conversations`

**Auth:** Authenticated. Cursor pagination; default ordering by `updated_at` descending (most recently active first).

**Query parameters:** `cursor`, `limit`, optional `type` filter (`direct` / `group` / `community_channel` / `channel`), optional `archived` (`true`/`false`).

**Response — `200 OK`**: paginated list of conversation objects (§10.1).

### 10.3 Get a conversation — `GET /conversations/{conversation_id}`

**Auth:** Authenticated; caller must be a participant. Non-participant: `404 NOT_FOUND` (see §6.2 security note) or `403 NOT_A_MEMBER` — the exact code is TBD per endpoint; clients must handle both.

**Response — `200 OK`**: the conversation object (§10.1).

### 10.4 Create a 1:1 conversation — `POST /conversations/direct`

**Auth:** Authenticated. `Idempotency-Key` recommended.

**Request**

```json
{
  "user_id": "019a1f2e-0000-7000-8000-000000000005",
  "is_e2ee": true
}
```

**Response — `201 Created`**: the conversation object (§10.1).

**Notes**

- Creating a 1:1 conversation with a user who already has one with the caller returns the existing conversation. Whether the status is `200` (existing) or `201` (created) is TBD; clients must handle both.
- If the target user has blocked the caller, or vice versa: `403 FORBIDDEN` (or `404` — TBD, §28, Q3).
- `is_e2ee: false` for a 1:1 conversation may be rejected if the product requires E2EE for 1:1 — TBD (§28, Q4).

### 10.4a Create-or-get a 1:1 DM — `POST /conversations/dm` (implemented 2026-12-04)

The QR add-friend endpoint: the concrete implementation of §10.4. Idempotent — scanning the same QR twice never creates a second DM.

**Auth:** Authenticated. `Idempotency-Key` recommended.

**Request**

```json
{
  "userId": "019a1f2e-0000-7000-8000-000000000005"
}
```

**Response — `201 Created`** when a new DM is created, **`200 OK`** when the DM already exists: the conversation object (§10.1) with `type: "dm"` and exactly the two participants.

**Notes**

- `userId` must be a UUID (validated by the DTO); a self-DM is `400 BAD_REQUEST`; an unknown user is `404 NOT_FOUND`.
- Only a type-`dm` conversation with exactly those two participants counts as "existing" — a group containing the same two users never satisfies the lookup, so a group never blocks DM creation.

### 10.5 Create a group conversation — `POST /conversations/group`

This is a convenience create; full group management is in §13. The two must be consistent at implementation time.

**Auth:** Authenticated. `Idempotency-Key` recommended.

**Request**

```json
{
  "title": "Weekend trip",
  "participant_ids": ["019a1f2e-0000-7000-8000-000000000005", "019a1f2e-0000-7000-8000-000000000006"],
  "is_e2ee": true
}
```

**Response — `201 Created`**: the conversation object (§10.1) with `type: "group"`.

**Notes**

- Minimum/maximum participant counts are plan- and product-dependent and are **TBD** (§28, Q5). Validation limits are in §26.3.
- The creator becomes `owner`.

### 10.6 Update conversation settings — `PATCH /conversations/{conversation_id}`

**Auth:** Authenticated; participant. Which fields a non-owner member may change is TBD (§28, Q5).

**Request**

```json
{
  "title": "Weekend trip — updated",
  "muted_until": "2026-12-08T12:16:46.000Z",
  "archived": false,
  "pinned": true
}
```

**Notes**

- `muted_until: null` unmutes. A boolean `muted` shorthand is not specified in v0.1.
- `title` changes in a 1:1 conversation: whether allowed and who sees the change is TBD.

**Response — `200 OK`**: the updated conversation object.

### 10.7 Leave / delete a conversation — `DELETE /conversations/{conversation_id}`

**Auth:** Authenticated; participant.

**Response — `204 No Content`**

**Notes**

- Semantics differ by type and are **TBD** in detail: for a 1:1 conversation this deletes/hides the conversation for the caller only; for a group it removes the caller as a participant; "delete for everyone" is not specified in v0.1 and must not be assumed. See §28, Q5.
- The owner leaving a group: whether ownership transfers, the group is deleted, or the leave is rejected is TBD.

### 10.8 Mark as read — `POST /conversations/{conversation_id}/read`

**Auth:** Authenticated; participant.

**Request**

```json
{
  "last_read_message_id": "019a1f2e-0000-7000-8000-000000000011"
}
```

**Response — `200 OK`**

```json
{
  "conversation_id": "019a1f2e-0000-7000-8000-000000000010",
  "last_read_message_id": "019a1f2e-0000-7000-8000-000000000011",
  "unread_count": 0,
  "read_at": "2026-12-01T12:16:46.000Z"
}
```

**Notes**

- `last_read_message_id` is optional; if omitted, all messages up to the latest are marked read. Read receipts are also delivered over WebSocket (§23.5).
- Marking read in a conversation the caller is not part of: `404 NOT_FOUND`.

### 10.9 Archive — `PATCH /conversations/{conversation_id}/archive`, `GET /conversations/archived` (implemented 2026-12-03)

Archive is **per-user**: archiving hides the conversation from the caller's own list only — never from other participants. It is stored in a `conversation_archives` table (`user_id`, `conversation_id`, `archived_at`), not as a column on the shared conversation row (see §10.1: the `archived` flag in the conversation object is caller-scoped).

#### Archive / unarchive — `PATCH /conversations/{conversation_id}/archive`

**Auth:** Authenticated; caller must be a participant (non-participant: `403 FORBIDDEN`; missing conversation: `404 NOT_FOUND`).

**Request**

```json
{ "archived": true }
```

**Response — `200 OK`**

```json
{ "conversationId": "019a1f2e-0000-7000-8000-000000000010", "archived": true }
```

#### List archived conversations — `GET /conversations/archived`

**Auth:** Authenticated.

**Response — `200 OK`**: the caller's archived conversations, most recently archived first, each with the same `lastMessage` / `updatedAt` enrichment as `GET /conversations` (§10.2).

**Notes**

- `GET /conversations` excludes archived conversations. `GET /conversations/{conversation_id}` still returns an archived conversation (archiving hides it from the list, it does not block opening it).
- **Auto-unarchive:** sending a message unarchives the conversation for its **recipients** — a new message brings the conversation back into their list. The **sender** stays archived: sending a message never unarchives the conversation for the sender.
- Archive does not affect message delivery, push notifications, or search scoping except that global message search (`GET /messages/search`) only covers the caller's non-archived conversations, because it builds on the conversation list.

---

## 11. Messages

Base path: `/conversations/{conversation_id}/messages` and `/messages/{message_id}` for single-message operations.

### 11.1 Message object (shared shape)

```json
{
  "id": "019a1f2e-0000-7000-8000-000000000011",
  "conversation_id": "019a1f2e-0000-7000-8000-000000000010",
  "client_message_id": "019a1f2e-0000-7000-8000-000000000012",
  "sender_id": "019a1f2e-0000-7000-8000-000000000001",
  "type": "text",
  "content": {
    "text": "Hello, BlablaX."
  },
  "ciphertext": null,
  "reply_to_message_id": null,
  "attachments": [],
  "reactions": [
    { "emoji": "👍", "count": 1, "user_ids": ["019a1f2e-0000-7000-8000-000000000005"], "reacted_by_me": false }
  ],
  "status": "delivered",
  "edited_at": null,
  "deleted_at": null,
  "created_at": "2026-12-01T12:16:46.000Z",
  "updated_at": "2026-12-01T12:16:46.000Z"
}
```

| Field | Notes |
|---|---|
| `client_message_id` | Client-generated UUID for the message (used for dedupe and optimistic UI). The server echoes it. Required on send. |
| `type` | Enum: `text`, `image`, `video`, `audio`, `file`, `location`, `contact`, `sticker`, `system`, `ai` (TBD — see §28, Q4), `dolphin` (implemented — see below). |
| `content` | Plaintext content object for non-E2EE messages. Must be `null` / absent for E2EE messages (see §11.7). |
| `ciphertext` | Opaque ciphertext for E2EE messages. Must be `null` / absent for non-E2EE messages. The server stores and relays it without inspecting it. |
| `status` | Sender-side delivery status. Enum: `sending` (client-only), `sent`, `delivered`, `read`, `failed` (client-only). The server's authoritative values are `sent`, `delivered`, `read`. |
| `reactions` | Aggregated reactions; see §11.5. |
| `edited_at` / `deleted_at` | `null` unless edited/deleted. Deleted messages retain a tombstone (see §11.4). |

**Message type `video` and `mediaUrl` (implemented 2026-12-04, Phase 1 batch B).** `video` is a real message type alongside `image`/`file`/`voice` (migration 008). Sending an `image`/`video`/`voice`/`file` message with a `mediaId` requires the referenced asset to exist, be `ready`, and belong to the sender — otherwise `400`. List/send/search responses carry `mediaUrl` on any message with a `mediaId`: a fresh presigned GET URL (~15 min, see §12.6), or `null` when the asset is not ready. The `mediaId` field is unchanged.

**Message type `dolphin` (implemented 2026-12-03).** The dolphin is BlablaX's signature quick-reaction — the app's mascot, rendered client-side from the bundled logo asset. A `dolphin` message is sent with empty/absent `content` and no `mediaId` (no media upload is involved); it persists, is returned by the history/list endpoints, and is delivered live via WebSocket `message:new` exactly like a `text` message, in both DMs and groups. Reactions, starring, quote-reply, edit, silent delete, and disappearing-message expiry all apply to it as to any other message. It has no searchable text, so message search never matches it. Push notifications use the label "Sent a dolphin" rather than message content.

### 11.2 List messages — `GET /conversations/{conversation_id}/messages`

**Auth:** Authenticated; participant.

**Query parameters:** `limit` (default 50, max 100), `before` (a message id — the id of the oldest message the client already has).

**Ordering — pinned 2026-12-03 (fix #5):** the initial page (no `before`) returns the **latest** `limit` messages, and every page is in **chronological order within itself** (oldest first), so existing rendering is unchanged. `GET .../messages?limit=50` on a conversation with 54 messages returns messages 5–54. To load older history, the client passes `before=<oldest id it already has>`; the server returns the `limit` messages immediately before that message (exclusive), also chronological. Walking `before` backwards covers the whole history with no gaps or duplicates. `before` pointing past the oldest message returns an empty array. The response is a bare JSON array of message objects (§11.1) — there is no `next_cursor` / `has_more` envelope; the client stops when a page comes back shorter than `limit` or empty.

**Errors:** `before` with an unknown message id, or an id from another conversation, fails closed with `404` (`Message not found`) — the same convention as other endpoints given a bad message id.

**Note:** this endpoint is an exception to the §4.4 envelope convention (`next_cursor` / `has_more`): it predates that convention and keeps its long-standing bare-array response shape, so existing clients keep working unchanged.

**Response — `200 OK`**: paginated list of message objects (§11.1).

### 11.3 Send a message — `POST /conversations/{conversation_id}/messages`

**Auth:** Authenticated; participant. `Idempotency-Key` recommended; `client_message_id` required for dedupe.

**Request — non-E2EE text message**

```json
{
  "client_message_id": "019a1f2e-0000-7000-8000-000000000012",
  "type": "text",
  "content": { "text": "Hello, BlablaX." },
  "reply_to_message_id": null,
  "attachments": []
}
```

**Request — E2EE message**

```json
{
  "client_message_id": "019a1f2e-0000-7000-8000-000000000012",
  "type": "text",
  "ciphertext": "base64-opaque-ciphertext (illustrative)",
  "reply_to_message_id": null,
  "attachments": []
}
```

**Request — media message (after upload, §12)**

```json
{
  "client_message_id": "019a1f2e-0000-7000-8000-000000000012",
  "type": "image",
  "content": { "text": "Look at this." },
  "attachments": [
    { "media_id": "019a1f2e-0000-7000-8000-000000000013", "caption": "Look at this." }
  ]
}
```

**Response — `201 Created`**: the message object (§11.1) with `status: "sent"`.

**Notes**

- Validation: message text 1–4096 Unicode code points for `text` (see §26.3); `ciphertext` size limit TBD. Empty text with no attachments is rejected (`400 VALIDATION_ERROR`).
- Sending to a conversation the caller is not part of: `404 NOT_FOUND` (or `403 NOT_A_MEMBER` — TBD).
- Sending plaintext `content` to an E2EE conversation: `403 E2EE_REQUIRED`.
- Sending `ciphertext` to a non-E2EE conversation: `400 VALIDATION_ERROR` (TBD).
- Duplicate `client_message_id` (same sender, same conversation) returns the original message without creating a duplicate. The exact status (`200` vs `201`) is TBD.
- Delivery to recipients is via WebSocket (§23.5) and push (§17). The `201` response means "accepted and stored", not "delivered to all recipients".
- Rate limits for sending are stricter than for reads (see §7).

### 11.4 Edit and delete a message

#### Edit — `PATCH /messages/{message_id}`

**Auth:** Authenticated; sender only (or moderator/admin where noted — TBD).

**Request**

```json
{
  "content": { "text": "Hello, BlablaX — edited." }
}
```

For E2EE messages the request carries a new `ciphertext` instead of `content`. The exact field is TBD (§28, Q4).

**Response — `200 OK`**: the updated message object, with `edited_at` set.

**Notes**

- Edit window (how long after sending a message may be edited) is **TBD** (§28, Q4). Editing after the window returns `409 CONFLICT`.
- Editing a deleted message: `409 CONFLICT`.
- Editing another user's message: `403 FORBIDDEN`.
- Whether an edit history is retained and exposed is TBD.

#### Delete — `DELETE /messages/{message_id}`

**Auth:** Authenticated; sender only (moderator/admin delete is TBD).

**Request body (optional)**

```json
{ "delete_for": "me" }
```

`delete_for` enum: `me`, `everyone`. `everyone` support, its time window, and who may use it are **TBD** (§28, Q4).

**Response — `200 OK`**

```json
{
  "id": "019a1f2e-0000-7000-8000-000000000011",
  "conversation_id": "019a1f2e-0000-7000-8000-000000000010",
  "deleted_at": "2026-12-01T12:17:00.000Z",
  "deleted_for": "me"
}
```

**Notes**

- Delete is a tombstone: the message row is retained with `deleted_at` set and content/ciphertext removed (or retained per retention policy — TBD, see `SECURITY.md`). Clients display "This message was deleted."
- Deleting another user's message: `403 FORBIDDEN` unless the caller is a moderator/admin with delete permission (TBD).

### 11.5 Reactions — `POST /messages/{message_id}/reactions`, `DELETE /messages/{message_id}/reactions/{emoji}`

#### Add / toggle a reaction — `POST /messages/{message_id}/reactions`

**Auth:** Authenticated; participant in the message's conversation.

**Request**

```json
{ "emoji": "👍" }
```

**Response — `200 OK`**: the updated message object (or a reactions object — TBD; the example returns the message object for consistency with §11.1).

**Notes**

- Allowed emoji set: whether any Unicode emoji is allowed or only a fixed set is **TBD** (§28, Q4).
- One reaction per user per emoji. Adding the same emoji twice toggles it off (or returns `409 CONFLICT` — TBD). Adding a different emoji adds a second reaction; whether a user may have multiple distinct reactions on one message is TBD.
- Reacting to a deleted message: `409 CONFLICT`.

#### Remove a reaction — `DELETE /messages/{message_id}/reactions/{emoji}`

**Auth:** Authenticated; the reacting user only.

**Response — `204 No Content`**. Removing a reaction that does not exist is idempotent (`204`).

### 11.6 Read receipts

Read receipts are primarily a WebSocket concern (§23.5). The REST surface is:

- `POST /conversations/{conversation_id}/read` — mark as read (§10.8).
- `GET /messages/{message_id}/receipts` — **TBD** whether this endpoint exists. If it does, it returns per-recipient delivery/read state for a message sent by the caller. See §28, Q4.

**Receipt model (intended)**

```json
{
  "message_id": "019a1f2e-0000-7000-8000-000000000011",
  "receipts": [
    { "user_id": "019a1f2e-0000-7000-8000-000000000005", "status": "read", "at": "2026-12-01T12:17:00.000Z" }
  ]
}
```

### 11.7 E2EE contract (server-visible)

- For E2EE conversations, the client sends `ciphertext` (opaque, base64) and the server stores/relays it without decrypting, inspecting or logging it.
- The server must not require, store or return E2EE private keys. Key distribution / pre-key material endpoints (e.g. uploading a signed pre-key bundle, fetching another user's pre-keys) are **not specified in v0.1** — they are required for a working Signal implementation and are an open question (§28, Q4). Do not assume they exist under the paths in this document.
- `last_message.preview` for E2EE conversations: the server cannot produce a plaintext preview. Whether the client supplies an encrypted preview, a generic "New message" placeholder is shown, or previews are omitted is **TBD** (§28, Q4).
- Message search (§11.8) cannot search E2EE plaintext server-side. See §11.8.
- Media in E2EE conversations: whether attachments are client-encrypted before upload and how thumbnails are handled is **TBD** (§28, Q4/Q6).

### 11.8 Search messages — `GET /conversations/{conversation_id}/messages/search?q={query}` and `GET /messages/search?q={query}`

**Auth:** Authenticated; participant (per-conversation) or caller (global).

**Query parameters:** `q` (required, 1–128 characters), `cursor`, `limit`, optional `conversation_id` (for the global endpoint), optional `from` / `to` date filters (TBD).

**Response — `200 OK`**

```json
{
  "data": [
    {
      "message": { "id": "019a1f2e-0000-7000-8000-000000000011", "conversation_id": "019a1f2e-0000-7000-8000-000000000010", "sender_id": "019a1f2e-0000-7000-8000-000000000001", "type": "text", "content": { "text": "Hello, BlablaX." }, "created_at": "2026-12-01T12:16:46.000Z" },
      "snippet": "Hello, BlablaX.",
      "rank": 1.0
    }
  ],
  "pagination": { "next_cursor": null, "has_more": false }
}
```

**Notes**

- **E2EE limitation:** server-side search can only match non-E2EE content. E2EE messages are not searchable by the server. Client-side (on-device) search of E2EE messages is a client responsibility and is not specified here.
- Search index freshness, language handling and ranking are implementation details; `rank` is illustrative.
- Global search (`GET /messages/search`) searches only conversations the caller participates in.

### 11.9 Starred messages — `POST /conversations/{conversation_id}/messages/{message_id}/star`, `GET /starred` (implemented 2026-12-03)

A star is a per-user bookmark on a message: one row per (user, message) in `starred_messages`. Starring is a toggle — starring an already-starred message removes the star.

#### Toggle a star — `POST /conversations/{conversation_id}/messages/{message_id}/star`

**Auth:** Authenticated; caller must be a participant of the conversation (non-participant: `403 FORBIDDEN`).

**Response — `200 OK`**

```json
{ "starred": true, "messageId": "019a1f2e-0000-7000-8000-000000000011" }
```

**Notes**

- Missing message, or a message belonging to another conversation: `404 NOT_FOUND`.
- No request body. The response reports the state *after* the toggle (`starred: true` = now starred).

#### List starred messages — `GET /starred`

**Auth:** Authenticated.

**Query parameters:** `limit` (default 50, max 100), `offset` (default 0), optional `q` (filters by message content, case-insensitive, Arabic hamza/alef-normalised — the same normalisation as message search, §11.8).

**Response — `200 OK`**

```json
{
  "items": [
    {
      "id": "019a1f2e-0000-7000-8000-000000000011",
      "conversationId": "019a1f2e-0000-7000-8000-000000000010",
      "conversationTitle": "Weekend trip",
      "senderId": "019a1f2e-0000-7000-8000-000000000005",
      "senderDisplayName": "Friend",
      "type": "text",
      "content": "Hello, BlablaX.",
      "createdAt": "2026-12-01T12:16:46.000Z",
      "starredAt": "2026-12-03T10:00:00.000Z"
    }
  ],
  "total": 1
}
```

**Notes**

- Ordering: newest starred first. `total` counts all matching stars before `limit`/`offset` are applied.
- `conversationTitle` / `senderDisplayName` are omitted when the conversation or sender cannot be resolved.
- **Silent delete:** deleting a message removes all of its stars, and the starred list only ever returns non-deleted messages — a deleted message never resurfaces through `GET /starred`, and no tombstone/placeholder is shown.
- Every message returned by send / list / search / edit / mark-read also carries `starredByMe: boolean` (the caller's own star state), resolved in one batched lookup per request.

---

## 12. Media

Media is uploaded to **S3-compatible storage** via a presigned-URL flow. The BlablaX API never receives raw media bytes (except where a thumbnail service requires it — TBD). File limits are in §26.4.

Base path: `/media`.

### 12.1 Request a presigned upload — `POST /media/upload`

**Auth:** Authenticated.

**Request**

```json
{
  "filename": "photo.jpg",
  "content_type": "image/jpeg",
  "size_bytes": 1048576,
  "purpose": "message_attachment"
}
```

| Field | Required | Notes |
|---|---|---|
| `filename` | Yes | Original filename; sanitised server-side. |
| `content_type` | Yes | MIME type; must be in the allow-list (§26.4). |
| `size_bytes` | Yes | Declared size; must be within the limit for the type/plan. |
| `purpose` | Yes | Enum: `message_attachment`, `avatar`, `group_avatar`, `channel_cover`, `other`. Purpose may affect limits and storage path. |

**Response — `201 Created`**

```json
{
  "media_id": "019a1f2e-0000-7000-8000-000000000013",
  "upload_url": "https://s3.blablax.example/bucket/019a1f2e-0000-7000-8000-000000000013?X-Amz-Signature=... (illustrative; presigned, short-lived)",
  "upload_method": "PUT",
  "upload_headers": { "Content-Type": "image/jpeg" },
  "expires_at": "2026-12-01T12:31:46.000Z",
  "public_url": null
}
```

**Notes**

- The client uploads the bytes directly to `upload_url` with `upload_method` and `upload_headers`. The presigned URL is short-lived (exact lifetime TBD).
- The `upload_url` host is illustrative. The real S3-compatible endpoint is deployment configuration.
- The media object is created in state `pending` until completed (§12.2). Uncompleted uploads expire and are cleaned up (retention TBD).

### 12.2 Complete an upload — `POST /media/{media_id}/complete`

**Auth:** Authenticated; uploader only.

**Request**

```json
{
  "size_bytes": 1048576,
  "checksum_sha256": "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855 (illustrative)"
}
```

**Response — `200 OK`**

```json
{
  "media_id": "019a1f2e-0000-7000-8000-000000000013",
  "status": "ready",
  "url": "https://cdn.blablax.example/media/019a1f2e-0000-7000-8000-000000000013/photo.jpg (illustrative)",
  "content_type": "image/jpeg",
  "size_bytes": 1048576,
  "width": 1920,
  "height": 1080,
  "duration_seconds": null,
  "thumbnail_url": "https://cdn.blablax.example/media/019a1f2e-0000-7000-8000-000000000013/thumb.jpg (illustrative)",
  "created_at": "2026-12-01T12:16:46.000Z"
}
```

**Notes**

- The server verifies the object exists in storage and matches the declared size/checksum (checksum algorithm and whether it is mandatory are TBD).
- `width` / `height` are present for images/video; `duration_seconds` for audio/video; otherwise `null`.
- If verification fails: `400 VALIDATION_ERROR` or `422` — TBD.
- A completed media object is referenced from a message via `attachments[].media_id` (§11.3). Media not attached to a message within the retention window may be deleted (TBD).

### 12.3 Get media metadata — `GET /media/{media_id}`

**Auth:** Authenticated; the caller must have access to the media (uploader, or participant in a conversation containing it — TBD).

**Response — `200 OK`**: the media object (same shape as §12.2, plus `uploader_id` and `purpose` — TBD).

### 12.4 Delete media — `DELETE /media/{media_id}`

**Auth:** Authenticated; uploader only (admin delete is TBD).

**Response — `204 No Content`**

**Notes**

- Deleting media referenced by a message: whether the message attachment is tombstoned or the delete is rejected is TBD.

### 12.5 Thumbnails

- Thumbnails are generated server-side (or by a worker) after completion. The thumbnail URL is returned in the complete response (§12.2). Clients must not assume a thumbnail exists immediately: `thumbnail_url` may be `null` until generation finishes, and the client should poll `GET /media/{media_id}` or receive a WebSocket event (TBD — see §28, Q6).
- Thumbnail sizes / formats are not fixed in v0.1.
- For E2EE media, thumbnail handling is TBD (see §11.7).

### 12.6 Presigned download URL — `GET /media/{media_id}/url` (implemented 2026-12-04)

**Auth:** Authenticated. Allowed when the caller owns the asset, OR the asset is attached to a message in a conversation the caller participates in, OR it is the caller's own story media, OR it is referenced as a user/group avatar. Every other case — unknown id, unready asset, or no access — returns the same `404 NOT_FOUND` (never leak existence).

**Response — `200 OK`**

```json
{ "url": "https://s3.us-east-005.backblazeb2.com/blablax-media/...?X-Amz-Signature=...", "expiresInSeconds": 900 }
```

The URL is a presigned S3 GET valid for ~15 minutes; clients must re-fetch it when it expires (message `mediaUrl`, story `mediaUrl` and avatar `avatarUrl` fields are the same kind of fresh URL, resolved server-side at read time). S3 unconfigured is a plain `400` config error, same wording as presign.

### 12.7 Stories — `POST /stories`, `GET /stories/feed`, `GET /stories/mine`, `DELETE /stories/{story_id}` (implemented 2026-12-04)

Stories are 24h ephemeral posts backed by a ready image/video media asset the caller owns. No view tracking in v1 (follow-up, deliberately not built).

**Create — `POST /stories`**

Request: `{ "mediaId": "<ready asset id>", "caption": "optional, ≤ 500 chars" }`. The asset must be `ready` and owned by the caller (else `400`); only `image`/`video` assets can be stories (else `400`). Response `201`: the story with `expires_at` = `created_at` + 24h.

**Feed — `GET /stories/feed`**

Response `200`: unexpired stories only (`expires_at > now()`), grouped by user — the caller's own group first, then others by latest story (newest first); stories inside a group are newest first.

```json
[{ "user": { "id": "...", "displayName": "Aya", "avatarUrl": "https://..." }, "stories": [{ "id": "...", "mediaUrl": "https://... (presigned GET, ~15 min)", "mediaType": "image", "caption": "…", "createdAt": "…", "expiresAt": "…" }] }]
```

**Mine — `GET /stories/mine`**

Response `200`: the caller's own unexpired stories, newest first (flat list, same story shape as the feed, without the `user` wrapper).

**Delete — `DELETE /stories/{story_id}`**

Owner only; any other case is `404` (fail closed). Hard-deletes the row; the media asset itself stays. Response `200`: `{ "deleted": true, "storyId": "..." }`.

### 12.8 Media-backed avatars (implemented 2026-12-04)

- `POST /users/me/avatar { "mediaId": "<ready asset id>" }` — sets the caller's avatar from a ready asset they own (else `400`). `PATCH /users/me { "avatarUrl": "https://…" }` keeps working for plain https URLs.
- `POST /conversations/{conversation_id}/avatar { "mediaId": "<ready asset id>" }` — sets the group picture; owner/admin only (members get `403`, non-participants get `403`, unknown conversation gets `404`).
- Storage: a media-backed avatar is stored as the reference `media:<assetId>` (never the presigned URL — those expire in 15 minutes). Everywhere an `avatarUrl` is returned (`GET /users/me`, `GET /users/{id}`, `GET /users/{id}/public`, conversation objects, story feed users) a media reference is resolved server-side to a fresh presigned GET URL, so clients always receive a usable URL string. An unresolvable reference is omitted, never returned raw.

---

## 13. Groups

Base path: `/groups`. A group is a multi-participant conversation with its own membership and role management. The conversation object for a group is the same shape as §10.1 with `type: "group"`.

### 13.1 Create a group — `POST /groups`

**Auth:** Authenticated. `Idempotency-Key` recommended.

**Request**

```json
{
  "title": "Weekend trip",
  "description": "Planning the weekend trip.",
  "participant_ids": ["019a1f2e-0000-7000-8000-000000000005"],
  "is_e2ee": true,
  "avatar_media_id": null
}
```

**Response — `201 Created`**

```json
{
  "id": "019a1f2e-0000-7000-8000-000000000020",
  "conversation_id": "019a1f2e-0000-7000-8000-000000000010",
  "title": "Weekend trip",
  "description": "Planning the weekend trip.",
  "avatar_url": null,
  "is_e2ee": true,
  "member_count": 2,
  "created_by": "019a1f2e-0000-7000-8000-000000000001",
  "created_at": "2026-12-01T12:16:46.000Z"
}
```

**Notes**

- The creator becomes `owner`. Maximum member count is TBD (§28, Q5).
- `POST /conversations/group` (§10.5) and `POST /groups` must be reconciled at implementation time — whether both exist or one is canonical is TBD. Do not build a client that depends on both.

### 13.2 Get a group — `GET /groups/{group_id}`

**Auth:** Authenticated; member. Non-member: `404 NOT_FOUND` (or `403` — TBD).

**Response — `200 OK`**: the group object (§13.1).

### 13.3 Update a group — `PATCH /groups/{group_id}`

**Auth:** Authenticated; `owner` or group `admin`.

**Request**

```json
{
  "title": "Weekend trip — updated",
  "description": "Updated description.",
  "avatar_media_id": "019a1f2e-0000-7000-8000-000000000013"
}
```

**Response — `200 OK`**: the updated group object.

### 13.4 List members — `GET /groups/{group_id}/members`

**Auth:** Authenticated; member. Cursor pagination.

**Response — `200 OK`**

```json
{
  "data": [
    {
      "user": { "id": "019a1f2e-0000-7000-8000-000000000001", "username": "ibrahim", "display_name": "Ibrahim", "avatar_url": null },
      "role": "owner",
      "joined_at": "2026-11-20T09:00:00.000Z"
    }
  ],
  "pagination": { "next_cursor": null, "has_more": false }
}
```

### 13.5 Add members — `POST /groups/{group_id}/members`

**Auth:** Authenticated; `owner` or group `admin` (whether ordinary members may invite is TBD).

**Request**

```json
{
  "user_ids": ["019a1f2e-0000-7000-8000-000000000006"]
}
```

**Response — `201 Created`**: list of added member objects (same shape as §13.4).

**Notes**

- Adding a user who has blocked the adder, or vice versa: `403 FORBIDDEN` (TBD).
- Adding a user who is already a member: `409 CONFLICT` for that entry, or the entry is skipped — TBD. Clients should handle a partial-success shape if one is defined at implementation time; v0.1 does not define it.

### 13.6 Remove a member — `DELETE /groups/{group_id}/members/{user_id}`

**Auth:** Authenticated; `owner` or group `admin` (an `admin` may not remove the `owner` — TBD). A member may remove themselves (leave) via this endpoint or via `DELETE /conversations/{id}` (§10.7) — the canonical leave path is TBD.

**Response — `204 No Content`**

### 13.7 Change a member's role — `PATCH /groups/{group_id}/members/{user_id}`

**Auth:** Authenticated; `owner` only (whether `admin` may promote to `moderator` is TBD).

**Request**

```json
{ "role": "admin" }
```

`role` enum (group-scoped): `admin`, `moderator`, `member`.

**Response — `200 OK`**: the updated member object.

### 13.8 Delete a group — `DELETE /groups/{group_id}`

**Auth:** Authenticated; `owner` only.

**Response — `204 No Content`**

**Notes**

- Whether deletion is for everyone, whether messages are retained for members, and whether a deleted group is recoverable are **TBD** (§28, Q5).

---

## 14. Communities

Base path: `/communities`. A community is a collection of channels (and/or groups) under one umbrella, with its own membership and roles. The exact community model (whether a community *is* a conversation, contains conversations, or both) is not fully pinned in v0.1 — see §28, Q5.

### 14.1 Create a community — `POST /communities`

**Auth:** Authenticated. Plan-gated: community creation may require a paid plan — **TBD** (§28, Q5).

**Request**

```json
{
  "name": "BlablaX Builders",
  "description": "A community for people building with BlablaX.",
  "is_public": true,
  "avatar_media_id": null
}
```

**Response — `201 Created`**

```json
{
  "id": "019a1f2e-0000-7000-8000-000000000030",
  "name": "BlablaX Builders",
  "description": "A community for people building with BlablaX.",
  "is_public": true,
  "avatar_url": null,
  "member_count": 1,
  "channel_count": 0,
  "created_by": "019a1f2e-0000-7000-8000-000000000001",
  "created_at": "2026-12-01T12:16:46.000Z"
}
```

### 14.2 Get a community — `GET /communities/{community_id}`

**Auth:** Authenticated; member, or public community (any authenticated user may view the metadata — TBD).

**Response — `200 OK`**: the community object (§14.1).

### 14.3 List communities — `GET /communities`

**Auth:** Authenticated. Cursor pagination. Query: `?joined_only=true|false` (TBD), `?q=` search (TBD).

**Response — `200 OK`**: paginated list of community objects.

### 14.4 Update a community — `PATCH /communities/{community_id}`

**Auth:** Authenticated; community `owner` or `admin`.

**Request**

```json
{
  "name": "BlablaX Builders — updated",
  "description": "Updated description.",
  "is_public": false
}
```

**Response — `200 OK`**: the updated community object.

### 14.5 Join / leave a community

#### Join — `POST /communities/{community_id}/join`

**Auth:** Authenticated.

**Request** — empty body `{}` (or `{ "invite_code": "..." }` for private communities — TBD).

**Response — `201 Created`**

```json
{
  "community_id": "019a1f2e-0000-7000-8000-000000000030",
  "user_id": "019a1f2e-0000-7000-8000-000000000001",
  "role": "member",
  "joined_at": "2026-12-01T12:16:46.000Z"
}
```

**Notes**

- Joining a private community without an invite / approval: `403 FORBIDDEN`. Whether join requests / approvals exist is **TBD** (§28, Q5).
- Joining a community the caller already belongs to: `409 CONFLICT` (or idempotent `200` — TBD).

#### Leave — `POST /communities/{community_id}/leave` (or `DELETE /communities/{community_id}/members/me` — TBD)

**Auth:** Authenticated; member.

**Response — `204 No Content`**

### 14.6 List community members — `GET /communities/{community_id}/members`

**Auth:** Authenticated; member (or public — TBD). Cursor pagination.

**Response — `200 OK`**: paginated member list (same shape as §13.4, with community-scoped roles `owner` / `admin` / `moderator` / `member`).

### 14.7 Community channels

Channels belonging to a community are managed under §15, with `community_id` as the parent. `GET /communities/{community_id}/channels` lists them; `POST /communities/{community_id}/channels` creates one (same body as §15.1 plus the implied parent). Whether these routes exist alongside `/channels` is TBD at implementation time — do not depend on both.

---

## 15. Channels

Base path: `/channels`. A channel is a broadcast / topic thread: a small set of authors post, a larger set reads. Channels may be standalone or belong to a community (§14.7).

### 15.1 Create a channel — `POST /channels`

**Auth:** Authenticated. Plan-gated: channel creation may require a paid plan — TBD.

**Request**

```json
{
  "name": "announcements",
  "description": "Official announcements.",
  "community_id": "019a1f2e-0000-7000-8000-000000000030",
  "is_public": true,
  "allow_comments": true
}
```

**Response — `201 Created`**

```json
{
  "id": "019a1f2e-0000-7000-8000-000000000040",
  "conversation_id": "019a1f2e-0000-7000-8000-000000000041",
  "community_id": "019a1f2e-0000-7000-8000-000000000030",
  "name": "announcements",
  "description": "Official announcements.",
  "is_public": true,
  "allow_comments": true,
  "subscriber_count": 1,
  "created_by": "019a1f2e-0000-7000-8000-000000000001",
  "created_at": "2026-12-01T12:16:46.000Z"
}
```

**Notes**

- `community_id` is optional (standalone channel). `conversation_id` links the channel to its message thread (§10); whether a channel *is* a conversation of type `channel` or *has* a conversation is TBD (§28, Q5).
- Who may post in a channel (owner/admins only, or all subscribers) is TBD; the default intent is owner/admins post, subscribers read and react/comment where `allow_comments` is true.

### 15.2 Get a channel — `GET /channels/{channel_id}`

**Auth:** Authenticated; subscriber, or public channel (any authenticated user — TBD).

**Response — `200 OK`**: the channel object (§15.1).

### 15.3 List channels — `GET /channels`

**Auth:** Authenticated. Cursor pagination. Query: `?community_id=`, `?subscribed_only=true|false` (TBD).

**Response — `200 OK`**: paginated list of channel objects.

### 15.4 Update a channel — `PATCH /channels/{channel_id}`

**Auth:** Authenticated; channel `owner` or `admin`.

**Request**

```json
{
  "name": "announcements",
  "description": "Updated description.",
  "allow_comments": false
}
```

**Response — `200 OK`**: the updated channel object.

### 15.5 Subscribe / unsubscribe

#### Subscribe — `POST /channels/{channel_id}/subscribe`

**Auth:** Authenticated.

**Response — `201 Created`**

```json
{
  "channel_id": "019a1f2e-0000-7000-8000-000000000040",
  "user_id": "019a1f2e-0000-7000-8000-000000000001",
  "subscribed_at": "2026-12-01T12:16:46.000Z"
}
```

#### Unsubscribe — `POST /channels/{channel_id}/unsubscribe` (or `DELETE /channels/{channel_id}/subscribers/me` — TBD)

**Auth:** Authenticated; subscriber.

**Response — `204 No Content`**

### 15.6 Channel messages

Channel messages use the message endpoints (§11) on the channel's `conversation_id`. Posting permission is enforced there: a subscriber without post permission receives `403 FORBIDDEN`. Whether comments are messages in the same thread, a separate thread, or reactions is **TBD** (§28, Q5).

---

## 16. Calls (LiveKit / WebRTC)

Voice/video media is **WebRTC via LiveKit**. The BlablaX API handles call signalling, membership and token issuance only; it does not relay media. LiveKit room/token details are issued by the API; clients connect to LiveKit directly with the issued token.

Base path: `/calls`.

### 16.1 Call object (shared shape)

```json
{
  "id": "019a1f2e-0000-7000-8000-000000000050",
  "conversation_id": "019a1f2e-0000-7000-8000-000000000010",
  "type": "voice",
  "status": "ringing",
  "created_by": "019a1f2e-0000-7000-8000-000000000001",
  "participants": [
    { "user_id": "019a1f2e-0000-7000-8000-000000000001", "status": "joined", "joined_at": "2026-12-01T12:16:46.000Z" }
  ],
  "livekit_room": "call-019a1f2e-0000-7000-8000-000000000050 (illustrative)",
  "started_at": "2026-12-01T12:16:46.000Z",
  "ended_at": null
}
```

| Field | Notes |
|---|---|
| `type` | Enum: `voice`, `video`. |
| `status` | Enum: `ringing`, `active`, `ended`, `missed`, `declined` (TBD — full lifecycle in §28, Q7). |
| `livekit_room` | LiveKit room name. Illustrative; the real naming scheme is implementation-defined. |

### 16.2 Create a call — `POST /calls`

**Auth:** Authenticated; participant in the conversation.

**Request**

```json
{
  "conversation_id": "019a1f2e-0000-7000-8000-000000000010",
  "type": "video"
}
```

**Response — `201 Created`**: the call object (§16.1) with `status: "ringing"`.

**Notes**

- Creating a call notifies other participants (WebSocket `call.incoming`, §23.5, and push). Ringing timeout / auto-missed behaviour is TBD (§28, Q7).
- Group-call participant limits and plan gating are TBD.

### 16.3 Get a call — `GET /calls/{call_id}`

**Auth:** Authenticated; participant in the call's conversation.

**Response — `200 OK`**: the call object (§16.1).

### 16.4 Join a call / get a LiveKit token — `POST /calls/{call_id}/join`

**Auth:** Authenticated; participant in the call's conversation.

**Request**

```json
{
  "display_name": "Ibrahim"
}
```

**Response — `200 OK`**

```json
{
  "call_id": "019a1f2e-0000-7000-8000-000000000050",
  "livekit_token": "eyJhbGciOi... (illustrative; LiveKit access token)",
  "livekit_url": "wss://livekit.blablax.example (illustrative; placeholder host, not a live service)",
  "livekit_room": "call-019a1f2e-0000-7000-8000-000000000050 (illustrative)",
  "expires_in": 3600
}
```

**Notes**

- The LiveKit token is short-lived and scoped to this room and this participant. It must not be shared or logged. `expires_in` is illustrative (exact value TBD).
- `livekit_url` is a placeholder host in this document, not a live service.
- Joining an ended call: `409 CONFLICT`. Joining a call in a conversation the caller is not part of: `404 NOT_FOUND`.

### 16.5 Leave a call — `POST /calls/{call_id}/leave`

**Auth:** Authenticated; participant.

**Request** — empty body `{}`.

**Response — `200 OK`**: the updated call object (§16.1), or `204 No Content` — TBD; clients must handle both.

**Notes**

- Leaving as the last participant ends the call (`status: "ended"`, `ended_at` set). Whether the call ends immediately or after a grace period is TBD.
- The client must also leave the LiveKit room itself; the API call alone does not disconnect media.

### 16.6 End a call — `POST /calls/{call_id}/end`

**Auth:** Authenticated; call creator or conversation owner/admin (TBD).

**Response — `200 OK`**: the updated call object with `status: "ended"`.

### 16.7 Call history — `GET /calls?conversation_id={id}`

**Auth:** Authenticated; participant. Cursor pagination; newest-first.

**Response — `200 OK`**: paginated list of call objects (§16.1).

### 16.8 Call signalling over WebSocket

Call invitations, accept/decline, join/leave and end are also delivered as WebSocket events (§23.5: `call.incoming`, `call.accepted`, `call.declined`, `call.ended`, `call.participant_joined`, `call.participant_left`). The REST endpoints above are the source of truth for call state; WebSocket events are notifications. Whether in-call signalling (mute, camera on/off, screen share) goes over the WebSocket or over LiveKit data channels is **TBD** (§28, Q7).

---

## 17. Notifications

Base path: `/notifications`. This section covers the API-visible surface: listing notifications, preferences, and push-device registration. Actual push delivery is via **FCM + APNs**; the push provider's delivery status is not exposed in v0.1 beyond the webhook outline in §25.

### 17.1 List notifications — `GET /notifications`

**Auth:** Authenticated. Cursor pagination; newest-first.

**Response — `200 OK`**

```json
{
  "data": [
    {
      "id": "019a1f2e-0000-7000-8000-000000000060",
      "type": "message",
      "title": "Friend",
      "body": "Hello, BlablaX.",
      "data": { "conversation_id": "019a1f2e-0000-7000-8000-000000000010", "message_id": "019a1f2e-0000-7000-8000-000000000011" },
      "read": false,
      "created_at": "2026-12-01T12:16:46.000Z"
    }
  ],
  "pagination": { "next_cursor": null, "has_more": false }
}
```

**Notes**

- `type` enum is TBD; intended values include `message`, `call`, `mention`, `group_invite`, `system`, `billing`, `ai` — not final.
- For E2EE messages the notification `body` must not contain plaintext. What a push notification shows for an E2EE message (generic text vs. client-decrypted content via a notification extension) is **TBD** (§28, Q4) and is a privacy decision — see `SECURITY.md`.
- Query: `?unread_only=true` (TBD).

### 17.2 Mark notifications read — `POST /notifications/read`

**Auth:** Authenticated.

**Request**

```json
{
  "notification_ids": ["019a1f2e-0000-7000-8000-000000000060"],
  "mark_all": false
}
```

**Response — `200 OK`**

```json
{ "marked_read": 1 }
```

### 17.3 Register a push device — `POST /notifications/devices`

**Auth:** Authenticated.

**Request**

```json
{
  "device_id": "019a1f2e-0000-7000-8000-000000000003",
  "platform": "ios",
  "push_token": "apns-or-fcm-token (illustrative; opaque)",
  "provider": "apns"
}
```

| Field | Notes |
|---|---|
| `provider` | Enum: `fcm`, `apns`. Must match `platform` (`ios` → `apns`, `android` → `fcm` — TBD whether web/desktop are supported). |
| `push_token` | The FCM/APNs device token. Treat as a secret; never log it, never return it in a response. |

**Response — `201 Created`**

```json
{
  "device_id": "019a1f2e-0000-7000-8000-000000000003",
  "platform": "ios",
  "provider": "apns",
  "registered_at": "2026-12-01T12:16:46.000Z"
}
```

**Notes**

- Re-registering the same `device_id` with a new token updates the token (upsert). The response never echoes the token.
- A device token that the provider reports as invalid/expired must be removed server-side; the client re-registers on next launch.
- **Token storage (supersedes the earlier hash-only rule):** the token is stored server-side encrypted with AES-256-GCM; the key is derived from the JWT refresh secret via HKDF/SHA-256 with the domain-separation label `blablax-push-token-v1` (no extra secret to configure). Tokens are decrypted only transiently at send time and are never returned or logged. Rotating the JWT refresh secret makes stored tokens undecryptable — affected devices re-register on next launch.
- **Production trigger:** a new message pushes to each recipient's registered devices (never the sender's). E2EE conversations get the generic body "New message"; non-E2EE messages get the sender's display name plus a truncated preview (max 120 chars). The recipient's `messages` toggle and quiet hours are respected; a push failure never fails message delivery.

### 17.4 Unregister a push device — `DELETE /notifications/devices/{device_id}`

**Auth:** Authenticated; owner of the device.

**Response — `204 No Content`**

### 17.5 Notification preferences — `GET /notifications/preferences`, `PATCH /notifications/preferences`

#### Get — `GET /notifications/preferences`

**Auth:** Authenticated.

**Response — `200 OK`**

```json
{
  "messages": true,
  "calls": true,
  "mentions": true,
  "groups": true,
  "channels": true,
  "marketing": false,
  "quiet_hours": { "enabled": false, "start": "22:00", "end": "08:00", "timezone": "UTC" }
}
```

#### Update — `PATCH /notifications/preferences`

**Auth:** Authenticated.

**Request** — any subset of the fields above.

**Response — `200 OK`**: the updated preferences object.

**Notes**

- Whether `quiet_hours.timezone` is a free-form IANA string and how it interacts with the user's timezone is TBD.
- Preferences are per-account in v0.1; per-conversation mute is separate (§10.6). Per-device preferences are TBD.

---

## 18. AI Gateway

Base path: `/ai`. The AI Gateway is the single entry point for AI features. It fronts multiple providers (see §22.4 for admin provider configuration) and enforces plan, quota and safety policy. **AI features are not E2EE**: text sent to the AI Gateway is processed server-side / by the provider. Clients must make this clear to users where AI is used in a conversation (see `SECURITY.md` / `PRD.md`).

### 18.1 List models — `GET /ai/models`

**Auth:** Authenticated.

**Response — `200 OK`**

```json
{
  "data": [
    {
      "id": "blablax-chat-1 (illustrative model id)",
      "provider": "openai-compatible (illustrative)",
      "display_name": "BlablaX Chat 1",
      "description": "General chat model.",
      "capabilities": ["text", "streaming"],
      "context_window_tokens": 128000,
      "max_output_tokens": 4096,
      "requires_plan": "plus",
      "enabled": true
    }
  ],
  "pagination": { "next_cursor": null, "has_more": false }
}
```

**Notes**

- Model IDs, providers, capabilities and context windows in this example are **illustrative only**. The real model catalogue is configured by an admin (§22.4) and is not fixed in this specification. No real provider or model is claimed to be integrated.
- `requires_plan` is the minimum plan for the model; a caller on a lower plan receives `403 PLAN_REQUIRED` when using it (§18.2).
- `capabilities` values are TBD; intended values include `text`, `streaming`, `vision`, `tools`, `reasoning` — not final.

### 18.2 Chat completions — `POST /ai/chat/completions`

**Auth:** Authenticated. Plan- and quota-gated.

**Request (non-streaming)**

```json
{
  "model": "blablax-chat-1 (illustrative model id)",
  "messages": [
    { "role": "system", "content": "You are a helpful assistant." },
    { "role": "user", "content": "Summarise this conversation." }
  ],
  "conversation_id": "019a1f2e-0000-7000-8000-000000000010",
  "stream": false,
  "temperature": 0.7,
  "max_tokens": 1024
}
```

| Field | Required | Notes |
|---|---|---|
| `model` | Yes | Model ID from `GET /ai/models`. |
| `messages` | Yes | Array of `{role, content}`. `role` enum: `system`, `user`, `assistant`, `tool` (TBD). Content is plaintext sent to the provider. |
| `conversation_id` | No | Links the completion to a conversation for history/usage. If supplied, the caller must be a participant. |
| `stream` | No | Default `false`. `true` returns SSE (see §24). |
| `temperature` | No | 0–2 (provider-dependent; range TBD). |
| `max_tokens` | No | Maximum output tokens; capped by the model's limit and the caller's plan. |

**Response — `200 OK` (non-streaming)**

```json
{
  "id": "019a1f2e-0000-7000-8000-000000000070",
  "model": "blablax-chat-1 (illustrative model id)",
  "choices": [
    {
      "index": 0,
      "message": { "role": "assistant", "content": "Here is a summary... (illustrative)" },
      "finish_reason": "stop"
    }
  ],
  "usage": {
    "prompt_tokens": 120,
    "completion_tokens": 80,
    "total_tokens": 200
  },
  "created_at": "2026-12-01T12:16:46.000Z"
}
```

**Notes**

- `finish_reason` values are TBD; intended: `stop`, `length`, `content_filter`, `error` — not final.
- Errors: unknown model `404 NOT_FOUND`; plan-gated model `403 PLAN_REQUIRED`; quota exhausted `429 RATE_LIMITED` (with code `RATE_LIMITED` — a distinct quota-exhausted code is TBD); provider failure `502 UPSTREAM_ERROR`; content filtered `422` (TBD).
- The response is **not** stored as a message unless the client creates one (see §18.4 / §28, Q11). Whether the gateway auto-persists AI turns into the conversation is TBD.
- Tool/function calling, vision input and structured output are **not specified in v0.1** (see §28, Q11).

**Response — streaming (`stream: true`)**: SSE, see §24. The HTTP status is `200` with `Content-Type: text/event-stream`.

### 18.3 AI usage — `GET /ai/usage`

**Auth:** Authenticated.

**Query parameters:** `from` / `to` (ISO 8601 dates, optional), `cursor`, `limit`.

**Response — `200 OK`**

```json
{
  "period": { "from": "2026-12-01T00:00:00.000Z", "to": "2026-12-31T23:59:59.000Z" },
  "plan": "free",
  "quota": {
    "tokens_allowed": 100000,
    "tokens_used": 12500,
    "tokens_remaining": 87500,
    "requests_allowed": 1000,
    "requests_used": 42,
    "requests_remaining": 958
  },
  "data": [
    {
      "date": "2026-12-01",
      "model": "blablax-chat-1 (illustrative model id)",
      "prompt_tokens": 120,
      "completion_tokens": 80,
      "total_tokens": 200,
      "requests": 1
    }
  ],
  "pagination": { "next_cursor": null, "has_more": false }
}
```

**Notes**

- The numbers in this example are **illustrative only**; no quota values are fixed in this specification. Quotas are per-plan and are configuration, not part of v0.1.
- Whether usage is per-account, per-workspace (Business/Enterprise) or both is TBD (§28, Q11).

### 18.4 AI in a conversation — sending an AI reply as a message

There is no separate "send AI message" endpoint in v0.1. The intended flow is: call `POST /ai/chat/completions` (with `conversation_id`), then send the assistant's text as a normal message via `POST /conversations/{id}/messages` with `type: "ai"` — if that type is adopted (TBD, §28, Q4/Q11). Do not assume an AI message is automatically created by the gateway.

### 18.5 AI image generation — `POST /ai/image/generate`

**Auth:** Authenticated (JWT). No extra plan gate: free for all plans, limited by the daily quota below.

**Provider:** Pollinations anonymous tier (`GET https://image.pollinations.ai/prompt/{prompt}?model=flux`, no API key, no signup). The anonymous tier is capacity-limited and intermittently answers 503 ("Classic API is at its limit") — the backend surfaces that as an honest `502`, never a fake or placeholder image. The requested model is `flux`; Pollinations may serve a fallback model on the free tier — the response never claims a specific model.

**Request**

```json
{
  "prompt": "a blue dolphin jumping over waves at sunset",
  "size": "1024x1024"
}
```

| Field | Required | Description |
|---|---|---|
| `prompt` | Yes | User-supplied prompt only, 1–1000 characters after trimming. Prompts are never taken from other messages, AI replies or stored data. |
| `size` | No | `"1024x1024"` (default, square), `"768x1152"` (portrait) or `"1152x768"` (landscape). Any other value is `400`. |

**Response — `200 OK`**

```json
{
  "mediaId": "3f8a…",
  "mediaUrl": "https://…presigned-GET…"
}
```

- `mediaId` is the B2 media asset id (table `media_assets`, same flow as the presign/complete upload flow — the image bytes are downloaded server-side and stored with `MediaService.storeBytes`). It is the permanent reference: the app sends the image into a chat as a NORMAL image message via `POST /conversations/{id}/messages` with `type: "image"` and this `mediaId`, so it renders, forwards and views like any image. The Pollinations URL is never stored or returned as a reference.
- `mediaUrl` is a presigned GET URL (15-minute TTL, same as `GET /media/:id/url`) for preview only. If it expires, the app resolves a fresh URL from `mediaId` instead of showing a broken image.

**Quota — 10 images / user / UTC calendar day**

- Enforced server-side: generations are counted from the `ai_image_generations` table (migration 009; Postgres when `DATABASE_URL` is set, in-memory otherwise), counting rows with `created_at >=` start of the current UTC day.
- Only a SUCCESSFUL generation (image stored in B2) is recorded and consumes quota. A validation failure, a Pollinations failure/timeout, or a storage failure consumes nothing, so the user can retry.
- Quota hit: `429` with `{"message": "Daily image generation limit reached (10/10 images used today). Try again tomorrow."}`.

**Errors**

| Status | Meaning |
|---|---|
| `400` | Empty prompt, prompt over 1000 chars, or unknown `size`. |
| `401` | Missing/invalid JWT. |
| `429` | Daily quota exhausted (see above). |
| `502` | Pollinations failed, timed out (60 s), returned no image, or storage failed. The message says what happened (e.g. `Image generation is temporarily unavailable (provider returned 503). The provider says to retry after a few seconds. Please try again.`); the client shows it and lets the user retry. |

**Notes**

- No video generation in this round: video needs a free API key from the user first, so there is no video button and no video endpoint.
- Generation can take tens of seconds (model inference); clients show a progress state and keep the request alive for the full 60 s timeout.
- Two concurrent requests can both pass the quota check before either records (check-then-record, no serialised transaction) — the daily count may exceed 10 by the number of in-flight requests. Accepted for v0.1; a serialised count is a follow-up if abuse appears.

---

## 19. Agents

Base path: `/ai/agents` (renamed 2026-12-08 from `/agents` — the app calls `/ai/agents*`; the old bare prefix is gone). An agent is a configured AI assistant (system prompt, model, tools/permissions) that a user can run in a conversation or standalone. Agents are distinct from the raw chat-completions endpoint (§18.2).

### 19.1 Agent object (shared shape)

```json
{
  "id": "019a1f2e-0000-7000-8000-000000000080",
  "name": "Meeting notes",
  "description": "Turns a conversation into meeting notes.",
  "model": "blablax-chat-1 (illustrative model id)",
  "system_prompt": "You summarise meetings... (illustrative)",
  "owner_id": "019a1f2e-0000-7000-8000-000000000001",
  "visibility": "private",
  "enabled": true,
  "created_at": "2026-12-01T12:16:46.000Z",
  "updated_at": "2026-12-01T12:16:46.000Z"
}
```

| Field | Notes |
|---|---|
| `visibility` | Enum: `private`, `shared`, `public` (TBD — whether shared/public agents exist in v0.1 is an open question, §28, Q12). |
| `enabled` | Whether the agent may be run. Disabling does not delete history. |
| `system_prompt` | The agent's instructions. Length limit TBD (§26.3). |

### 19.2 List agents — `GET /ai/agents`

**Auth:** Authenticated. Cursor pagination. Query: `?owner=me|all` (TBD), `?enabled=true|false`.

**Response — `200 OK`**: paginated list of agent objects (§19.1).

### 19.3 Get an agent — `GET /ai/agents/{agent_id}`

**Auth:** Authenticated; owner, or a user with access via `visibility` (TBD).

**Response — `200 OK`**: the agent object.

### 19.4 Create an agent — `POST /ai/agents`

**Auth:** Authenticated. Plan-gated: agent creation may require a paid plan — TBD.

**Request**

```json
{
  "name": "Meeting notes",
  "description": "Turns a conversation into meeting notes.",
  "model": "blablax-chat-1 (illustrative model id)",
  "system_prompt": "You summarise meetings... (illustrative)",
  "visibility": "private"
}
```

**Response — `201 Created`**: the agent object (§19.1).

### 19.5 Update an agent — `PATCH /ai/agents/{agent_id}`

**Auth:** Authenticated; owner only (admin update is TBD).

**Request** — any subset of `name`, `description`, `model`, `system_prompt`, `visibility`.

**Response — `200 OK`**: the updated agent object.

### 19.6 Enable / disable an agent — `POST /ai/agents/{agent_id}/enable`, `POST /ai/agents/{agent_id}/disable`

**Auth:** Authenticated; owner only.

**Request** — empty body `{}`.

**Response — `200 OK`**: the updated agent object (with `enabled: true` / `false`).

**Notes**

- Whether enable/disable is two endpoints or a single `PATCH` with `enabled` is a style decision; v0.1 specifies both explicit endpoints *and* allows `enabled` in `PATCH /ai/agents/{id}` (§19.5). At implementation time one canonical form should be chosen and the other removed or marked deprecated — see §28, Q12.

### 19.7 Run an agent — `POST /ai/agents/{agent_id}/run`

**Auth:** Authenticated; owner or a user with access (TBD). Plan- and quota-gated (same quota as §18.3 — TBD whether agent runs share the chat quota).

**Request**

```json
{
  "input": "Summarise the last 20 messages.",
  "conversation_id": "019a1f2e-0000-7000-8000-000000000010",
  "stream": false
}
```

**Response — `200 OK` (non-streaming)**

```json
{
  "run_id": "019a1f2e-0000-7000-8000-000000000081",
  "agent_id": "019a1f2e-0000-7000-8000-000000000080",
  "status": "completed",
  "output": "Summary... (illustrative)",
  "usage": { "prompt_tokens": 300, "completion_tokens": 150, "total_tokens": 450 },
  "created_at": "2026-12-01T12:16:46.000Z",
  "completed_at": "2026-12-01T12:16:50.000Z"
}
```

**Response — streaming (`stream: true`)**: SSE, same event format as §24, with `run_id` included in the metadata event (TBD).

**Notes**

- Running a disabled agent: `403 FORBIDDEN` (or `409 CONFLICT` — TBD).
- Long-running agents: whether runs are synchronous (as above) or asynchronous (return `202 Accepted` with a `run_id` to poll) is **TBD** (§28, Q12). Clients must handle a `202` with a run object whose `status` is `queued` / `running`.
- Agent tool use (whether an agent may call tools, send messages, or act on the user's behalf) is **not specified in v0.1** and is an open question (§28, Q12). Do not assume an agent can act beyond returning text.

### 19.8 Agent run history — `GET /ai/agents/{agent_id}/runs`

**Auth:** Authenticated; owner (or runner — TBD). Cursor pagination; newest-first.

**Response — `200 OK`**

```json
{
  "data": [
    {
      "run_id": "019a1f2e-0000-7000-8000-000000000081",
      "agent_id": "019a1f2e-0000-7000-8000-000000000080",
      "status": "completed",
      "input": "Summarise the last 20 messages.",
      "output": "Summary... (illustrative)",
      "usage": { "prompt_tokens": 300, "completion_tokens": 150, "total_tokens": 450 },
      "created_at": "2026-12-01T12:16:46.000Z",
      "completed_at": "2026-12-01T12:16:50.000Z"
    }
  ],
  "pagination": { "next_cursor": null, "has_more": false }
}
```

**Notes**

- Retention of run history (how long runs and their inputs/outputs are kept) is TBD (§28, Q12).
- `GET /ai/agents/{agent_id}/runs/{run_id}` (single run) is TBD — whether it exists is an open question.

### 19.9 Delete an agent — `DELETE /ai/agents/{agent_id}`

**Auth:** Authenticated; owner only.

**Response — `204 No Content`**

**Notes**

- Deleting an agent does not delete its run history unless stated at implementation time — TBD.

---

## 20. Workflows / automation

Base path: `/workflows`. A workflow is a user-defined automation: a trigger (e.g. "new message in conversation X", "keyword mentioned") plus one or more actions (e.g. "reply with AI summary", "send a notification", "add a label"). **Workflows are a design surface in v0.1; the trigger/action catalogue is not fixed.**

### 20.1 Workflow object (shared shape)

```json
{
  "id": "019a1f2e-0000-7000-8000-000000000090",
  "name": "Summarise long threads",
  "description": "When a thread passes 20 messages, post an AI summary.",
  "owner_id": "019a1f2e-0000-7000-8000-000000000001",
  "trigger": { "type": "message_count", "conversation_id": "019a1f2e-0000-7000-8000-000000000010", "threshold": 20 },
  "actions": [
    { "type": "ai_summary", "agent_id": "019a1f2e-0000-7000-8000-000000000080" }
  ],
  "enabled": true,
  "created_at": "2026-12-01T12:16:46.000Z",
  "updated_at": "2026-12-01T12:16:46.000Z"
}
```

**Notes**

- `trigger.type` and `actions[].type` enums are **not fixed in v0.1**. The example values (`message_count`, `ai_summary`) are illustrative of the shape only. The full catalogue, its validation rules, and its security review (what an action may do on the user's behalf) are open questions (§28, Q13).
- A workflow that sends messages or calls AI consumes the caller's quota and is subject to the same plan limits.

### 20.2 List workflows — `GET /workflows`

**Auth:** Authenticated; owner only. Cursor pagination.

**Response — `200 OK`**: paginated list of workflow objects (§20.1).

### 20.3 Get a workflow — `GET /workflows/{workflow_id}`

**Auth:** Authenticated; owner only.

**Response — `200 OK`**: the workflow object.

### 20.4 Create a workflow — `POST /workflows`

**Auth:** Authenticated. Plan-gated — TBD.

**Request** — the workflow object minus server-assigned fields (`id`, `owner_id`, `created_at`, `updated_at`).

**Response — `201 Created`**: the workflow object.

**Notes**

- Invalid trigger/action types: `400 VALIDATION_ERROR` with field-level `details`.
- Whether a workflow is validated by dry-running it at creation is TBD.

### 20.5 Update a workflow — `PATCH /workflows/{workflow_id}`

**Auth:** Authenticated; owner only.

**Response — `200 OK`**: the updated workflow object.

### 20.6 Enable / disable a workflow — `POST /workflows/{workflow_id}/enable`, `POST /workflows/{workflow_id}/disable`

**Auth:** Authenticated; owner only.

**Response — `200 OK`**: the updated workflow object.

### 20.7 Delete a workflow — `DELETE /workflows/{workflow_id}`

**Auth:** Authenticated; owner only.

**Response — `204 No Content`**

### 20.8 Workflow runs — `GET /workflows/{workflow_id}/runs`

**Auth:** Authenticated; owner only. Cursor pagination; newest-first.

**Response — `200 OK`**

```json
{
  "data": [
    {
      "run_id": "019a1f2e-0000-7000-8000-000000000091",
      "workflow_id": "019a1f2e-0000-7000-8000-000000000090",
      "status": "completed",
      "triggered_at": "2026-12-01T12:16:46.000Z",
      "completed_at": "2026-12-01T12:16:50.000Z",
      "error": null
    }
  ],
  "pagination": { "next_cursor": null, "has_more": false }
}
```

**Notes**

- `status` enum TBD; intended: `completed`, `failed`, `skipped`, `running` — not final.
- Run retention is TBD. Whether a failed run retries automatically is TBD.

---

## 21. Subscriptions and billing

Base path: `/billing`. **Payment is handled by an external provider. No card data is sent to, stored by, or returned from the BlablaX API.** The external provider's identity, its checkout flow, and its webhook contract are not fixed in this specification (see §25 and §28, Q14).

Plans: **Free / Plus / Pro / Business / Enterprise**. No prices are stated in this specification.

### 21.1 List plans — `GET /billing/plans`

**Auth:** Authenticated (or public — TBD; the example assumes authenticated).

**Response — `200 OK`**

```json
{
  "data": [
    {
      "id": "free",
      "name": "Free",
      "description": "Core messaging.",
      "features": ["1:1 messaging", "group messaging"],
      "limits": { "max_group_members": 50, "ai_tokens_per_month": 10000, "max_file_size_mb": 25 }
    },
    {
      "id": "plus",
      "name": "Plus",
      "description": "More AI and larger groups.",
      "features": ["1:1 messaging", "group messaging", "AI chat"],
      "limits": { "max_group_members": 200, "ai_tokens_per_month": 100000, "max_file_size_mb": 100 }
    }
  ]
}
```

**Notes**

- The plan IDs, feature lists and limit numbers in this example are **illustrative only**. No price, limit or feature set is fixed in v0.1. The real plan catalogue is commercial configuration.
- No `price` field appears in this specification by design. If a price is added later it must be added as a new field with its currency, billing interval and tax treatment stated — it must not be inferred from this document.
- `limits` keys are illustrative; the final limit schema is TBD (§28, Q14).

### 21.2 Get current subscription — `GET /billing/subscription`

**Auth:** Authenticated.

**Response — `200 OK`**

```json
{
  "plan": "free",
  "status": "active",
  "current_period_start": "2026-12-01T00:00:00.000Z",
  "current_period_end": "2026-12-31T23:59:59.000Z",
  "cancel_at_period_end": false,
  "provider_subscription_id": "sub_... (illustrative; opaque external id)"
}
```

**Notes**

- `status` enum TBD; intended: `active`, `trialing`, `past_due`, `cancelled`, `incomplete` — not final.
- `provider_subscription_id` is an opaque external identifier; it is not a card reference and must not be used to charge anything from the client.

### 21.3 Subscribe / change plan — `POST /billing/subscribe`

**Auth:** Authenticated.

**Request**

```json
{
  "plan": "plus",
  "billing_interval": "monthly",
  "success_url": "https://app.blablax.example/billing/success (illustrative)",
  "cancel_url": "https://app.blablax.example/billing/cancel (illustrative)"
}
```

**Response — `200 OK` (or `201 Created` — TBD)**

```json
{
  "checkout_url": "https://checkout.provider.example/session/... (illustrative; external provider URL)",
  "provider_session_id": "cs_... (illustrative; opaque external id)",
  "expires_at": "2026-12-01T12:46:46.000Z"
}
```

**Notes**

- This endpoint **does not take card data**. It creates a checkout session with the external provider and returns the provider's checkout URL. The user completes payment on the provider's page. The subscription becomes active when the provider confirms it via webhook (§25).
- `success_url` / `cancel_url` are client-supplied redirect targets; they must be validated against an allow-list (see §26.2).
- Changing plan (upgrade/downgrade), proration and trial handling are provider behaviour and are **not** specified here.
- Downgrading to `free` may be a separate `POST /billing/subscription/cancel` — TBD (§28, Q14).

### 21.4 Cancel subscription — `POST /billing/subscription/cancel`

**Auth:** Authenticated.

**Request**

```json
{
  "cancel_at_period_end": true,
  "reason": "No longer needed."
}
```

**Response — `200 OK`**: the updated subscription object (§21.2).

**Notes**

- `cancel_at_period_end: true` keeps access until the period ends; `false` (immediate cancel) may not be supported — TBD.
- Whether cancellation is effective immediately in the API or only after provider confirmation (webhook) is TBD.

### 21.5 Usage — `GET /billing/usage`

**Auth:** Authenticated.

**Query parameters:** `from` / `to` (ISO 8601, optional).

**Response — `200 OK`**

```json
{
  "period": { "from": "2026-12-01T00:00:00.000Z", "to": "2026-12-31T23:59:59.000Z" },
  "plan": "free",
  "usage": {
    "ai_tokens_used": 12500,
    "ai_tokens_allowed": 10000,
    "messages_sent": 1200,
    "storage_bytes_used": 104857600,
    "storage_bytes_allowed": 1073741824
  }
}
```

**Notes**

- The numbers are illustrative. Which usage dimensions are tracked, and whether overage blocks or merely warns, is TBD (§28, Q14).
- AI token usage here must be consistent with `GET /ai/usage` (§18.3); the two endpoints are views over the same data, not separate counters.

### 21.6 Invoices — `GET /billing/invoices`

**Auth:** Authenticated. Cursor pagination; newest-first.

**Response — `200 OK`**

```json
{
  "data": [
    {
      "id": "019a1f2e-0000-7000-8000-000000000100",
      "provider_invoice_id": "in_... (illustrative; opaque external id)",
      "status": "paid",
      "amount_due": null,
      "currency": null,
      "period_start": "2026-11-01T00:00:00.000Z",
      "period_end": "2026-11-30T23:59:59.000Z",
      "pdf_url": "https://provider.example/invoices/in_.../pdf (illustrative; external URL)",
      "created_at": "2026-12-01T12:16:46.000Z"
    }
  ],
  "pagination": { "next_cursor": null, "has_more": false }
}
```

**Notes**

- **No amounts are specified in v0.1.** `amount_due` and `currency` are shown as `null` in the example to make clear that no price is fixed here. If amounts are added later, the currency, tax treatment and minor-unit convention must be stated explicitly.
- `pdf_url` is an external provider URL (or a signed BlablaX URL — TBD). Invoice PDFs are not generated by this API in v0.1.
- `GET /billing/invoices/{invoice_id}` (single invoice) is TBD.

---

## 22. Admin

Base path: `/admin`. All endpoints require a global role as stated. Admin actions are audit-logged (§22.7). Admin endpoints are **not** available to ordinary users; a `user` or `moderator` (global) calling them receives `403 FORBIDDEN`.

### 22.1 Admin health — `GET /admin/health`

**Auth:** `admin` or `super_admin`. (A separate public/unauthenticated health endpoint, if one exists, is defined in `ARCHITECTURE.md` / `TESTING_STRATEGY.md`, not here.)

**Response — `200 OK`**

```json
{
  "status": "ok",
  "version": "v0.1 (specification version; the deployed version is TBD)",
  "database": "ok",
  "redis": "ok",
  "storage": "ok",
  "livekit": "ok",
  "checked_at": "2026-12-01T12:16:46.000Z"
}
```

**Notes**

- `status` enum TBD; intended: `ok`, `degraded`, `down` — not final. Per-dependency values are illustrative of the shape.
- This endpoint must not expose secrets, connection strings or internal hostnames.

### 22.2 Users — `GET /admin/users`, `GET /admin/users/{user_id}`, `PATCH /admin/users/{user_id}`

#### List users — `GET /admin/users`

**Auth:** `admin` or `super_admin`. Cursor pagination. Query: `?q=` (search by email/username — TBD), `?plan=`, `?role=`, `?status=` (TBD).

**Response — `200 OK`**: paginated list of admin user objects (the own-profile shape §9.1 plus `role`, `status`, `last_active_at` — exact fields TBD).

#### Get a user — `GET /admin/users/{user_id}`

**Auth:** `admin` or `super_admin`.

**Response — `200 OK`**: the admin user object.

#### Update a user — `PATCH /admin/users/{user_id}`

**Auth:** `admin` or `super_admin`. Changing another admin's role may require `super_admin` — TBD.

**Request**

```json
{
  "plan": "pro",
  "role": "moderator",
  "status": "suspended"
}
```

**Notes**

- `status` enum TBD; intended: `active`, `suspended`, `banned` — not final. Suspending/banning must revoke sessions and block login; the exact enforcement is defined in `SECURITY.md`.
- An admin must not be able to change their own role or suspend themselves (TBD — enforcement rule, not yet final).

**Response — `200 OK`**: the updated admin user object.

### 22.3 Moderation and reports — `GET /admin/reports`, `GET /admin/reports/{report_id}`, `POST /admin/reports/{report_id}/resolve`

#### List reports — `GET /admin/reports`

**Auth:** `moderator`, `admin` or `super_admin`. Cursor pagination; newest-first. Query: `?status=open|resolved|dismissed` (TBD).

**Response — `200 OK`**

```json
{
  "data": [
    {
      "id": "019a1f2e-0000-7000-8000-000000000110",
      "reporter_id": "019a1f2e-0000-7000-8000-000000000001",
      "reported_user_id": "019a1f2e-0000-7000-8000-000000000006",
      "reported_message_id": "019a1f2e-0000-7000-8000-000000000011",
      "reason": "spam",
      "details": "Repeated unsolicited messages.",
      "status": "open",
      "created_at": "2026-12-01T12:16:46.000Z"
    }
  ],
  "pagination": { "next_cursor": null, "has_more": false }
}
```

**Notes**

- `reason` enum TBD; intended: `spam`, `harassment`, `hate_speech`, `illegal_content`, `other` — not final.
- **E2EE limitation:** a report of an E2EE message cannot include server-visible plaintext. How a reporter supplies evidence (client-forwarded ciphertext / decrypted excerpt, with consent) is **TBD** and is a privacy decision — see §28, Q4 and `SECURITY.md`.
- The user-facing report endpoint (`POST /reports`) is **not specified in v0.1** — whether users report via a dedicated endpoint or via a message action is an open question (§28, Q15). Do not assume it exists.

#### Get a report — `GET /admin/reports/{report_id}`

**Auth:** `moderator`, `admin` or `super_admin`.

**Response — `200 OK`**: the report object (§22.3).

#### Resolve a report — `POST /admin/reports/{report_id}/resolve`

**Auth:** `moderator`, `admin` or `super_admin`.

**Request**

```json
{
  "outcome": "action_taken",
  "action": "message_deleted",
  "note": "Message removed for spam."
}
```

`outcome` enum TBD; intended: `action_taken`, `dismissed`, `escalated` — not final. `action` enum TBD.

**Response — `200 OK`**: the updated report object with `status: "resolved"`.

### 22.4 Providers and models — `GET /admin/providers`, `PATCH /admin/providers/{provider_id}`, `GET /admin/models`, `PATCH /admin/models/{model_id}`

**Auth:** `admin` or `super_admin`.

#### List providers — `GET /admin/providers`

**Response — `200 OK`**

```json
{
  "data": [
    {
      "id": "019a1f2e-0000-7000-8000-000000000120",
      "name": "openai-compatible (illustrative)",
      "type": "chat",
      "enabled": true,
      "has_api_key_configured": true,
      "models": ["blablax-chat-1 (illustrative model id)"]
    }
  ]
}
```

**Notes**

- Provider names and model IDs here are illustrative. No real provider is claimed to be integrated.
- **API keys are never returned by the API.** `has_api_key_configured` is a boolean only. Setting/rotating a key is a separate, TBD flow (see §28, Q15) and must use a secure channel, not a plain JSON field in this specification.

#### Update a provider — `PATCH /admin/providers/{provider_id}`

**Request**

```json
{ "enabled": false }
```

**Response — `200 OK`**: the updated provider object (without any secret).

#### Models — `GET /admin/models`, `PATCH /admin/models/{model_id}`

Same pattern as providers: list models with their `enabled`, `requires_plan` and limits; update `enabled` / `requires_plan` / limits. The exact updatable fields are TBD (§28, Q15). Model creation/deletion via API is TBD.

### 22.5 Agents (admin) — `GET /admin/agents`, `PATCH /admin/agents/{agent_id}`

**Auth:** `admin` or `super_admin`.

- `GET /admin/agents` — paginated list of all agents (including other users' private agents where the admin role permits — TBD).
- `PATCH /admin/agents/{agent_id}` — update `enabled` (disable an abusive agent) and, TBD, other fields. Disabling an agent by an admin must be audit-logged.

**Response shapes:** same agent object as §19.1.

### 22.6 Feature flags — `GET /admin/feature-flags`, `PATCH /admin/feature-flags/{flag}`

**Auth:** `admin` or `super_admin`.

#### List flags — `GET /admin/feature-flags`

**Response — `200 OK`**

```json
{
  "data": [
    {
      "key": "ai_chat",
      "enabled": true,
      "description": "AI chat completions.",
      "rollout_percent": 100,
      "updated_at": "2026-12-01T12:16:46.000Z"
    }
  ]
}
```

#### Update a flag — `PATCH /admin/feature-flags/{flag}`

**Request**

```json
{
  "enabled": false,
  "rollout_percent": 0
}
```

**Response — `200 OK`**: the updated flag object.

**Notes**

- Flag keys are not fixed in v0.1. Whether flags support per-plan / per-user targeting beyond `rollout_percent` is TBD.
- Flag changes must be audit-logged (§22.7).

### 22.7 Audit logs — `GET /admin/audit-logs`

**Auth:** `admin` or `super_admin`. Cursor pagination; newest-first. Query: `?actor_id=`, `?action=`, `?from=`, `?to=` (TBD).

**Response — `200 OK`**

```json
{
  "data": [
    {
      "id": "019a1f2e-0000-7000-8000-000000000130",
      "actor_id": "019a1f2e-0000-7000-8000-000000000001",
      "actor_role": "admin",
      "action": "user.suspended",
      "target_type": "user",
      "target_id": "019a1f2e-0000-7000-8000-000000000006",
      "metadata": { "reason": "Spam." },
      "ip_address": "203.0.113.10",
      "created_at": "2026-12-01T12:16:46.000Z"
    }
  ],
  "pagination": { "next_cursor": null, "has_more": false }
}
```

**Notes**

- `action` values are TBD; intended format is `<resource>.<verb>` (e.g. `user.suspended`, `agent.disabled`, `flag.updated`).
- Audit-log retention is TBD (see `SECURITY.md`).
- Audit logs are append-only; there is no delete/update endpoint for them in v0.1.

---

## 23. WebSocket API (Socket.IO)

Real-time delivery uses **Socket.IO 4.8**. The REST API is the source of truth for state; the WebSocket is the delivery channel for events and presence. Clients must handle the case where an event is missed (re-fetch via REST after reconnect — see §23.7).

### 23.1 Connection and authentication

- **URL (illustrative placeholder host, not a live service):** `wss://api.blablax.example` — the Socket.IO endpoint path (e.g. `/socket.io/`) and whether it shares the `/v1` prefix are **TBD** (§28, Q16). Do not hard-code a path from this document.
- **Transport:** WebSocket preferred, with polling fallback as provided by Socket.IO 4.8. The client must use the Socket.IO client library, not a raw WebSocket, unless the server's handshake is documented at implementation time.
- **Authentication:** the client sends the access token in the Socket.IO `auth` payload on connect:

```json
{
  "token": "eyJhbGciOi... (illustrative; Bearer access token, without the 'Bearer ' prefix)",
  "device_id": "019a1f2e-0000-7000-8000-000000000003"
}
```

- An invalid/expired token causes the server to reject the connection (Socket.IO `connect_error` with `UNAUTHORIZED` / `TOKEN_EXPIRED`). The client must refresh the access token (§8.3) and reconnect; it must not retry with the same expired token in a loop.
- **Namespaces:** v0.1 specifies a single default namespace (`/`). Additional namespaces (e.g. per-feature) are **not** specified and must not be assumed.

### 23.2 Rooms

The server places a connected socket into rooms. Clients do not join rooms directly in v0.1 — membership is server-managed from the authenticated user's conversations — except where an explicit join event is defined below. Room names are server-internal; clients must not construct them.

| Room (server-side concept) | Members | Purpose |
|---|---|---|
| `user:{user_id}` | The user's sockets (all devices) | Direct events: call invitations, notifications, session notices. |
| `conversation:{conversation_id}` | Participants' sockets | Message, typing, read-receipt and call events for that conversation. |
| `group:{group_id}` / `community:{community_id}` / `channel:{channel_id}` | Members/subscribers | Membership and channel events where applicable. Exact room naming is implementation-defined. |

- Joining/leaving a conversation (via REST) adds/removes the socket from the corresponding room. The client does not need to emit a join for each conversation, but it must handle being added/removed while connected.

### 23.3 Client → server events

All client→server events take a JSON payload and, where stated, an acknowledgement callback (see §23.8).

| Event | Payload | Ack | Purpose |
|---|---|---|---|
| `message.send` | `{ "conversation_id": "...", "client_message_id": "...", "type": "text", "content": { "text": "..." } }` or the E2EE form with `ciphertext` | Yes | Send a message over the socket (alternative to `POST /conversations/{id}/messages`). The server responds with the created message or an error. Whether this event exists alongside the REST endpoint or is the only send path is TBD (§28, Q16). |
| `message.read` | `{ "conversation_id": "...", "last_read_message_id": "..." }` | Yes | Mark messages read (same effect as §10.8). |
| `typing.start` | `{ "conversation_id": "..." }` | No | Caller started typing. |
| `typing.stop` | `{ "conversation_id": "..." }` | No | Caller stopped typing. |
| `presence.set` | `{ "status": "online" }` | Yes | Set presence (see §23.6). |
| `call.accept` | `{ "call_id": "..." }` | Yes | Accept an incoming call. |
| `call.decline` | `{ "call_id": "..." }` | Yes | Decline an incoming call. |
| `ping` | `{}` | Yes | Keep-alive / latency check (Socket.IO already has its own ping; this is application-level, TBD). |

**Notes**

- `message.send` over the socket and `POST /messages` must be consistent: the same validation, the same `client_message_id` dedupe, and the same created-message shape (§11.1). A client must use one path per message, not both.
- Typing events are rate-limited server-side; clients should throttle them (e.g. send `typing.start` at most once per few seconds, and `typing.stop` on send/blur/timeout — exact throttle is TBD).

### 23.4 Server → client events

| Event | Payload (illustrative) | Purpose |
|---|---|---|
| `message.new` | `{ "message": { ...message object (§11.1)... } }` | A new message in a conversation the client participates in. |
| `message.updated` | `{ "message": { ... } }` | A message was edited. |
| `message.deleted` | `{ "message_id": "...", "conversation_id": "...", "deleted_at": "...", "deleted_for": "me" }` | A message was deleted (tombstone). |
| `message.reaction` | `{ "message_id": "...", "conversation_id": "...", "reactions": [ ... ] }` | Reactions changed on a message. |
| `message.read` | `{ "conversation_id": "...", "user_id": "...", "last_read_message_id": "...", "read_at": "..." }` | Another participant marked messages read. |
| `conversation.updated` | `{ "conversation": { ...conversation object (§10.1)... } }` | Conversation metadata changed (title, mute, archive, participants). |
| `conversation.created` | `{ "conversation": { ... } }` | A new conversation the client participates in was created. |
| `typing.start` | `{ "conversation_id": "...", "user_id": "..." }` | A participant started typing. |
| `typing.stop` | `{ "conversation_id": "...", "user_id": "..." }` | A participant stopped typing. |
| `presence.updated` | `{ "user_id": "...", "status": "online", "last_seen_at": "..." }` | A contact's presence changed (see §23.6). |
| `call.incoming` | `{ "call": { ...call object (§16.1)... } }` | Incoming call invitation. |
| `call.accepted` | `{ "call_id": "...", "user_id": "..." }` | A participant accepted the call. |
| `call.declined` | `{ "call_id": "...", "user_id": "..." }` | A participant declined the call. |
| `call.ended` | `{ "call_id": "...", "ended_at": "..." }` | The call ended. |
| `call.participant_joined` | `{ "call_id": "...", "user_id": "..." }` | A participant joined the call. |
| `call.participant_left` | `{ "call_id": "...", "user_id": "..." }` | A participant left the call. |
| `notification.new` | `{ "notification": { ...notification object (§17.1)... } }` | A new notification. |
| `session.revoked` | `{ "session_id": "...", "reason": "logout_all_devices" }` | One of the user's sessions was revoked; the client should log out if it is the current session. |
| `error` | `{ "code": "...", "message": "..." }` | A server-side error for a client event (uses the error catalogue §6.3 where applicable). |

**Payload example — `message.new`**

```json
{
  "message": {
    "id": "019a1f2e-0000-7000-8000-000000000011",
    "conversation_id": "019a1f2e-0000-7000-8000-000000000010",
    "client_message_id": "019a1f2e-0000-7000-8000-000000000012",
    "sender_id": "019a1f2e-0000-7000-8000-000000000005",
    "type": "text",
    "content": { "text": "Hello, BlablaX." },
    "ciphertext": null,
    "status": "sent",
    "created_at": "2026-12-01T12:16:46.000Z"
  }
}
```

### 23.5 Presence and typing — detailed rules

**Presence**

- `status` enum TBD; intended: `online`, `offline`, `away` — not final. `last_seen_at` is the last time the user was seen online.
- Presence is derived from socket connections: a user with at least one connected socket is `online` (subject to a grace/disconnect window — TBD).
- Presence is visible to contacts / conversation participants only (exact visibility rule TBD, §28, Q3/Q16). Presence must respect blocks.
- Clients should not poll presence over REST; they receive `presence.updated` over the socket.

**Typing**

- `typing.start` / `typing.stop` are broadcast only to other participants in the conversation, not back to the sender.
- The server expires a typing indicator after a timeout (e.g. a few seconds — TBD) even if `typing.stop` is not received.
- Typing indicators are not persisted.

### 23.6 Reconnect and resume

- Socket.IO handles reconnection with backoff. On reconnect the client must re-authenticate with a **fresh** access token (refresh first if the token is expired or near expiry).
- **Resume:** v0.1 does **not** specify a server-side event replay / resume cursor. After reconnecting, the client must re-fetch any state it may have missed via REST (conversations list, messages since the last known `message_id` / `created_at`, notifications). Whether a resume token / missed-event replay is added later is an open question (§28, Q16).
- The client must dedupe events by `message.id` / `client_message_id` — the same message may arrive via REST and via the socket, or twice after a reconnect.
- On reconnect the server re-evaluates room membership from current data; a client removed from a conversation while offline will not receive its events after reconnecting.

### 23.7 Ordering

- Messages within a conversation are ordered by the server-assigned `created_at` and, where available, a server sequence number (`server_seq` — TBD whether exposed). Clients must sort by the server's ordering, not by arrival order or device clock.
- Events for the same message (e.g. `message.new` then `message.updated`) must be applied in server order; out-of-order delivery must be handled by comparing `updated_at` / version where available. The exact ordering guarantee (per-conversation FIFO) is TBD (§28, Q16).

### 23.8 Acknowledgement semantics

- Events marked "Ack: Yes" in §23.3 expect a Socket.IO acknowledgement callback. The ack payload is either `{ "ok": true, ... }` (with the created/updated resource) or `{ "ok": false, "error": { "code": "...", "message": "..." } }` using the error catalogue (§6.3).
- If the client does not receive an ack within a timeout (client-chosen, e.g. 10 seconds — TBD), it should treat the operation as unknown: re-fetch state via REST rather than assuming success or failure, and must not blindly retry a send with the same `client_message_id` without checking for the existing message first (dedupe, §11.3).
- Events marked "Ack: No" have no acknowledgement; the client must not wait for one.

### 23.9 WebSocket limits and abuse

- One user may hold a bounded number of concurrent socket connections (limit TBD). Exceeding it may cause the oldest connection to be closed.
- Typing and `message.send` events are rate-limited; exceeding the limit returns an `error` event with code `RATE_LIMITED` and may close the connection on repeated abuse (TBD).
- The server may close a connection with a `connect_error` / disconnect reason for authentication failure, policy violation, or maintenance. Clients must surface this to the user where appropriate and must not reconnect in a tight loop.

---

## 24. AI streaming (SSE)

Applies to `POST /ai/chat/completions` with `stream: true` (§18.2) and to agent runs with `stream: true` (§19.7).

### 24.1 Transport

- HTTP `200 OK`, `Content-Type: text/event-stream`, `Cache-Control: no-cache`, `Connection: keep-alive`.
- Each SSE message is `data: <json>\n\n`. The JSON payload shape is defined below. Comments (`: ...`) and `event:` fields may be used by the server; clients must parse `data:` lines and ignore lines they do not understand.
- The stream ends with a `done` event (see §24.2). The server then closes the connection. The client must not assume the stream stays open after `done`.

### 24.2 Event format

**Token / delta event**

```text
data: {"type": "token", "id": "019a1f2e-0000-7000-8000-000000000070", "delta": "Here is ", "index": 0}
```

**Metadata event (sent first, TBD whether always sent)**

```text
data: {"type": "metadata", "id": "019a1f2e-0000-7000-8000-000000000070", "model": "blablax-chat-1 (illustrative model id)", "run_id": "019a1f2e-0000-7000-8000-000000000081"}
```

**Usage event (sent before `done`)**

```text
data: {"type": "usage", "id": "019a1f2e-0000-7000-8000-000000000070", "usage": {"prompt_tokens": 120, "completion_tokens": 80, "total_tokens": 200}}
```

**Done event**

```text
data: {"type": "done", "id": "019a1f2e-0000-7000-8000-000000000070", "finish_reason": "stop"}
```

**Error event**

```text
data: {"type": "error", "id": "019a1f2e-0000-7000-8000-000000000070", "error": {"code": "UPSTREAM_ERROR", "message": "The AI provider failed."}}
```

| Event `type` | Notes |
|---|---|
| `metadata` | Optional first event. Carries `id`, `model`, and `run_id` for agent runs. |
| `token` | A content delta. `delta` is a string fragment; the client concatenates fragments in order to build the full text. `index` is the choice index (for multi-choice streams — TBD whether supported). |
| `usage` | Token usage for the completed generation. Sent once, before `done`. Usage counting for a cancelled stream is TBD. |
| `done` | Terminal event. `finish_reason` uses the same values as §18.2 (TBD). |
| `error` | Terminal event. `error.code` uses the catalogue (§6.3). After an `error` event the server closes the stream. |

### 24.3 Token usage events

- Usage is reported once per stream via the `usage` event, not per token. Clients must not estimate cost/quota from token events alone.
- If the stream is cancelled by the client (§24.4), a `usage` event may or may not be sent; the server's authoritative usage is available via `GET /ai/usage` (§18.3) after the fact.

### 24.4 Error and cancel handling

- **Client cancel:** the client aborts the HTTP request (e.g. `AbortController`). The server should stop generation and record partial usage. Whether partial output is persisted as a message is TBD (§28, Q11).
- **Server error mid-stream:** the server sends an `error` event (see §24.2) and closes the stream. The HTTP status is already `200` at that point, so the error is carried in the event, not in the status. Clients must handle `error` events after a successful HTTP start.
- **Provider failure:** `UPSTREAM_ERROR` (`502` semantics, carried as an SSE `error` event). The client may retry the whole request with a new idempotency key; it must not resume mid-stream.
- **Quota exceeded mid-stream:** `RATE_LIMITED` as an SSE `error` event (TBD — the exact code for quota exhaustion is an open question, §28, Q11).
- **Content filtered:** `finish_reason: "content_filter"` in the `done` event, or an `error` event — TBD (§28, Q11). Clients must handle both.

### 24.5 Streaming limits

- Maximum stream duration, maximum output tokens per stream, and concurrent streams per user are **TBD** (deployment configuration). Exceeding them ends the stream with an `error` event.
- Clients must render token deltas incrementally and must handle a stream that ends without a `done` event (network drop) by treating the output as incomplete and re-fetching state via REST where applicable.

---

## 25. Webhooks — design outline only

> **This section is a design outline only.** No webhook endpoint, secret, or payload in this section is claimed to exist, to be implemented, or to have been tested. Webhook consumers, retry policy and payload schemas are to be finalised at implementation time.

### 25.1 Principles

- Webhooks are **outbound** from BlablaX to a configured external system (billing provider → BlablaX is inbound; see §25.2). BlablaX does not accept arbitrary inbound webhooks from clients.
- Every webhook request must be **signed** so the receiver can verify it came from BlablaX (or, for inbound billing webhooks, from the provider). Signature verification is mandatory, not optional.
- Webhook payloads must not contain E2EE plaintext, message content, or secrets. They carry identifiers, status changes and metadata only.

### 25.2 Billing provider webhooks (inbound to BlablaX)

- The external billing provider notifies BlablaX of subscription lifecycle events (e.g. subscription created/updated/cancelled, payment succeeded/failed, invoice issued).
- **Endpoint:** TBD (not a `/v1` client endpoint; it is a provider-facing route). Do not call any path in this document for billing webhooks.
- **Signature verification:** the provider's signature scheme (e.g. HMAC with a provider-issued signing secret, or the provider's standard webhook signature header) must be verified before the event is processed. Unverified requests are rejected. The exact header, algorithm and secret storage are TBD at implementation time with the chosen provider.
- **Idempotency:** provider events may be delivered more than once; BlablaX must dedupe by the provider's event ID.
- **Effect:** a verified billing event updates the subscription state visible via `GET /billing/subscription` (§21.2). The API must not trust a client-supplied claim that payment succeeded.

### 25.3 Push-delivery webhooks / provider callbacks (outline)

- FCM/APNs delivery feedback (e.g. invalid/expired device tokens, delivery failures) is handled via the push providers' feedback mechanisms. Whether this is exposed as a webhook, a polling job, or a provider SDK callback is **TBD**.
- No push-delivery webhook is specified for clients in v0.1. Clients learn about delivery only indirectly (e.g. a device token stops receiving pushes and must re-register, §17.3).

### 25.4 Future / out-of-scope webhooks

- Whether BlablaX offers outbound webhooks to *users'* own systems (e.g. "notify my server on new message") is **not** specified in v0.1 and is an open question (§28, Q17). Do not assume such a feature exists.

---

## 26. Security, validation and upload limits

This section states the API-level security rules. The full security design (threat model, key management, JWT signing, password hashing, audit retention) is in `SECURITY.md`; this section does not replace it.

### 26.1 Scopes and RBAC — summary table

| Role | Scope |
|---|---|
| `user` | Own profile, contacts, blocks; conversations they participate in; groups/communities/channels they belong to; their own agents/workflows; their own subscription/usage. |
| `moderator` (global) | As `user`, plus: read/resolve moderation reports (§22.3). No user suspension, no provider/model or feature-flag changes. |
| `admin` (global) | As `moderator`, plus: user management (§22.2), providers/models (§22.4), agents (§22.5), feature flags (§22.6), audit logs (§22.7), admin health (§22.1). |
| `super_admin` (global) | As `admin`, plus: any action explicitly marked `super_admin` in this specification. In v0.1 no endpoint *requires* `super_admin` alone; where the distinction matters it is TBD (§28, Q15). |
| Resource roles (`owner` / `admin` / `moderator` / `member`) | Scoped to one group / community / channel / conversation. See §§13–15. A resource `admin` is not a global `admin`. |

**Per-endpoint rules.** Each endpoint entry states its required role/membership in its Auth line. Where this document says "TBD" for a permission, the endpoint must fail closed (`403 FORBIDDEN`) until the permission is decided and documented.

**Security notes per endpoint (recurring rules)**

- **Auth endpoints (§8):** public endpoints are strictly rate-limited; login/register must not leak whether an identifier exists (generic errors, generic email responses).
- **Users (§9):** a user may only mutate their own profile/contacts/blocks. Another user's email, plan and role are never returned.
- **Conversations / messages (§§10–11):** every read/write requires membership. Non-members receive `404` (or `403` — TBD per endpoint). E2EE conversations reject plaintext.
- **Media (§12):** presigned URLs are short-lived and scoped to one object; only the uploader (or an authorised participant) may complete/read/delete.
- **Groups / communities / channels (§§13–15):** mutations require the stated resource role; membership changes are audit-logged where the resource is admin-managed (TBD).
- **Calls (§16):** LiveKit tokens are short-lived, room-scoped and participant-scoped; only conversation participants may join.
- **Notifications (§17):** push tokens are secrets; never returned or logged.
- **AI / agents / workflows (§§18–20):** plan- and quota-gated; AI input is not E2EE; agent/workflow actions on the user's behalf are limited to what is specified (text output in v0.1).
- **Billing (§21):** no card data via the API; subscription changes are confirmed by provider webhook, not by client claim.
- **Admin (§22):** all admin actions are audit-logged; secrets (provider API keys) are never returned.

### 26.2 General security rules

- **No secrets in responses.** Passwords, refresh tokens (except on issue), TOTP secrets (except once at setup), push tokens, provider API keys and LiveKit tokens (except on join, scoped) are never returned except where this document explicitly says so.
- **No secrets in logs.** The server must not log message content, ciphertext, tokens, passwords or push tokens. `request_id` (§6.1) is the correlation mechanism.
- **Enumeration resistance.** Registration, login, password-reset and email-verification responses must not reveal whether an account exists. Where this document shows a specific `409 ALREADY_EXISTS` for duplicate registration, the final behaviour may be made generic — see §28, Q2.
- **Redirect allow-list.** `success_url` / `cancel_url` (§21.3) and any email-link redirect must be validated against an allow-list.
- **CORS / origin policy:** not specified in v0.1; defined at implementation/deployment time in `SECURITY.md`.
- **Audit logging:** admin actions (§22) and sensitive account actions (password change, 2FA change, account deletion) are audit-logged. The full audit event list is in `SECURITY.md`.

### 26.3 Validation rules (API-level)

| Field | Rule |
|---|---|
| `email` | Valid email format; maximum 254 characters; uniqueness case-insensitive. |
| `username` | 3–32 characters; allowed characters TBD (intended: letters, digits, `_`, `.` — not final); unique case-insensitively. |
| `password` | Minimum length TBD in `SECURITY.md` (the examples in this document are illustrative passphrases, not the policy). Must not be a commonly breached password — enforcement mechanism TBD. Maximum length 128 characters. |
| `display_name` | 1–64 characters. |
| `bio` | 0–512 characters. |
| Message `text` | 1–4096 Unicode code points (for `text` type). Other types' limits TBD. |
| `content` / `ciphertext` | Size limit TBD (§28, Q4). |
| `title` (group/conversation) | 1–128 characters. |
| `name` (community/channel/agent/workflow) | 1–128 characters (agent/workflow name limit TBD). |
| `description` | 0–512 characters (community/channel/group/agent — TBD per resource). |
| `system_prompt` | Maximum length TBD (§28, Q12). |
| `emoji` (reaction) | Single emoji; allowed set TBD (§28, Q4). |
| `limit` (pagination) | 1–100; default 50 (see §4.4). |
| `q` (search) | 1–128 characters (message search); 1–64 (user search). |

Validation failures return `400 VALIDATION_ERROR` with field-level `details` (§6.1). Unknown JSON fields are ignored (not rejected) unless the endpoint states otherwise — TBD whether strict rejection is adopted (§28, Q9).

### 26.4 File upload limits

| Category | Limit (v0.1) |
|---|---|
| Maximum single file (Free plan, illustrative) | **TBD** — no limit is fixed in this specification. The example plan objects in §21.1 show illustrative numbers only. |
| Maximum single file (paid plans) | **TBD** — plan-dependent, not fixed here. |
| Allowed MIME types | Images (`image/jpeg`, `image/png`, `image/webp`, `image/gif`), video (`video/mp4`, `video/webm`), audio (`audio/mpeg`, `audio/ogg`, `audio/wav`, `audio/webm`), documents (`application/pdf`, `text/plain`) — **intended allow-list, not final**. Executables, archives and other types are rejected. The final allow-list is TBD (§28, Q6). |
| Total storage per account | Plan-dependent; TBD. |
| Thumbnail generation | Server-side; sizes/formats TBD (§12.5). |

**Rules**

- The declared `size_bytes` in `POST /media/upload` must match the uploaded object; mismatch is rejected at completion (§12.2).
- Uploads exceeding the limit return `413 PAYLOAD_TOO_LARGE` (or `400 VALIDATION_ERROR` at the presign step — TBD).
- Filenames are sanitised server-side; path traversal is rejected.
- Uploaded content is scanned for malware — **TBD** whether scanning is in scope for v0.1 (§28, Q6).

---

## 27. OpenAPI note

- An **OpenAPI 3.1 document is to be generated from NestJS decorators at implementation time**. It has **not yet been generated**. No OpenAPI file is claimed to exist, and no URL for it is given in this specification.
- At implementation time, the NestJS application should use the NestJS Swagger/OpenAPI decorators (`@ApiTags`, `@ApiOperation`, `@ApiResponse`, DTO decorators) so the generated document matches this specification. Any divergence between the generated OpenAPI and this document must be resolved by updating one of them and recording the change in §30.
- The generated OpenAPI document is not a substitute for this specification: it describes shapes, while this document also describes behaviour, authorisation, E2EE constraints, streaming and realtime semantics.

---

## 28. Open questions

These are decisions **not made** in v0.1. They must be resolved before or during implementation, and the resolution must be recorded in §30. Do not treat any of them as decided by this document.

| # | Question | Area |
|---|---|---|
| Q1 | Real production / staging / development base URLs and hostnames. | §3 |
| Q2 | Auth details: refresh-token lifetime; TOTP recovery codes; whether registration issues tokens before email verification; login step-up correlation (challenge token vs. re-supplied credentials); access-token denylist; password-reset error code; whether password change / reset revokes all sessions or only others; lockout policy for TOTP; enumeration-safe duplicate-registration behaviour. | §§5, 8 |
| Q3 | Contacts: mutual acceptance vs. one-sided list; username change; whether blocked users return 404; block enforcement in shared groups; presence visibility and REST presence endpoint. | §9 |
| Q4 | Messaging: message-list cursor direction; E2EE pre-key / key-distribution endpoints; `last_message.preview` for E2EE; edit window and edit history; delete-for-everyone and its window; reaction set and multi-reaction rule; read-receipts endpoint; E2EE media/thumbnails; push body for E2EE messages; reporting evidence for E2EE messages; `type: "ai"` for AI messages; ciphertext size limit. | §11 |
| Q5 | Groups/communities/channels: participant limits per plan; canonical create path (`POST /conversations/group` vs `POST /groups`); leave/delete semantics and ownership transfer; community model (is vs. has conversations); join-request/approval flow; who may post in a channel; comments model. | §§10, 13–15 |
| Q6 | Media: presigned-URL lifetime; checksum algorithm and whether mandatory; thumbnail sizes/formats and readiness signalling; uncompleted-upload retention; allowed MIME types (final); per-plan file-size limits; malware scanning. | §12, §26.4 |
| Q7 | Calls: ringing timeout / missed-call behaviour; group-call limits and plan gating; call end grace period; in-call signalling (WebSocket vs. LiveKit data channels); full call-status lifecycle. | §16 |
| Q8 | Authorisation: whether OAuth-style scopes are added; whether `super_admin`-only endpoints exist. | §5, §22 |
| Q9 | Platform: exact rate limits per endpoint group; idempotency-key retention window; cursor expiry and out-of-range `limit` behaviour (clamp vs. reject); strict unknown-field rejection. | §§4, 7 |
| Q10 | Privacy/data: IP-address storage/return and retention; account-deletion grace period and what is deleted/anonymised/retained; audit-log retention. | §§8, 22 |
| Q11 | AI Gateway: quota-exhausted error code; tool/function calling, vision and structured output; whether the gateway auto-persists AI turns as messages; stream-cancel usage accounting; content-filter signalling; per-account vs. per-workspace usage. | §§18, 24 |
| Q12 | Agents: `visibility` values and shared/public agents; enable/disable canonical form; synchronous vs. asynchronous runs; tool use and acting on the user's behalf; run-history retention; single-run endpoint. | §19 |
| Q13 | Workflows: trigger/action catalogue, validation and dry-run; security review of actions; retry policy for failed runs; run retention. | §20 |
| Q14 | Billing: external provider identity; plan catalogue, features and limits (final); trial, proration and downgrade behaviour; cancellation timing; usage dimensions and overage behaviour; invoice single-get endpoint; amounts/currency/tax treatment if amounts are ever exposed. | §21 |
| Q15 | Admin: user-facing report endpoint; provider API-key set/rotate flow; model create/delete via API; `super_admin`-only actions; suspend/ban enforcement and self-action rules; report `reason`/`outcome` enums (final). | §22 |
| Q16 | WebSocket: endpoint path and namespace; `message.send` vs. REST send (one or both); resume/replay support; per-conversation ordering guarantee; presence `status` values and disconnect grace window; connection limits. | §23 |
| Q17 | Webhooks: whether user-facing outbound webhooks exist; billing webhook endpoint and signature scheme; push-delivery feedback mechanism. | §25 |
| Q18 | Localisation: whether error messages are localised; date/number formatting for clients. | §4 |

---

## 29. Cross-references

Companion documents in the same `docs/` folder (read them alongside this specification). This specification does not claim any of them is complete or final; their status is stated in each document itself.

| Document | What it covers | Relationship to this specification |
|---|---|---|
| `PRD.md` | Product requirements: features, plans, user stories, acceptance criteria. | Source of product decisions referenced here (e.g. plan gating, E2EE-by-default intent). Where this specification says "TBD", the PRD is the first place to check for a decision. |
| `ARCHITECTURE.md` | System architecture: services, NestJS module layout, PostgreSQL/Redis/S3/LiveKit topology, deployment. | Defines the runtime this API runs on; the stack baseline in §2 must match it. |
| `DATABASE_SCHEMA.md` | PostgreSQL 16 schema: tables, indexes, constraints. | Defines how the resources in this specification are stored; field names here should map to it at implementation time. |
| `SECURITY.md` | Threat model, JWT signing/rotation, password hashing, TOTP, E2EE key handling, audit retention, privacy. | Authoritative for the security decisions this specification defers to it (token claims, hashing, key management, retention). |
| `TESTING_STRATEGY.md` | Test strategy: unit/integration/contract/E2E, test data, CI gates. | Defines how the endpoints in this specification are to be tested; no endpoint here is claimed to be tested until that document's gates are met. |

If a companion document contradicts this specification, raise the conflict and resolve it explicitly; do not silently follow one over the other. The stack baseline in §2 (NestJS 11, TypeScript 5.9, Node.js 22 LTS, PostgreSQL 16, Redis 7.4, Socket.IO 4.8, S3-compatible storage, LiveKit, FCM + APNs, Signal Protocol via libsignal) must not be contradicted by any companion document without a recorded change in §30.

---

## 30. Changelog

| Version | Date | Change |
|---|---|---|
| **v0.1** | **2026-12-01** | Initial specification (Phase 1, documentation only). Covers auth, users, conversations, messages, media, groups, communities, channels, calls, notifications, AI Gateway, agents, workflows, billing, admin, WebSocket, SSE streaming, webhooks (outline only), security and validation. No endpoint is claimed to exist, be live, or be tested. OpenAPI 3.1 to be generated at implementation time. Open questions recorded in §28. |

---

*End of BlablaX API Specification v0.1 — Phase 1 (2026-12-01). Specification only; not live, not tested.*
