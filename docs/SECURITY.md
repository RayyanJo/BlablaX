# BlablaX — Security Design

| Field | Value |
|---|---|
| **Document** | `docs/SECURITY.md` |
| **Version** | v0.1 — Phase 1 |
| **Date** | 2026-12-01 |
| **Status** | **Design only — not implemented, not audited, not tested** |
| **Scope** | Production-grade messaging + AI communication ecosystem: NestJS backend, PostgreSQL, Redis, Socket.IO, S3-compatible storage, WebRTC via LiveKit, FCM + APNs, Docker/Kubernetes; provider-independent AI Gateway (OpenAI, Anthropic Claude, Google Gemini, OpenAI-compatible self-hosted providers); end-to-end encryption (E2EE) via the Signal Protocol (libsignal) |
| **Plans** | Free / Plus / Pro / Business / Enterprise (no prices are stated in this document) |

> **Honesty notice — read first.**
>
> Phase 1 is documentation only. **No security audit has been performed. No penetration test has been performed. No certification (for example SOC 2, ISO/IEC 27001, or any other) has been obtained, applied for, or claimed.**
>
> Everything in this document is a *design intent* unless it is explicitly marked as a decision, a requirement, or an open question. Nothing in this document may be read as evidence that a control exists, works, or has been verified. Controls described as "planned" are not done. CI gates described as "planned" are not running. Where this document says "must", it means "the implementation must do this before the feature may ship" — not "it already does".
>
> This document does not invent cryptography, does not claim a custom algorithm, and does not claim security properties that have not been designed, implemented, and independently verified.

## Table of Contents

1. [How to read this document](#1-how-to-read-this-document)
2. [Threat model](#2-threat-model)
3. [Security principles](#3-security-principles)
4. [Authentication](#4-authentication)
5. [Authorization](#5-authorization)
6. [Encryption in transit](#6-encryption-in-transit)
7. [Encryption at rest](#7-encryption-at-rest)
8. [End-to-end encryption (E2EE) design](#8-end-to-end-encryption-e2ee-design)
9. [AI access to E2EE content](#9-ai-access-to-e2ee-content)
10. [Key management](#10-key-management)
11. [OWASP Top 10 / API Security Top 10](#11-owasp-top-10--api-security-top-10)
12. [Input validation, injection, XSS, CSRF, SSRF](#12-input-validation-injection-xss-csrf-ssrf)
13. [IDOR / BOLA and per-resource authorization](#13-idor--bola-and-per-resource-authorization)
14. [Rate limiting](#14-rate-limiting)
15. [File upload security](#15-file-upload-security)
16. [Abuse, spam, and moderation](#16-abuse-spam-and-moderation)
17. [Agent safety](#17-agent-safety)
18. [Privacy](#18-privacy)
19. [Audit logging](#19-audit-logging)
20. [Incident response](#20-incident-response)
21. [Vulnerability disclosure](#21-vulnerability-disclosure)
22. [Dependency management](#22-dependency-management)
23. [Secrets management](#23-secrets-management)
24. [CI security gates](#24-ci-security-gates)
25. [Compliance notes](#25-compliance-notes)
26. [Open questions](#26-open-questions)
27. [Residual risks](#27-residual-risks)
28. [Cross-references](#28-cross-references)
29. [Document control](#29-document-control)

---

## 1. How to read this document

### 1.1 Normative language

- **MUST / MUST NOT** — a binding design requirement. The feature may not ship until the requirement is implemented and verified by a test named in `TESTING_STRATEGY.md`.
- **SHOULD / SHOULD NOT** — a strong recommendation. Deviating requires a written, recorded justification and a compensating control.
- **PLANNED** — intended, but not implemented in Phase 1. Do not treat as done.
- **OPEN QUESTION** — undecided. Listed in §26. No implementation may silently decide an open question.
- **NOT YET IMPLEMENTED** — explicitly not present. This label is used for compliance and residency items in §25.

### 1.2 What this document is not

- It is not a penetration-test report, an audit report, or a certification.
- It is not a cryptographic specification. It names the Signal Protocol and libsignal and describes how BlablaX intends to use them; it does not redefine, extend, or replace any part of that protocol.
- It is not a privacy policy, a terms-of-service document, or legal advice.
- It does not set prices, quotas, or plan limits. Plan names (Free / Plus / Pro / Business / Enterprise) are used only where a control differs by plan, and no price is stated anywhere in this document.

### 1.3 Shared baseline (exact)

The stack named below is the shared baseline for all Phase 1 documents. This document does not invent a conflicting stack.

| Layer | Baseline |
|---|---|
| Backend | NestJS 11, TypeScript 5.9 |
| Database | PostgreSQL 16 |
| Cache / queues / rate limiting | Redis 7.4 |
| Realtime | Socket.IO |
| Object storage | S3-compatible storage |
| Voice / video | WebRTC via LiveKit |
| Push notifications | FCM (Android) + APNs (iOS) |
| Deployment | Docker / Kubernetes |
| AI | Provider-independent AI Gateway: OpenAI, Anthropic Claude, Google Gemini, OpenAI-compatible self-hosted providers. Provider credentials live only on the backend, in a secrets manager. Local development uses environment variables via `.env.example` only. Secrets are never committed. |
| E2EE | Signal Protocol via libsignal (X3DH + Double Ratchet, Sender Keys for groups). No custom algorithm. |

---

## 2. Threat model

### 2.1 Scope and assumptions

This threat model covers the BlablaX product as described in `PRD.md` and `ARCHITECTURE.md`: user accounts, 1:1 and group conversations, E2EE and non-E2EE (transport-encrypted) messages, media attachments, voice/video calls via LiveKit, push notifications, the AI Gateway and AI agents, and administration (moderator / admin / super-admin).

**Assumptions (to be re-validated before any security review):**

1. The client device is assumed to be under the user's control at the time of use. A fully compromised device (malware with access to the app's memory or keystore) is out of scope for the E2EE guarantees in §8; it is addressed only by device-level mitigations (OS keystore, app hardening — see §10.2 and §27).
2. The server operator (BlablaX) is assumed to be honest-but-curious with respect to E2EE content: the design must make it *technically impossible* for the server to read E2EE plaintext, not merely a matter of policy. See §8.10.
3. The AI providers reachable through the AI Gateway are untrusted with respect to any plaintext sent to them. Anything sent to a provider must be treated as disclosed to that provider under that provider's terms.
4. Transport security (TLS) is assumed to be correctly configured and not bypassed; a compromised certificate authority or a TLS-terminating middlebox is a residual risk (§27), not a modelled guarantee.
5. Users are assumed to be capable of being phished, of reusing passwords, and of being socially engineered. The design must not rely on user vigilance alone.

**Out of scope for this version:** physical security of data centres, security of the user's own device beyond the app, security of third-party AI providers' internal systems, and legal compulsion scenarios beyond the data-minimisation posture in §18 (see §25 and §27).

### 2.2 Assets

| # | Asset | Sensitivity | Notes |
|---|---|---|---|
| A1 | E2EE message plaintext (1:1 and group) | Highest | Must be readable only by conversation participants. Server must never hold it in plaintext (§8.10). |
| A2 | E2EE private keys: identity key, signed prekey, one-time prekeys, ratchet keys, Sender Keys, group key material | Highest | Client-only. No server-side plaintext backup (§10.5). |
| A3 | Non-E2EE message plaintext and media | High | Transport-encrypted; stored encrypted at rest (§7). Subject to the AI-access rules in §9 only where the user has authorised it. |
| A4 | User credentials: passwords (hashed), TOTP secrets, recovery codes, refresh tokens, session tokens | Highest | Argon2id hashing (§4.1); TOTP secrets encrypted at rest (§7.4); tokens never logged (§19.2). |
| A5 | AI Gateway provider credentials (API keys) | Highest | Backend only, in a secrets manager (§23). Never shipped to clients, never logged. |
| A6 | Personal data: display name, phone/email, contacts, profile data, push tokens | High | Data minimisation (§18). Push tokens are device credentials — treat as secrets. |
| A7 | Call metadata and signalling (LiveKit): who called whom, when, for how long | High | Metadata is sensitive even when media is encrypted; minimised and retained per §18. |
| A8 | Conversation and message metadata: participants, timestamps, delivery/read receipts, message sizes | High | The server necessarily sees this for routing E2EE ciphertext. It is still personal data and is minimised (§18.2). |
| A9 | Audit logs and abuse reports | High | Contain security-relevant events; tamper-evidence required (§19.4). Must not contain A1–A4 plaintext. |
| A10 | Administrative access: admin panels, moderation tools, support tooling | Highest | Compromise gives broad account and content access (non-E2EE). Step-up auth and audit required (§4.7, §5.4). |
| A11 | Source code, CI/CD pipelines, container images, infrastructure credentials | Highest | Supply-chain compromise affects every other asset (§22, §24). |

### 2.3 Actors (threat actors)

| Actor | Capability | Motivation / examples |
|---|---|---|
| External unauthenticated attacker | Network access, automated scanning, credential stuffing, API abuse | Account takeover, spam, data exfiltration via API flaws (IDOR/BOLA), service disruption |
| Malicious or compromised user | Authenticated account, can send messages/media, join groups, use AI features | Spam, harassment, phishing other users, abuse of AI agents, uploading malicious files, social engineering |
| Insider — support / moderator / admin | Privileged internal access within their role | Curiosity, coercion, or malice: reading non-E2EE content, resetting accounts, suppressing users. Constrained by RBAC (§5), step-up auth (§4.7), and audit (§19). |
| Insider — super-admin / infrastructure operator | Broadest internal access, including database and secrets-manager access | The E2EE design (§8) must hold even against this actor for A1/A2. For non-E2EE data, this actor is constrained only by organisational controls, audit, and least privilege — a stated residual risk (§27). |
| Compromised dependency / supply-chain attacker | Code execution in build or runtime via a malicious or vulnerable package | Data exfiltration, backdoor, crypto weakening. Addressed by §22 and §24; cannot be eliminated. |
| Network attacker (passive / active) | Can observe or modify traffic on networks the user traverses | Eavesdropping, TLS downgrade, traffic analysis. Addressed by §6; certificate pinning is an open question (§6.1). |
| AI provider (as a data recipient) | Receives whatever plaintext the AI Gateway sends it | Must receive E2EE plaintext only under the explicit per-conversation authorisation in §9, and non-E2EE plaintext only where the feature requires it and the user has been told. |
| Law-enforcement / legal compulsion | Can compel disclosure of data BlablaX holds | Mitigated only by not holding data: E2EE plaintext and private keys are not held (§8.10, §10.5). Non-E2EE data that is held can be compelled; this is disclosed honestly in §25/§27, not hidden. |

### 2.4 STRIDE-style threat table

STRIDE is used here as an organising lens, not as a formal proof of coverage. Each row names the threat, the assets at risk, and the primary mitigation(s) in this document. "Planned" means the mitigation is designed but not yet implemented or verified.

| STRIDE | Threat | Assets | Primary mitigation (section) |
|---|---|---|---|
| **S**poofing | Credential stuffing / password guessing; stolen refresh token reuse; session hijacking; impersonation in groups | A4, A6 | Argon2id + rate limiting (§4.1, §14); rotating refresh tokens + reuse detection (§4.2); device/session management (§4.3); TOTP 2FA (§4.5) |
| **S**poofing | Fake safety-number / identity-key substitution (man-in-the-middle on key exchange) | A1, A2 | Signed prekeys, safety numbers, out-of-band verification (§8.6); server stores only public key material (§8.10) |
| **S**poofing | Push-notification spoofing; forged webhook / provider callback | A6, A8 | Signed push payloads where the provider supports it; minimal push content (§18.5); webhook signature verification (planned) |
| **T**ampering | Message tampering in transit; tampering with stored messages/media | A1, A3 | TLS (§6); Double Ratchet authenticated encryption (§8.4); S3 integrity / presigned-URL scoping (§15) |
| **T**ampering | Tampering with audit logs to hide abuse | A9 | Append-only, tamper-evident logging (§19.4, planned) |
| **T**ampering | Tampering with AI prompts / tool outputs (prompt injection) | A1, A3, A10 | Prompt-injection defences, tool allow-lists, human approval (§17) |
| **R**epudiation | User denies sending a message; admin denies a moderation action | A3, A9, A10 | Audit logs for admin actions (§19.1); message-level authentication inherent to the Double Ratchet (§8.4). Note: E2EE deniability is a Signal property — see §8.4. |
| **I**nformation disclosure | Server, insider, or attacker reads E2EE plaintext | A1, A2 | E2EE by design (§8); no server-side plaintext backup (§10.5); AI access only with explicit per-conversation authorisation (§9) |
| **I**nformation disclosure | Database / S3 breach exposes messages, media, credentials | A3, A4, A6 | Encryption at rest (§7); Argon2id (§4.1); encrypted TOTP secrets (§7.4); secrets in a secrets manager (§23) |
| **I**nformation disclosure | IDOR / BOLA: one user reads another user's conversations, messages, or media | A1, A3, A6 | Per-resource authorisation checks on every read (§13); object-level tests (§11) |
| **I**nformation disclosure | Push notification leaks message body on a locked screen | A1, A3 | No message body in push payloads for E2EE chats; generic payload only (§18.5) |
| **I**nformation disclosure | Logs leak tokens, passwords, or plaintext | A4, A1 | Never-log rules (§19.2); structured-logger redaction (planned) |
| **I**nformation disclosure | AI provider retains / trains on sent content | A1, A3 | Opt-in per-conversation AI access (§9); provider data-processing terms to be reviewed per provider (open question, §26) |
| **D**enial of service | Message / API flooding, expensive AI calls, large uploads | All (availability) | Rate limiting per user/IP/endpoint (§14); AI usage limits (§17.6); upload size limits (§15); Redis-backed throttling |
| **D**enial of service | LiveKit / Socket.IO connection exhaustion | A7 | Connection limits, authentication before realtime subscription (planned; see §11) |
| **E**levation of privilege | Ordinary user performs moderator/admin actions; agent executes outside its scope | A10, A3 | RBAC + permission model (§5); per-resource checks (§13); agent permission scoping (§17.1) |
| **E**levation of privilege | Compromised dependency or CI pipeline ships malicious code | A11, all | Dependency scanning, lockfiles, CI gates (§22, §24 — planned) |

### 2.5 Trust boundaries

1. **Client ↔ server:** TLS boundary. The server is trusted to route ciphertext and metadata correctly, and *not* trusted with E2EE plaintext or private keys.
2. **Server ↔ AI Gateway ↔ AI provider:** the provider is outside BlablaX's trust boundary. Only data the user has authorised for AI processing may cross it (§9).
3. **Server ↔ S3-compatible storage:** storage holds ciphertext / encrypted-at-rest objects; presigned URLs are short-lived and scoped (§15).
4. **Server ↔ LiveKit:** signalling and media go through LiveKit; call tokens must be short-lived, per-call, and scoped to the participants (§11, §26).
5. **Server ↔ FCM/APNs:** push providers receive only minimised payloads (§18.5).
6. **Admin/support tooling ↔ production data:** a separate, audited boundary. Admin access to non-E2EE content requires a logged, justified, step-up-authenticated session (§5.4, §19.1).
7. **CI/CD ↔ production:** build and deploy credentials are distinct from runtime secrets; compromise of CI must not silently grant production data access (§24).

---

## 3. Security principles

These principles govern every design decision in this document. Where a feature conflicts with a principle, the principle wins and the conflict is recorded as an open question or residual risk.

1. **Least privilege.** Every user, role, service, agent, and token gets only the permissions it needs, for only as long as it needs them. Defaults are deny.
2. **Defence in depth.** No single control is the whole defence. TLS *and* E2EE; RBAC *and* per-resource checks; validation *and* output encoding; rate limiting *and* abuse detection.
3. **Secure by default.** The safe option is the default option. E2EE chats have no AI access by default (§9). Push payloads contain no message body by default (§18.5). New accounts have the minimum role (`user`).
4. **Never roll your own crypto.** All cryptography uses vetted libraries and protocols: libsignal for E2EE, Argon2id for password hashing, TLS 1.2+/1.3 for transport, and the platform/OS keystore for client key storage. No custom algorithm, no custom protocol, no "BlablaX cipher".
5. **The server must not be able to read E2EE content.** This is a technical property of the design (§8.10), not a policy promise. Any feature that would require the server to read E2EE plaintext must be redesigned or gated behind the explicit client-side opt-in in §9.
6. **Fail closed.** On error, ambiguity, or missing authorisation data, deny the action and log it. Authentication failures, authorisation failures, and key-verification failures never fall back to an insecure path.
7. **Minimise data.** Collect, retain, and disclose the least data that achieves the feature. If a feature does not need a datum, do not collect it (§18).
8. **Transparency over silent access.** Any access to user content by AI, by moderation, or by an administrator must be visible to the affected user where the design permits it, and must be auditable (§9, §16, §19).
9. **Assume breach.** Design so that a single compromise (one leaked token, one breached database, one malicious dependency) does not cascade into total compromise: short-lived tokens, rotating refresh tokens, per-conversation keys, forward secrecy (§8.4), and secret scoping (§23).
10. **Verify, don't assert.** A control is not "done" until a test in `TESTING_STRATEGY.md` exercises it and the result is recorded. This document makes no claim that any control has been verified.

---

## 4. Authentication

Authentication answers "who is this?" for users, devices, and services. All requirements in this section apply to the NestJS backend (`backend/src/auth/`, `backend/src/common/guards/`) and to every client that talks to it.

### 4.1 Password policy and hashing

- **Hashing — MUST:** Passwords MUST be hashed with **Argon2id**. Plaintext passwords MUST never be stored, logged, or transmitted except over TLS to the authentication endpoint for verification.
  - Parameters (to be confirmed and load-tested before launch; the values below are the design starting point, not a verified configuration): memory cost 19 MiB (19456 KiB), time cost 2 iterations, parallelism 1, output length 32 bytes, salt 16 bytes generated per password with a cryptographically secure random source. If load testing shows these parameters are unsuitable, they MUST be re-tuned and the new values recorded here — the algorithm (Argon2id) MUST NOT be silently replaced with a weaker one.
  - **No legacy hashes:** there is no legacy password-hash migration in Phase 1. If a legacy hash ever exists in future, it MUST be upgraded on next successful login, never downgraded.
- **Password policy — MUST (design):**
  - Minimum length 12 characters. No maximum length below 128 characters (long passphrases must be allowed).
  - No mandatory character-class composition rules (no "must contain a symbol"). Composition rules push users toward predictable passwords.
  - Passwords MUST be checked against a breached-password list (for example the Have I Been Pwned k-anonymity API, or an equivalent offline list) at registration and at password change. A breached password MUST be rejected with a generic message. Whether this check is performed server-side against an offline list or via a k-anonymity API is an open question (§26) — the *requirement* to reject known-breached passwords is not.
  - Common-password denylist (at minimum the 10,000 most common passwords) MUST be enforced.
  - Password reuse: the new password MUST NOT equal the current password. A longer password-history policy (for example the last 5 hashes) is SHOULD, not MUST, in Phase 1.
- **Password change — MUST:** requires the current password (or a valid recovery flow, §4.4) plus, when 2FA is enabled, a valid TOTP code. Changing a password MUST revoke all refresh tokens except the current session's (see §4.2/§4.3), and MUST notify the user by email and/or in-app notice.
- **Failed-login handling:** see §14 for rate limiting and lockout. Authentication error responses MUST NOT reveal whether the account exists or whether the password (as opposed to the identifier) was wrong. Use one generic message for all credential failures.

### 4.2 JWT access tokens and rotating refresh tokens

- **Access token — MUST:**
  - Format: JWT, signed (algorithm `RS256` or `ES256` — asymmetric signing is preferred so that verification keys can be distributed without sharing a signing secret; the final choice is recorded in `API_SPEC.md` and is an open question if not yet decided, §26). `HS256` with a shared secret is acceptable only if key rotation and storage are handled per §23; symmetric signing MUST NOT be chosen merely for convenience.
  - Lifetime: **15 minutes**. No longer.
  - Contents: minimal claims only — subject (`sub`, the user ID), issued-at, expiry, token ID (`jti`), and device/session identifier. MUST NOT contain passwords, refresh tokens, E2EE keys, roles beyond what authorisation needs (roles are checked server-side per §5 — do not trust role claims from a client-issued token), or personal data beyond the user ID.
  - Validation: signature, expiry, issuer, audience, and `jti` allow-list/deny-list semantics per the implementation. Expired tokens MUST be rejected; there is no grace period.
- **Refresh token — MUST:**
  - Opaque, high-entropy (minimum 256 bits from a cryptographically secure random source), stored server-side only as a **hash** (for example SHA-256 of the token, or Argon2id if the threat model requires it — the stored value MUST NOT be reversible to the presented token). The plaintext refresh token is shown to the client exactly once, at issuance.
  - **Rotation:** every use of a refresh token MUST issue a new refresh token and invalidate the previous one. The previous token MUST NOT remain usable after rotation.
  - **Reuse detection — MUST:** if a refresh token that has already been rotated (i.e. a superseded token) is presented again, that MUST be treated as suspected token theft: **all refresh tokens for that user (all devices) MUST be revoked**, the user MUST be notified, and the event MUST be audit-logged (§19.1). The reuse-detection window and the exact revocation scope are implementation details to be specified in `API_SPEC.md`.
  - Lifetime: design maximum 30 days of inactivity, with absolute lifetime to be decided (open question, §26). Refresh tokens MUST expire; there are no non-expiring refresh tokens.
  - Binding: refresh tokens SHOULD be bound to a device/session identifier and, where feasible, to the device fingerprint recorded at login. A refresh token presented from a materially different device context SHOULD trigger step-up authentication (§4.7) or revocation.
  - Storage on the server: hashed, with user ID, device/session ID, issued-at, expires-at, and revocation status. Storage in Redis 7.4 (with PostgreSQL as the durable record) is the design in `ARCHITECTURE.md`; the authoritative store for revocation decisions MUST be defined there and must survive a Redis restart (i.e. revocation state MUST NOT live only in volatile cache).
  - Storage on the client: refresh tokens MUST be stored in the platform's secure storage (iOS Keychain / Android Keystore-backed EncryptedSharedPreferences, or equivalent), never in plaintext files, `localStorage`, or logs.
- **Logout — MUST:** logout MUST revoke the current refresh token server-side. "Logout everywhere" MUST revoke all refresh tokens for the user on all devices (§4.3).

### 4.3 Device and session management

- **Sessions are device-scoped.** Each login creates a session bound to a device record (device ID, device name/type as reported by the client, first-seen and last-seen timestamps, approximate location only if the user consents — see §18).
- **User-visible session list — MUST:** users MUST be able to see all active sessions/devices for their account (device name, last active, IP-derived approximate location where available) and revoke any session individually, and revoke all sessions ("logout everywhere") in one action.
- **Revocation MUST be effective immediately** for refresh tokens. Access tokens, being short-lived (15 minutes), expire on their own; the design MUST NOT rely on a long-lived access token that cannot be revoked.
- **New-device notification — MUST:** a login from a device the account has not seen before MUST trigger a notification to the user (email and/or push to existing devices) naming the device and time.
- **Concurrent-session limits:** a per-account limit on concurrent sessions (design starting point: 10 devices) SHOULD be enforced; exceeding it SHOULD revoke the least-recently-used session and notify the user. The exact limit is a product decision to be recorded in `PRD.md`, not silently chosen here.
- **Socket.IO / realtime sessions:** a Socket.IO connection MUST be authenticated with a valid access token at connection time, and MUST be re-authenticated when the token is refreshed. A revoked session's realtime connection MUST be terminated. Realtime authorisation (which rooms a socket may join) is a per-resource check (§13), not a one-time gate at connect.

### 4.4 Account recovery

Account recovery is a high-risk flow: it is the standard way attackers take over accounts. It MUST be designed as a security feature, not as a convenience bypass.

- **Recovery channels — design:** email-based recovery is the Phase 1 design. SMS-based recovery is NOT in the Phase 1 design (SIM-swap risk); if it is ever added, it MUST be a separate design decision recorded here.
- **Recovery token — MUST:** single-use, high-entropy, short-lived (design: 1 hour), hashed server-side, invalidated after use or after expiry. A recovery link MUST NOT remain usable after a successful password reset.
- **Recovery MUST NOT leak account existence:** the response to a recovery request MUST be identical whether or not the account exists.
- **Recovery MUST revoke sessions:** a successful password reset via recovery MUST revoke all refresh tokens (all devices) and MUST terminate realtime sessions, exactly as in §4.2/§4.3.
- **Recovery when 2FA is enabled — MUST:** recovery MUST NOT bypass 2FA. If the user has TOTP enabled and has lost both password and 2FA device, recovery requires the recovery codes (§4.5). There is NO "support can disable 2FA on request" bypass in this design; any future support-assisted recovery flow MUST be a separate, audited, step-up-authenticated process and is an open question (§26).
- **E2EE consequence — MUST be disclosed:** because E2EE private keys are client-only and are never backed up server-side in plaintext (§10.5), account recovery that loses access to the device keystore can mean **permanent loss of access to E2EE message history** on that device. The recovery UI MUST explain this before the user proceeds, and the recovery flow MUST NOT silently create a new identity key and present old history as recoverable when it is not (see §8.7/§10.5).

### 4.5 Two-factor authentication (TOTP) and recovery codes

- **TOTP — MUST (design):** time-based one-time passwords per RFC 6238, SHA-1 (or SHA-256 where the authenticator app supports it), 6 digits, 30-second step, with a verification window of ±1 step to allow for clock skew. Setup MUST use a QR code / manual entry of the secret over an authenticated, TLS-protected session.
- **TOTP secret storage — MUST:** TOTP secrets MUST be encrypted at rest (§7.4) with a key held in the secrets manager / KMS, never stored in plaintext, and never logged. The secret MUST NOT be retrievable in plaintext by any API after setup is complete.
- **Enforcement — SHOULD:** TOTP SHOULD be required for moderator, admin, and super-admin roles (see §5.4). For ordinary users it is opt-in in Phase 1, and the product SHOULD prompt for it after account creation. Whether TOTP becomes mandatory for Business/Enterprise plans is a product decision (open question, §26).
- **Recovery codes — MUST:**
  - At TOTP enrolment, the user MUST be shown a set of single-use recovery codes (design: 10 codes).
  - Recovery codes MUST be stored server-side only as hashes (Argon2id or a comparable password-hashing function — never reversible, never plaintext).
  - Each code is single-use; using one MUST invalidate it and SHOULD trigger a notification to the user.
  - Recovery codes MUST be shown to the user exactly once, with explicit instruction to store them offline. They MUST NOT be retrievable afterwards; a user who loses them MUST generate a new set (which invalidates the old set) after step-up authentication (§4.7).
  - Recovery codes MUST NOT be emailed, messaged, or logged.
- **2FA failure handling:** TOTP verification failures are rate-limited per account (§14). After repeated failures, the account MUST be temporarily locked from further TOTP attempts and the user notified. TOTP failure messages MUST NOT distinguish "wrong code" from "account locked" in a way that aids enumeration — use a generic message and rely on the notification channel for the legitimate user.

### 4.6 Service-to-service authentication

- Internal service-to-service calls (backend ↔ LiveKit, backend ↔ AI Gateway, backend ↔ S3-compatible storage, backend ↔ FCM/APNs) MUST use scoped credentials (API keys or short-lived tokens) held in the secrets manager (§23), rotated on a schedule, and never embedded in client code or shipped to clients.
- There are no shared "god" credentials. Each integration gets its own credential with the minimum scope that integration needs.

### 4.7 Step-up authentication for sensitive actions

Certain actions are sensitive enough that a valid 15-minute access token alone is not sufficient. Step-up authentication means re-verifying the user (password re-entry and, where 2FA is enabled, a fresh TOTP code) immediately before the action, in the same session.

**Step-up is REQUIRED for:**

- Changing password, email, or phone number
- Disabling or resetting 2FA, or generating a new set of recovery codes
- Revoking all sessions ("logout everywhere") — or, at minimum, revoking a session other than the current one
- Exporting account data or E2EE key material (see §10.5)
- Enabling AI access to an E2EE conversation (§9) — the consent itself is step-up-authenticated
- Deleting the account
- Any admin/support action that touches another user's account or non-E2EE content (§5.4)
- Changing plan / billing details that affect Business/Enterprise accounts (product decision; record in `PRD.md`)

**Step-up session:** the step-up verification MUST create a short-lived authorisation (design: 10 minutes, single-purpose, bound to the specific action) — not a general elevation of the whole session. After the action completes or the window expires, the elevation lapses.

---

## 5. Authorization

### 5.1 RBAC roles

| Role | Who | Baseline permissions |
|---|---|---|
| `user` | Every registered account | Own account, own conversations, own messages/media, own AI usage within plan limits, own devices/sessions. No access to any other user's data or to administration. |
| `moderator` | Trusted users / staff granted moderation duties | All `user` permissions, plus: review abuse reports, apply moderation actions defined in §16 (warn, mute, remove content within their scope, escalate). Moderators do NOT have account-reset, role-assignment, or billing powers. |
| `admin` | BlablaX staff / Business-plan workspace administrators (scope differs — see §5.3) | All `moderator` permissions within their scope, plus: manage users/roles within their scope, view audit logs within their scope, manage workspace/plan settings. Admins do NOT have super-admin powers (infrastructure, secrets, global role assignment). |
| `super-admin` | BlablaX platform operators only | All permissions, including global role assignment, system configuration, and access to the admin tooling that can touch any account. Subject to the strictest controls in §5.4. This role MUST be held by the smallest possible number of people. |

- Roles are assigned server-side and stored in PostgreSQL. **A role claim in a JWT is never trusted on its own** — the backend MUST resolve the caller's roles and permissions from the database (or a short-lived, server-issued cache that is invalidated on role change) on each authorisation decision, or at minimum on each request for privileged endpoints.
- Role changes MUST be audit-logged (§19.1) and MUST take effect promptly: a demoted admin's outstanding access tokens (15 minutes) are the maximum window, and privileged endpoints SHOULD additionally check a revocation/role-version marker so that demotion is effective immediately for admin actions.
- There is no self-registration for `moderator`, `admin`, or `super-admin`. These roles are granted only through the admin process in §5.4.

### 5.2 Permission model

- **Design:** role-based access control (RBAC) for coarse roles, plus **permission checks per resource** (§13) for fine-grained decisions. A permission is a named capability (for example `conversations:read`, `messages:send`, `messages:delete`, `moderation:review`, `admin:users:manage`, `ai:agent:execute`). Roles map to permission sets; endpoints and realtime handlers declare the permission(s) they require; the guard layer (`backend/src/common/guards/`) enforces them.
- **Deny by default:** an endpoint or handler with no declared permission requirement MUST be treated as a defect, not as public. Public endpoints (registration, login, password recovery request, health checks) MUST be explicitly listed as public.
- **Plan-based limits are not authorisation:** plan limits (Free / Plus / Pro / Business / Enterprise — for example AI usage quotas or group-size limits) are enforced as *quotas*, not as permissions. A user who exceeds a quota is rate-limited / blocked with a clear error, not silently granted the higher plan's access. Plan checks MUST be server-side; the client MUST NOT be trusted to report its own plan.

### 5.3 Per-resource checks and scoping

- Every data access MUST check that the caller is authorised for *that specific resource* — not merely that they hold a role (§13). Examples: reading a conversation requires membership in that conversation; reading a message requires membership in its conversation; reading media requires membership in the conversation it belongs to (or ownership); deleting a message requires authorship or a moderation permission scoped to that conversation.
- **Workspace scoping (Business/Enterprise):** where a Business/Enterprise workspace exists, an `admin` of workspace W has no authority over workspace V. Workspace membership MUST be checked on every request, and cross-workspace access MUST be denied and logged. The exact workspace model is defined in `PRD.md` / `DATABASE_SCHEMA.md`; if it is not yet defined there, that is an open question (§26).
- **Support access:** support staff MUST NOT have standing access to read users' non-E2EE messages. Any support access to another user's data MUST be time-boxed, purpose-limited, step-up-authenticated, and audit-logged, and the affected user SHOULD be notified where the law and the situation permit. This is a design requirement, not a current capability.

### 5.4 Privileged-access controls

- **TOTP required:** `moderator`, `admin`, and `super-admin` accounts MUST have TOTP 2FA enabled. An account granted one of these roles without 2FA MUST NOT be able to exercise the role's permissions until 2FA is enrolled.
- **Step-up for admin actions:** sensitive admin actions (role changes, account takedowns, accessing another user's data, changing system configuration) MUST require fresh step-up authentication (§4.7).
- **Separation of duties:** granting a role and exercising that role's powers should be performed by different people where the organisation size permits it. At minimum, a super-admin MUST NOT be able to grant themselves a permission they do not already hold without that grant being audit-logged and notified to another super-admin.
- **Break-glass:** any emergency ("break-glass") access procedure MUST be documented, require two-person approval, be time-boxed, and produce an audit trail. Break-glass access MUST NOT be a standing credential. The break-glass procedure itself is an open question (§26) — it does not exist in Phase 1.
- **Least privilege for service accounts:** CI/CD, backup, and monitoring service accounts get only the permissions their job needs (§22, §24).

### 5.5 Agent tool permissions

AI agents (see §17) are authorised as *delegates* of a user, never as independent principals.

- An agent MUST act only within the permissions of the user who invoked it, and only within the additional scope granted for that specific task (for example: "read this conversation", "draft a reply — do not send").
- An agent MUST NOT inherit a user's admin/moderator role. An agent invoked by an admin acts with `user`-level permissions unless the task explicitly grants a named admin permission and that grant is step-up-authenticated and audit-logged.
- Agent permissions are declared per tool (tool allow-list, §17.4). A tool call outside the allow-list MUST be refused by the gateway, not by the model.
- Agent actions MUST be attributable: every agent action is logged with the invoking user, the task, the tool, and the parameters (§17.3, §19.1).

---

## 6. Encryption in transit

- **TLS — MUST:** all client↔server traffic (HTTPS, WSS for Socket.IO) MUST use TLS. Minimum version **TLS 1.2**; **TLS 1.3 is preferred** wherever the client and server support it. TLS 1.0 and 1.1 MUST be disabled. Weak cipher suites (RC4, 3DES, export ciphers, NULL, anonymous) MUST be disabled. Server configuration MUST prefer forward-secret cipher suites (ECDHE).
- **HSTS — MUST:** the API and web surfaces MUST send `Strict-Transport-Security` with a long `max-age` (design: 31536000 seconds, `includeSubDomains`, and `preload` only after the preload requirements have been verified for every subdomain). HSTS MUST NOT be deployed with `preload` until that verification is done.
- **Redirects:** plain-HTTP requests MUST redirect to HTTPS (or be refused, for API endpoints). No API endpoint may serve sensitive data over HTTP.
- **Service-to-service:** backend ↔ PostgreSQL, backend ↔ Redis, backend ↔ LiveKit, backend ↔ S3-compatible storage, and backend ↔ AI providers MUST use TLS (or a private network with equivalent protection, documented in `ARCHITECTURE.md`) wherever the component supports it. Credentials MUST NOT be sent over plaintext connections. Where a component cannot use TLS in a given deployment, that MUST be recorded as a residual risk (§27) with a compensating control.
- **LiveKit media:** voice/video media MUST be encrypted with SRTP/DTLS as provided by WebRTC/LiveKit. BlablaX MUST NOT disable WebRTC encryption. Call signalling MUST go over TLS/WSS. Whether LiveKit provides E2EE for media in the BlablaX deployment (as opposed to transport encryption to the LiveKit server) is an open question (§26) — this document does NOT claim E2EE calls.
- **FCM/APNs:** push delivery uses the providers' own TLS. Push payload content is minimised separately (§18.5); TLS to the push provider is not a substitute for that minimisation.

### 6.1 Certificate pinning — decision to evaluate

- **Status: OPEN QUESTION — not decided, not implemented.**
- Certificate pinning (pinning the server's public key / SPKI in the mobile clients) would raise the cost of a compromised-CA or TLS-intercept attack, but it creates operational risk: a pinning mistake or an emergency certificate rotation can brick the app for all users until an app update ships.
- Before any decision, the following MUST be evaluated and recorded: pinning scope (API only, or also LiveKit/S3/AI-provider endpoints — pinning third-party endpoints the app does not control is generally not feasible), backup pins, rotation procedure, and the failure mode (fail closed with a clear error, never silently fall back to unpinned TLS).
- **Until a decision is recorded, the design assumes standard TLS with system trust stores and no pinning.** No claim is made that pinning exists.

---

## 7. Encryption at rest

- **PostgreSQL disk encryption — MUST (deployment requirement):** PostgreSQL 16 data volumes MUST be encrypted at the disk/volume level (for example via the cloud provider's encrypted volumes, or LUKS on self-hosted infrastructure). Database-level encryption (for example `pgcrypto` for specific columns) is additional, not a substitute. The choice of mechanism and the key custodian MUST be recorded in `ARCHITECTURE.md`.
- **Backups:** database backups MUST be encrypted with keys distinct from the live volume keys, and backup access MUST be restricted to the backup/restore role. An unencrypted backup MUST be treated as a breach of this design.
- **S3-compatible storage — MUST:** objects (message attachments, media, avatars) MUST be stored with server-side encryption (SSE) — SSE-S3 or SSE-KMS (or the S3-compatible equivalent) — enabled on the bucket. Buckets MUST NOT be publicly readable. Object access MUST be via short-lived presigned URLs issued only after a per-resource authorisation check (§13, §15).
- **Secrets encryption — MUST:** secrets in the secrets manager MUST be encrypted at rest by the secrets manager / KMS. Application-level encryption keys (for example the key that encrypts TOTP secrets) MUST be held in the secrets manager / KMS, never in source code, never in `.env` files, never in the database alongside the data they protect.
- **TOTP secret encryption — MUST:** TOTP secrets MUST be encrypted at rest with a dedicated key (envelope encryption via KMS where available), distinct from the database volume key. See §4.5.
- **E2EE private keys are NOT stored at rest on the server at all** — see §8.10 and §10.5. This section covers server-side data; client-side key storage is §10.2.
- **Redis:** Redis 7.4 holds session/rate-limit/cache data. It MUST NOT hold plaintext passwords, E2EE private keys, or E2EE plaintext. Redis persistence files and replication traffic MUST be protected per §6 (TLS where supported; private network otherwise, recorded in `ARCHITECTURE.md`). Redis MUST require authentication (ACLs, not a single shared password) and MUST NOT be exposed to the public internet.

---

## 8. End-to-end encryption (E2EE) design

This section is the core security claim of BlablaX's messaging. It is written with deliberate restraint: it names the protocol, describes how BlablaX intends to use it, and states plainly what the server can and cannot see. It does not invent cryptography.

### 8.1 Protocol choice

- **Protocol: the Signal Protocol, via libsignal.** BlablaX MUST use libsignal (the reference implementation) or a vetted binding of it, kept up to date per §22. **No custom algorithm, no custom protocol, no modification to the Signal Protocol's cryptography.**
- **Components used:** X3DH for initial key agreement, the Double Ratchet for ongoing message encryption, and Sender Keys for group messaging. These are the Signal Protocol's standard components; BlablaX does not redefine them.
- **Scope decision (to be recorded in `PRD.md`):** which conversations are E2EE by default, and whether non-E2EE conversations exist at all, is a product decision with direct security consequences. The security design RECOMMENDS that 1:1 conversations be E2EE by default and that any non-E2EE conversation be clearly labelled in the UI as not end-to-end encrypted. Until that decision is recorded, this document assumes E2EE is available for 1:1 and group conversations and that the UI MUST always show the encryption state of a conversation truthfully (§8.9). A conversation MUST NEVER be presented as E2EE when it is not.

### 8.2 Identity keys

- Each device generates its own **identity key pair** (Curve25519, as used by libsignal) on first setup, in the client's secure storage (§10.2).
- The **public** identity key is uploaded to the server so other users can find it and verify it. The **private** identity key MUST NEVER leave the device (see §10.5 for the no-backup rule).
- Identity keys are long-lived per device. A new device means a new identity key; the user (and their contacts) MUST be able to see that a contact's identity key has changed, and the client MUST surface that change (§8.6).
- The server MUST NOT be able to substitute a different public identity key for a user without detection: identity keys are bound to the account by the registration flow, and verification is by safety number (§8.6), not by trusting the server.

### 8.3 Signed prekeys and one-time prekeys (X3DH)

- Each device publishes a **signed prekey** (signed with its identity key, rotated on a schedule — design: every 7–30 days, or on the schedule libsignal recommends; the exact rotation interval MUST be recorded here once decided) and a set of **one-time prekeys**.
- The server stores and distributes **only the public parts**: the public identity key, the public signed prekey + its signature, and the public one-time prekeys.
- When a one-time prekey is consumed (used in an X3DH handshake), the server MUST delete it so it cannot be reused. The client SHOULD replenish one-time prekeys when the server reports the supply is low (design threshold: replenish when fewer than 10 remain; exact threshold to be recorded).
- X3DH provides the initial shared secret from which the Double Ratchet is seeded. The server's role is key *distribution* only; it does not participate in the key agreement and learns nothing about the shared secret.

### 8.4 Double Ratchet — forward secrecy and post-compromise security

- After X3DH, each 1:1 conversation uses the **Double Ratchet**: a symmetric-key ratchet (each message uses a fresh message key, which is deleted after use) combined with a Diffie–Hellman ratchet (each round trip generates fresh key material).
- **Forward secrecy:** because message keys are deleted after use and the ratchet advances, compromise of a device's *current* keys MUST NOT allow decryption of *past* messages. This is a property of the Double Ratchet as implemented by libsignal; BlablaX MUST NOT retain message keys, and MUST NOT implement any feature (for example a server-side message-history backup) that would defeat it.
- **Post-compromise security (future secrecy):** the Diffie–Hellman ratchet means that after a compromise, once the ratchet advances past the compromised state (through continued honest messaging), future messages become secure again without manual re-keying — *provided the compromise did not also capture the long-term identity key in a way that allows ongoing impersonation*. This property is "healing over time", not instant, and MUST NOT be described to users as "a compromised account is automatically safe".
- **Authentication:** each message is authenticated as coming from the holder of the sender's keys (message authentication is inherent to the Double Ratchet construction). This is distinct from *non-repudiation*: the Signal Protocol is designed to provide **deniability** — a recipient cannot cryptographically prove to a third party that a given message was sent by a given sender. BlablaX MUST NOT claim non-repudiation for E2EE messages, and MUST NOT build a feature that depends on it.
- **Out-of-order and duplicate messages:** the Double Ratchet as implemented by libsignal handles out-of-order delivery within a bounded window. BlablaX MUST NOT weaken this handling to simplify the server (for example by forcing strict ordering that drops legitimate messages, or by accepting unbounded replays).

### 8.5 Group messaging — Sender Keys

- Group conversations use **Sender Keys**: each group member generates a Sender Key (a chain key + signing key pair) for the group, distributes the *public* Sender Key material to the other members (encrypted to each member via their existing 1:1 Double Ratchet session), and then encrypts group messages once with the Sender Key.
- **Properties and limits — MUST be understood and disclosed in design:**
  - Sender Keys give forward secrecy *within* the sender's chain (old chain keys are deleted as the chain advances), but they do **not** provide the same post-compromise healing as the 1:1 Double Ratchet: if a Sender Key is compromised, the compromise persists until the Sender Key is rotated.
  - **Sender Key rotation MUST happen:** when a member leaves a group, when a member's device is removed/revoked, and on a periodic schedule (design: rotation on membership change is MUST; periodic rotation interval is an open question, §26). After rotation, the leaving member MUST NOT be able to decrypt new group messages.
  - A new member MUST NOT be able to decrypt group messages sent before they joined (no retroactive access). The client MUST enforce this by distributing fresh Sender Keys on membership change.
  - Group membership changes are server-mediated (the server knows who is in the group — see §8.10), but the *keys* are client-generated and client-distributed. The server MUST NOT generate, hold, or distribute Sender Key private material.
- **Group size and performance:** Sender Key distribution cost grows with group size. The maximum group size (per plan, if any) is a product decision in `PRD.md`; the security design notes only that very large groups increase the cost and risk of key distribution and rotation, and that this MUST be load-tested (§26).

### 8.6 Safety numbers and key verification

- **Safety numbers:** each 1:1 conversation has a safety number derived from both parties' public identity keys. The client MUST make the safety number (and/or its QR-code form) available for out-of-band verification, and MUST show a clear, non-technical explanation of what verification does.
- **On identity-key change — MUST:** if a contact's identity key changes, the client MUST surface this to the user before or at the time the next message is sent/received in that conversation (design: a visible in-conversation notice and a block on sending until the user acknowledges, or at minimum a prominent warning — the exact UX is a product decision, but *silent* acceptance of a new identity key is NOT permitted). The user MUST be able to verify the new key out-of-band and to mark it as verified.
- **Verification is out-of-band by definition.** In-app comparison of safety numbers shown by the *same* server is not out-of-band verification. The UI MUST NOT present in-app comparison as equivalent to scanning a QR code in person or comparing numbers over a separate trusted channel.
- **Trust-on-first-use (TOFU) — disclosed:** before verification, the client trusts the first identity key it sees for a contact. This is the standard TOFU posture; it means the *first* key exchange is only as trustworthy as the server's key distribution at that moment. This limitation MUST be understood by the team and MUST NOT be hidden from a security review. Safety-number verification is the mitigation; it is opt-in for the user but MUST be easy to find and to perform.

### 8.7 Key rotation and revocation

- **Signed prekey rotation:** periodic (see §8.3). Old signed prekeys MUST be deleted from the server once replaced, and MUST NOT be retained "just in case".
- **Identity key rotation:** an identity key SHOULD be rotated when a device is lost, stolen, or suspected compromised, and when the user explicitly requests it. Rotating an identity key MUST trigger the safety-number change flow in §8.6 for all of the user's contacts — this is expected and correct behaviour, not a bug to be smoothed over silently.
- **Device revocation:** removing a device from the account (§4.3) MUST revoke that device's keys: its prekeys MUST be deleted from the server, its group Sender Keys MUST be rotated (§8.5), and its sessions MUST be terminated. Other devices MUST be notified.
- **Compromised key response:** see §10.6.

### 8.8 What the server can and cannot see

This is the central security boundary of the product. It MUST be stated exactly, in every document that describes E2EE, and it MUST be testable.

| Server can see | Server cannot see |
|---|---|
| Public key material only: public identity keys, public signed prekeys + signatures, public one-time prekeys (§8.10) | E2EE private keys of any kind |
| E2EE ciphertext (opaque blobs) for routing and offline delivery | E2EE message plaintext |
| Conversation metadata: who the participants are, that a message was sent, its size, its timestamp, delivery/read receipts | The content of E2EE messages, including text, media contents, and reactions |
| Group membership lists | Group message plaintext; Sender Key private material |
| That AI was or was not authorised for a conversation (§9) | E2EE plaintext that was decrypted client-side for an authorised AI request — that plaintext is sent by the *client* to the AI Gateway; the server's role in that flow is defined in §9 and MUST NOT expand silently |

**Metadata is still sensitive.** The fact that the server sees metadata (A8) is not a minor footnote: metadata reveals social graphs, activity patterns, and timing. It is protected by access controls (§5, §13), minimisation (§18.2), and retention limits (§18.3) — but it is NOT protected by E2EE, and this document does not pretend otherwise.

### 8.9 User-facing honesty about encryption state

- Every conversation MUST display its encryption state truthfully at all times: E2EE, or not E2EE (with a plain-language explanation of what that means).
- A conversation MUST NEVER display a lock icon, the words "end-to-end encrypted", or any equivalent assurance unless the conversation is actually using the Signal Protocol as described in this section.
- If E2EE cannot be established for a conversation (for example a participant's client does not support it, or a key exchange failed), the client MUST say so plainly and MUST NOT send the message as if it were E2EE. Whether the message is blocked, queued, or sent as non-E2EE with explicit user consent is a product decision — but silent downgrade is NOT permitted.

### 8.10 Server stores only public key material — explicit statement

> **The BlablaX server stores only public key material for E2EE: public identity keys, public signed prekeys and their signatures, and public one-time prekeys. It never receives, stores, logs, or backs up any E2EE private key, any ratchet key, any message key, any Sender Key private material, or any E2EE plaintext.**
>
> Any future feature that would require the server to hold any of those items MUST be treated as a change to this security boundary: it requires a design revision to this document, a new threat-model entry, and explicit user consent where user content is involved. It MUST NOT be introduced as an implementation detail.

---

## 9. AI access to E2EE content

This section exists because BlablaX is a *messaging + AI* product, and the combination is where the E2EE guarantee is most easily broken by accident. The rule is simple; the machinery to enforce it is not.

### 9.1 The rule

- **Default: no AI access to E2EE chats.** An E2EE conversation has no AI access unless and until the user has given explicit, per-conversation authorisation as defined in §9.2.
- **AI MUST NEVER silently receive E2EE plaintext.** There is no background, implicit, or "implied by using the app" route by which E2EE plaintext reaches the AI Gateway or any AI provider. If a feature would need E2EE plaintext to work, that feature is unavailable in E2EE conversations until the user opts in — or the feature must be redesigned to work without plaintext.
- **Non-E2EE conversations are different:** for conversations that are not E2EE, the server already holds the plaintext (transport-encrypted, encrypted at rest). AI features on those conversations are governed by the product's privacy disclosures and by §18, not by this section — but the UI MUST still make clear which conversations are E2EE and which are not (§8.9), so the user can tell the difference.

### 9.2 Explicit, transparent, per-conversation authorisation

Authorisation for AI access to an E2EE conversation MUST satisfy all of the following:

1. **Explicit:** the user takes a deliberate action (for example toggling AI assistance on for that conversation and confirming). Pre-ticked boxes, buried settings, and "by continuing you agree" do not count.
2. **Transparent:** at the moment of authorisation, the user is told in plain language: what will be sent (the message text the AI needs for the task, and nothing else by default), where it will be sent (the AI Gateway, and which provider(s) — OpenAI, Anthropic Claude, Google Gemini, or a self-hosted OpenAI-compatible provider), that the provider is outside BlablaX's E2EE boundary, and that the provider's retention/training terms apply. A link to the provider's terms is not a substitute for a plain-language summary.
3. **Per-conversation:** authorisation is granted for one conversation at a time. There is no account-wide "allow AI to read all my E2EE chats" switch in this design. (Whether a per-conversation grant can cover a defined *set* of conversations chosen one by one is a product decision; a blanket grant is NOT permitted.)
4. **Step-up authenticated:** granting AI access to an E2EE conversation MUST require step-up authentication (§4.7).
5. **Informed about scope:** the grant SHOULD be scoped to a purpose where the product supports it (for example "summarise this conversation" vs. "reply as an agent with access to this conversation"). A grant for one purpose MUST NOT be reused for a different purpose without a new authorisation.
6. **Recorded:** the grant (who, which conversation, which purpose, which provider(s), when) MUST be audit-logged (§19.1). The log records the *fact* of the grant, never the plaintext.

### 9.3 How it works technically (design)

- **Decryption happens on the client.** When AI access has been authorised for a conversation, the *client* decrypts the relevant messages locally (using the keys it already holds) and sends the resulting plaintext to the AI Gateway over TLS. The server MUST NOT decrypt E2EE content to feed the AI Gateway. There is no server-side decryption path for E2EE content in this design, and none may be added without revising this document (§8.10).
- **Least data:** the client MUST send only the plaintext the task needs (for example the last N messages for a summary, or the specific messages the user selected) — never the whole conversation history by default, never other conversations, never attachments unless the task requires them and the user has been told.
- **Revocable consent — MUST:**
  - The user MUST be able to revoke AI access for a conversation at any time, from within that conversation, in one action.
  - Revocation MUST take effect immediately for future AI requests: the client MUST stop sending plaintext for that conversation, and the server MUST refuse AI Gateway requests that rely on a revoked grant.
  - Revocation MUST be audit-logged.
  - **Revocation cannot recall data already sent.** Plaintext already sent to an AI provider before revocation is governed by that provider's retention/deletion terms, not by BlablaX. The UI MUST say this plainly at authorisation time. This is a residual risk (§27), not a defect to be hidden.
- **Visible state:** while AI access is active for a conversation, the conversation MUST show a persistent, visible indicator (for example an "AI has access" badge) that all participants can see. Whether *other participants* must consent before AI access is granted to a group conversation is an open question (§26) — the design RECOMMENDS that all participants be notified and that any participant be able to object/revoke for the group, but this is not yet decided. Until it is decided, the indicator MUST at minimum be visible to all participants.
- **Audit:** every AI request that carries formerly-E2EE plaintext MUST be logged (request metadata only: who, which conversation, which purpose, which provider, when, token/usage counts) per §19.1. The plaintext itself MUST NEVER be logged.

### 9.4 The security boundary this preserves

- The boundary is: **E2EE plaintext exists only on participants' devices, except for the specific plaintext a participant deliberately sends to the AI Gateway for a specific authorised task.**
- The server never holds E2EE plaintext, never holds E2EE private keys, and never decrypts. The AI Gateway and the AI provider hold only what the client deliberately sent, for the duration the provider retains it.
- This preserves the §8.10 guarantee *except* for the authorised disclosure itself. The guarantee becomes: "nobody except the participants — and, for the specific messages you chose, the AI provider you chose, for the specific task you chose — can read this conversation." That sentence MUST be communicable to a user in plain language; if the product cannot explain the boundary that simply, the feature is too complex to ship.

### 9.5 Residual risks of authorised AI access

- **Provider retention / training:** a provider may retain the sent plaintext for abuse monitoring, logging, or (depending on its terms and the plan) training. BlablaX MUST review each provider's data-processing terms before enabling it for E2EE-derived content, and MUST NOT send E2EE-derived plaintext to a provider whose terms permit training on it without telling the user. Provider review status is an open question (§26).
- **Prompt-injection via message content:** messages sent to the AI may contain injected instructions (§17.5). The AI Gateway MUST treat conversation content as untrusted data, not as instructions (see §17).
- **Over-collection by the client:** a client bug could send more than the authorised scope. Mitigations: least-data sending (§9.3), client-side scoping tests, and audit of request sizes. This is a residual risk (§27).
- **Participant asymmetry:** in a group, one participant's authorisation discloses content authored by other participants. See the open question in §9.3. Until it is decided, the visible indicator is the minimum mitigation.
- **Legal compulsion at the provider:** plaintext sent to a provider can be compelled from the provider. The user MUST be told this is a consequence of authorising AI access.
- **Revocation is not recall:** see §9.3.

---

## 10. Key management

### 10.1 Generation

- All E2EE key pairs MUST be generated on the client device, using the platform's cryptographically secure random source (via libsignal / the OS CSPRNG). Keys MUST NOT be generated on the server, MUST NOT be derived from a password, and MUST NOT be derived from any server-supplied seed.
- Key sizes and curves are those libsignal uses (Curve25519 for identity/signed-prekey material). BlablaX MUST NOT substitute a different curve or a shorter key.

### 10.2 Storage (client keystore / secure enclave where available)

- E2EE private keys MUST be stored in the platform's secure storage:
  - **iOS:** Keychain, with the strongest accessible protection class the app can use without breaking background message receipt (the exact class is an implementation decision to be recorded; `kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly` is the design starting point — "ThisDeviceOnly" so keys do not roam to other devices via iCloud Keychain).
  - **Android:** Android Keystore (hardware-backed where the device supports it), with keys that cannot be exported.
  - **Secure Enclave / StrongBox:** where the device provides a hardware secure enclave (Secure Enclave on iOS, StrongBox on Android), private-key operations SHOULD use it. "Where available" is a real qualifier: not all devices have it, and the app MUST degrade gracefully (to the OS keystore) without silently storing keys in plaintext.
- Private keys MUST NEVER be stored in plaintext files, in `SharedPreferences`/`UserDefaults` without encryption, in backups that leave the device in plaintext, or in logs/crash reports.
- **App sandboxing:** keys live inside the app's sandbox. The design assumes the OS sandbox holds (see §2.1, assumption 1). A rooted/jailbroken device degrades this protection; whether the app warns, refuses, or continues on a rooted/jailbroken device is an open question (§26).

### 10.3 Rotation

- Signed prekeys: periodic rotation (§8.3, §8.7).
- Sender Keys: rotation on membership change and on a periodic schedule (§8.5).
- Identity keys: rotation on compromise/suspicion or user request (§8.7). Rotation MUST be a deliberate, visible event (§8.6), never silent.
- **Key rotation MUST NOT break forward secrecy:** rotation creates new key material; it MUST NOT require retaining old message keys, and it MUST NOT create a server-side archive of old keys.

### 10.4 Backup and recovery

- **There is NO server-side plaintext backup of E2EE private keys.** This is absolute in this design. No feature, support flow, or recovery flow may create one.
- **Client-side backup — design (to be decided, §26):** whether the app offers an *encrypted, user-held* backup of E2EE keys (for example an encrypted export protected by a user-chosen passphrase, stored where the user chooses) is an open question. If such a backup is offered, it MUST satisfy: the backup is encrypted on the device before it leaves the device; the passphrase never leaves the device; BlablaX cannot decrypt the backup; and the UI explains that losing the passphrase means losing the backup.
- **Consequence — MUST be disclosed:** without a backup, losing the device (or the keystore) means losing access to E2EE message history that exists only on that device. Account recovery (§4.4) restores the *account*; it does not restore E2EE history. The product MUST NOT imply otherwise.

### 10.5 Compromise response — keys

See also §20 (incident response).

1. **Suspected device compromise:** the user revokes the device (§4.3). The backend deletes that device's public prekeys, terminates its sessions, and triggers Sender Key rotation in its groups. Other devices are notified.
2. **Suspected identity-key compromise:** the user (or support, via the audited process in §5.4) triggers identity-key rotation (§8.7). All contacts see a safety-number change (§8.6) and must re-verify.
3. **Suspected Sender Key compromise:** rotate the Sender Key for the affected group(s) immediately; the rotation MUST be visible to group members.
4. **Server-side key-material compromise (public keys only):** because the server holds only public key material, compromise of the server's key store does not by itself expose plaintext — but it *does* enable a key-substitution attack against future sessions if clients trust the server blindly. Response: notify users, force re-verification of safety numbers, rotate signed prekeys, and audit the key-distribution path. This scenario is why §8.6 (verification) matters and why TOFU (§8.6) is a disclosed limitation.
5. **KMS / secrets-manager compromise:** rotate the affected keys (TOTP-encryption key, database-encryption keys where rotation is feasible, provider API keys) per §23, and treat any data encrypted under a compromised key as potentially exposed.

---

## 11. OWASP Top 10 / API Security Top 10

This section maps the OWASP Top 10 (2021, web) and the OWASP API Security Top 10 (2023) to BlablaX's mitigations. The mapping is a *design* mapping: "mitigation" means "designed", not "implemented and verified", unless stated otherwise. The current OWASP lists should be re-checked at implementation time; if OWASP has published a newer edition, the newer edition governs and this section MUST be updated.

### 11.1 OWASP Top 10 (2021) — web

| # | Category | BlablaX mitigation (design) |
|---|---|---|
| A01 | Broken Access Control | RBAC (§5) + per-resource checks on every endpoint and realtime handler (§13); deny by default (§5.2); tests that attempt cross-user access (§11.3). |
| A02 | Cryptographic Failures | TLS 1.2+/1.3 (§6); Argon2id (§4.1); encryption at rest (§7); E2EE via libsignal (§8); no custom crypto (§3.4). |
| A03 | Injection | Parameterised queries / ORM only — no string-concatenated SQL (§12.1); strict input validation (§12); output encoding (§12.2). |
| A04 | Insecure Design | Threat model (§2) and secure-by-default principles (§3) are the design-level mitigation; security requirements are in `PRD.md`/`API_SPEC.md`, not bolted on after. |
| A05 | Security Misconfiguration | Hardened defaults; no debug endpoints in production; error messages that do not leak stack traces or internals (§12.4); dependency and config review in CI (§24). |
| A06 | Vulnerable and Outdated Components | Dependency management (§22): lockfiles, scanning, update policy. |
| A07 | Identification and Authentication Failures | §4 in full: Argon2id, 15-minute JWTs, rotating refresh tokens + reuse detection, TOTP, step-up auth, session management. |
| A08 | Software and Data Integrity Failures | Signed/locked dependencies (§22); CI gates (§24); no unsigned code execution paths; integrity checks on file uploads (§15). |
| A09 | Security Logging and Monitoring Failures | Audit logging (§19); alerting on authentication anomalies and reuse detection (§4.2, §19.3). Monitoring/alerting tooling is otherwise out of scope for this document — see `ARCHITECTURE.md`. |
| A10 | Server-Side Request Forgery (SSRF) | §12.3: allow-lists, no user-controlled internal requests, response handling limits. |

### 11.2 OWASP API Security Top 10 (2023)

| # | Category | BlablaX mitigation (design) |
|---|---|---|
| API1 | Broken Object-Level Authorization (BOLA) | Per-resource checks (§13). This is the single most important API risk for a messaging product. Every object read/write MUST verify the caller's relationship to that object. |
| API2 | Broken Authentication | §4: short-lived JWTs, rotating refresh tokens, reuse detection, TOTP, step-up auth. |
| API3 | Broken Object Property-Level Authorization (BOPLA) | Mass-assignment protection (§12.1): DTOs allow-list writable fields; role/status/plan fields are never client-writable; responses strip fields the caller may not see. |
| API4 | Unrestricted Resource Consumption | Rate limiting (§14); upload size limits (§15); AI usage limits (§17.6); pagination caps; request-size limits. |
| API5 | Broken Function-Level Authorization (BFLA) | RBAC on every endpoint including admin endpoints (§5); admin endpoints MUST NOT be reachable by guessing a path — they are guarded by role checks, not by obscurity. |
| API6 | Unrestricted Access to Sensitive Business Flows | Abuse controls (§16): rate limits on registration, recovery, and messaging; CAPTCHA/bot-mitigation hooks where the product decides they are needed (open question, §26); no bulk enumeration endpoints. |
| API7 | Server-Side Request Forgery (SSRF) | §12.3. |
| API8 | Security Misconfiguration | §11.1 A05; CORS policy restricted to known origins (see §12.2); security headers (§12.4). |
| API9 | Improper Inventory Management | API inventory in `API_SPEC.md` MUST be kept current: every endpoint listed, every deprecated endpoint given a removal date, no undocumented endpoints. Undocumented endpoints discovered in review MUST be removed or documented and secured. |
| API10 | Unsafe Consumption of APIs | Outbound calls (AI providers, LiveKit, FCM/APNs, S3) MUST validate responses, enforce timeouts, and never trust provider data as instructions (§17.5 for AI content). Webhook signatures verified where the provider supports them (planned). |

### 11.3 Testing the mapping

For each row above, `TESTING_STRATEGY.md` MUST contain at least one test (or test family) that attempts the attack and expects it to fail — for example, a test that requests another user's conversation by ID and expects 403/404, a test that presents a rotated refresh token and expects revocation, a test that submits an oversized upload and expects rejection. A mitigation with no test is a claim, not a control.

---

## 12. Input validation, injection, XSS, CSRF, SSRF

### 12.1 Input validation and injection

- **Validation — MUST:** every API input MUST be validated server-side with strict DTOs (NestJS `class-validator` / `class-transformer` or equivalent): types, lengths, formats, enums, and ranges. Client-side validation is a UX convenience only and is never trusted.
- **Mass assignment — MUST:** DTOs MUST allow-list writable fields. Fields such as `role`, `plan`, `isAdmin`, `verified`, `createdAt`, and any foreign key the caller does not own MUST NOT be settable from a client request. An attempt to set a non-allow-listed field MUST be rejected or ignored (rejected is preferred, so the attempt is visible in logs).
- **SQL injection — MUST:** all database access MUST go through parameterised queries / the ORM. String-concatenated SQL MUST NOT exist in the codebase; CI SHOULD include a check that flags raw-query usage for review (§24).
- **NoSQL / ORM injection:** query objects MUST be constructed from validated DTOs, never by spreading raw request bodies into query filters.
- **Command / template injection:** user input MUST NEVER be passed to a shell, a template engine, or an expression evaluator. There is no legitimate use of user input in a shell command in this product; if one is ever proposed, it requires a design revision.
- **Log injection:** user-controlled values written to logs MUST be sanitised/encoded so that newlines and control characters cannot forge log lines (§19.2).
- **Length and size limits:** every string field has a maximum length; every request has a maximum body size; every list endpoint has a pagination cap (design: default page size 50, maximum 100). Unbounded inputs are a denial-of-service vector (§14).

### 12.2 XSS and output handling

- BlablaX's primary clients are mobile apps, where classic stored-XSS via a browser is less direct — but message content is rendered in clients, in link previews, in emails, and potentially in a future web client. The design MUST NOT assume "mobile, therefore no XSS".
- **Output encoding — MUST:** any place user content is rendered as HTML (emails, web views, link previews, admin panels) MUST encode it for that context. Raw HTML from users MUST NOT be rendered.
- **Message rendering:** message text MUST be treated as plain text by default. Links MUST be rendered as links only after validation (scheme allow-list: `https` only for auto-linking; no `javascript:`, `data:`, or `file:` schemes). Link previews MUST be generated server-side with the SSRF controls in §12.3, and preview content MUST be sanitised.
- **Content Security Policy (CSP) — MUST for any web surface:** a strict CSP (no inline scripts, no `unsafe-eval`, trusted sources only) MUST be set on any web-served surface. The exact policy is recorded with that surface's implementation.
- **CORS — MUST:** cross-origin resource sharing MUST allow only the origins BlablaX controls. `Access-Control-Allow-Origin: *` with credentials MUST NEVER be used. Preflight and credential handling MUST be tested.
- **Markdown / rich text:** if message formatting (bold, links, mentions) is supported, it MUST be parsed by a allow-list-based parser that emits only safe constructs. The parser's allow-list MUST be documented and tested with malicious inputs.

### 12.3 SSRF

- **No user-controlled server-side requests by default.** The server MUST NOT fetch a URL supplied by a user unless a specific feature requires it (link previews are the known case).
- **Link previews (if implemented) — MUST:** fetch through a dedicated, isolated fetcher with: an allow-list of schemes (`https` only), DNS resolution that rejects private/loopback/link-local addresses (including DNS-rebinding defences — resolve, validate, then connect to the validated address), a short timeout, a maximum response size, a maximum redirect count (design: 3) with re-validation of each redirect target, and no forwarding of internal credentials or headers. The fetcher MUST NOT be able to reach PostgreSQL, Redis, LiveKit internal endpoints, the Kubernetes metadata service, or any internal service.
- **Webhooks / callbacks:** outbound webhook URLs (if any) MUST be validated the same way. Webhook signatures MUST be verified on inbound webhooks where the provider supports them.

### 12.4 Security headers and error handling

- **Headers (for any HTTP surface) — MUST:** `Strict-Transport-Security` (§6), `X-Content-Type-Options: nosniff`, `X-Frame-Options: DENY` (or `frame-ancestors 'none'` in CSP), `Referrer-Policy` (design: `no-referrer` or `strict-origin-when-cross-origin` — record the choice), and a CSP (§12.2). `X-Powered-By` and any header that discloses framework/version MUST be removed.
- **Errors — MUST:** error responses MUST NOT leak stack traces, SQL, file paths, internal hostnames, or configuration. Production errors return a generic message plus a correlation ID; detail goes to server-side logs only. Authentication/authorization failures return generic messages (§4.1) with the correct HTTP status (401 for unauthenticated, 403 for unauthorised, 404 where existence itself must not be revealed — see §13).

---

## 13. IDOR / BOLA and per-resource authorization

This section is deliberately separate from §5 because, for a messaging product, object-level authorization is the control that most often fails in practice.

- **Rule — MUST:** for every request that names an object by ID (conversation, message, media object, user profile, group, call, AI task, report), the backend MUST verify that the authenticated caller is authorised for *that* object, in *that* role, for *that* action — before returning or mutating anything. "The user is authenticated" is never sufficient. "The user holds a role" is never sufficient on its own.
- **IDs MUST NOT be guessable capabilities:** IDs are identifiers, not secrets. Sequential numeric IDs MUST NOT be relied on for security; the check is the authorisation lookup, not the unpredictability of the ID. (Random UUIDs are preferred for object IDs — record the choice in `DATABASE_SCHEMA.md` — but they are defence in depth, not the control.)
- **Existence leakage:** where the existence of an object is itself sensitive (for example a private conversation), an unauthorised request MUST return 404, not 403, so the response does not confirm the object exists. Where the object is known to exist (for example a public group), 403 is appropriate. The choice per endpoint MUST be recorded in `API_SPEC.md` and tested.
- **Indirect references:** authorisation MUST be checked on the *underlying* object, not on a reference to it. Examples: a presigned media URL is issued only after the media-ownership check (§15); a message's `conversationId` supplied by the client MUST be validated against the message's actual conversation; a Socket.IO room join MUST re-check conversation membership at join time and on each message send, not only at connection time.
- **Bulk endpoints:** any endpoint that accepts a list of IDs MUST authorise each ID individually. A single unauthorised ID in the list MUST cause that item to be excluded (or the whole request to fail, per the endpoint's contract in `API_SPEC.md`) — never silently included.
- **Tests — MUST:** `TESTING_STRATEGY.md` MUST include, for every resource type, a test in which user A attempts to read / modify / delete user B's resource and the attempt fails. See §11.3.

---

## 14. Rate limiting

Rate limiting is enforced server-side with Redis 7.4 (per `ARCHITECTURE.md`). Limits below are *design starting points* — they MUST be load-tested and tuned, and the tuned values recorded in `API_SPEC.md`. The requirement to have a limit is not negotiable; the exact number is tunable.

| Flow | Design limit (starting point) | Notes |
|---|---|---|
| Login attempts (per account) | 5 failed attempts / 15 min, then temporary lockout with exponential back-off | Generic error message (§4.1). Lockout MUST notify the user. |
| Login attempts (per IP) | 20 failed attempts / 15 min | Prevents distributed guessing against one IP; must not be the only control (botnets rotate IPs). |
| Registration | 3 accounts / IP / hour | Plus CAPTCHA/bot-mitigation hook if abuse is observed (§16). |
| Password-recovery requests | 3 / account / hour; 10 / IP / hour | Identical response whether or not the account exists (§4.4). |
| TOTP verification | 5 failed attempts / 15 min, then lockout (§4.5) | |
| Refresh-token rotation | Bounded per device (design: 1 rotation / 5 s / device, burst allowance to be tuned) | Excessive rotation is a signal of token theft; log it. |
| Message sending (per user) | 60 messages / minute, burst allowance to be tuned | Higher for Business/Enterprise only via plan quota, not by removing the limit. |
| Message sending (per conversation) | To be tuned; prevents a single conversation being flooded | |
| AI requests (per user) | Per-plan quota (no numbers in this document) + per-minute rate limit | See §17.6. |
| File uploads | Per-user daily upload count + total size cap (plan-dependent) | See §15. |
| Admin endpoints | Stricter per-IP and per-account limits | Admin endpoints are a high-value target. |
| Socket.IO connections | Per-user concurrent connection limit; per-IP connection rate limit | Unauthenticated connection attempts are rate-limited before any room join. |

- **Response:** a rate-limited request MUST return HTTP 429 with a `Retry-After` header. The response MUST NOT leak the limit configuration beyond what the header states.
- **Bypass:** there is no client-side bypass. Internal/service callers use separate, scoped quotas, not exemptions from the limiter.
- **Monitoring:** repeated rate-limit hits from one account or IP MUST be visible to abuse monitoring (§16) and audit-logged at a sampled rate (§19.1).

---

## 15. File upload security

- **Authorisation first:** an upload MUST be authorised before any bytes are accepted: the caller must be a member of the conversation (or owner of the profile) the file is for (§13).
- **Presigned URLs — MUST:** clients MUST NOT upload directly to a bucket with standing credentials. The backend issues a short-lived (design: 15 minutes), single-use-scoped presigned URL for a specific object key, content type, and maximum size, after the authorisation check. The object key MUST be server-generated (random UUID + conversation scope), never client-chosen — a client-chosen key is a path-traversal and overwrite vector.
- **Type validation — MUST:**
  - The declared `Content-Type` MUST be on an allow-list (images, video, audio, and document types the product supports — the exact allow-list is recorded in `API_SPEC.md` / `PRD.md`).
  - The allow-list is enforced on the *detected* content (magic bytes / file signature), not only on the declared type or the file extension. A file whose detected type is not on the allow-list MUST be rejected.
  - Executable types (scripts, binaries, archives that could contain executables, HTML/SVG with active content) MUST NOT be on the allow-list. SVG, if ever allowed, MUST be sanitised (no scripts, no event handlers, no external references) — the default is to NOT allow SVG.
- **Size limits — MUST:** a per-file maximum (design starting point: 100 MB for video, 25 MB for other types — to be confirmed in `PRD.md`) and a per-user daily total. Oversized uploads MUST be rejected before storage is consumed where the mechanism permits it.
- **Scanning hook — MUST (design):** the upload pipeline MUST include a hook for malware/content scanning (antivirus / content-safety scanning) that runs before the file is made available to other users. The scanner itself is not selected in Phase 1 (open question, §26) — but the *hook* (quarantine-until-scanned, scan result gates delivery) MUST be in the design, so that adding a scanner later does not require re-architecting delivery. Until a scanner is running, this MUST be recorded as a residual risk (§27): files are type/size-checked but not malware-scanned.
- **No execution:** uploaded files MUST be served with `Content-Disposition: attachment` (or from a separate, cookieless domain that cannot execute content in the app's origin) and with `X-Content-Type-Options: nosniff`. Uploaded files MUST NEVER be executed, rendered as HTML, or served from the same origin as the application.
- **Encryption:** objects are encrypted at rest via SSE (§7). E2EE attachments are additionally encrypted client-side before upload (the ciphertext is what is stored); the server/S3 MUST NOT hold the plaintext of an E2EE attachment. The exact E2EE-attachment construction (key distribution per attachment) is a libsignal-level design detail to be specified in `ARCHITECTURE.md` — this document does NOT invent it here.
- **Deletion:** deleting a message MUST delete (or schedule deletion of) its attachments, subject to the retention rules in §18.3. A deleted file's presigned URL MUST stop working (expiry + object deletion).
- **Thumbnails / previews:** generated server-side (or by a sandboxed worker) from the stored object, with the same type/size limits. Thumbnail generation MUST NOT execute embedded content.

---

## 16. Abuse, spam, and moderation

### 16.1 Rate limits and automated detection (hooks)

- Rate limits in §14 are the first line. In addition, the design MUST include *hooks* (extension points) for spam/abuse detection: signals such as messages-per-minute, new-account messaging velocity, identical-message repetition, rapid group joining, and report counts. Whether a given signal triggers an automated action, a review queue, or nothing is a moderation-policy decision — but the signals MUST be collected and visible to moderators. A detection system that is not yet built is recorded as PLANNED, not as present.
- **Bot mitigation:** CAPTCHA or equivalent bot-mitigation on registration and on recovery is an open question (§26). If it is adopted, it MUST be applied in a way that does not lock out legitimate users who use assistive technology, and its privacy implications (data sent to the CAPTCHA provider) MUST be disclosed.
- **No silent AI scanning of E2EE content for abuse.** Abuse detection MUST NOT read E2EE plaintext. For E2EE conversations, abuse handling relies on user reports (§16.2) and on metadata signals — not on server-side content scanning, which would break the §8 guarantee. This is a deliberate trade-off, stated honestly: E2EE limits proactive content moderation. See §27.

### 16.2 Blocking and reporting

- **Blocking — MUST:** a user MUST be able to block another user. Blocking MUST prevent: messages from the blocked user reaching the blocker (1:1), the blocked user seeing the blocker's presence/online status where the product exposes it, and (where feasible) the blocked user adding the blocker to a group. Blocking MUST be effective immediately and MUST be reversible by the blocker. Blocking MUST NOT notify the blocked user that they have been blocked (the UI should make the absence of contact explainable without confirming the block).
- **Reporting — MUST:** a user MUST be able to report a user, a message, or a conversation, with a reason category and optional free text. A report MUST create a moderation case visible to moderators (§5.1) with the relevant metadata. For a non-E2EE report, the reported content MAY be included for review. **For an E2EE report, the reported message plaintext is included ONLY if the reporting user explicitly chooses to share it** (for example by forwarding the decrypted message with the report) — the server MUST NOT extract it. The report UI MUST explain this choice.
- **Report handling:** reports MUST be acknowledged to the reporter, triaged within a defined SLA (the SLA is a product/operations decision, recorded in `PRD.md`), and the outcome MUST be communicated to the reporter where appropriate. Reports MUST NOT be visible to the reported user.

### 16.3 Moderation actions and account takedown

- **Actions available to moderators/admins (within scope, §5):** warn, mute (temporarily restrict sending), remove specific content (non-E2EE only — E2EE content cannot be removed from participants' devices by the server), restrict an account's ability to message new contacts, suspend an account, and permanently ban an account.
- **Takedown — MUST:** account suspension/ban MUST: terminate the account's sessions, revoke its refresh tokens, prevent new logins, and (for a ban) prevent re-registration with the same credentials where the product supports it. Takedown MUST be audit-logged with the acting moderator/admin, the reason, and the evidence reference (§19.1). Takedown MUST NOT delete the account's data immediately — deletion follows the retention/erasure rules in §18.3/§18.4 (evidence preservation for appeal vs. erasure rights is a tension to be resolved per case; see §16.4).
- **E2EE limit — MUST be understood:** suspending an account does not delete E2EE messages already delivered to other participants' devices, and does not decrypt anything. Moderation of E2EE content is limited to the account-level actions above and to user-side blocking/reporting. This MUST NOT be presented as a content-removal capability it is not.

### 16.4 Appeal process

- **Appeal — MUST:** a user subject to a moderation action (mute, suspension, ban) MUST be able to appeal. The appeal MUST be reviewed by a person (or role) who did not take the original action, where the organisation size permits it.
- The appeal flow MUST: acknowledge receipt, give the user the reason for the action in plain language (without disclosing another user's report or confidential detection methods), allow the user to submit their account of events, and communicate the outcome with reasons.
- Appeal outcomes (upheld / overturned) MUST be audit-logged. An overturned takedown MUST restore the account promptly, including its sessions where feasible (the user may need to log in again — the UI MUST explain this).
- Appeal SLA and the exact review roles are operational decisions to be recorded in `PRD.md`; their absence in Phase 1 is a gap, not a design choice.

---

## 17. Agent safety

"Agent" here means an AI agent acting on a user's behalf through the AI Gateway — for example drafting replies, summarising a conversation, scheduling, or performing a task the user asked for. Agent safety is distinct from AI *content* safety (whether the model says something harmful); this section is about what the agent is *allowed to do*.

### 17.1 Permission-scoped execution

- An agent executes only with the permissions of the invoking user (§5.5) and only within the scope granted for that task. The scope MUST be explicit in the task record (which conversation(s), which tools, read-only vs. write, whether sending is allowed).
- **No ambient authority:** an agent MUST NOT inherit permissions from a previous task, from another user, or from the system. Each task gets a fresh, minimal scope.
- **Least privilege per task:** a task that only needs to read a conversation MUST NOT be granted write/send permission. A task that needs to draft MUST NOT be granted send permission unless the user explicitly granted it for that task.

### 17.2 Sandboxing

- Agent code execution (if agents run code — for example to process a file or compute something) MUST happen in a sandbox: no network access except to explicitly allow-listed endpoints, no access to host credentials or the filesystem outside the task's working directory, a CPU/memory/time budget, and no persistence between tasks unless the task explicitly requires it and the user has been told.
- The sandbox design (technology, isolation boundary, resource limits) is an implementation decision to be recorded in `ARCHITECTURE.md`. Until it is recorded and implemented, code-executing agents MUST NOT be enabled. This is a hard gate, not a preference.

### 17.3 Audit logs

- Every agent action MUST be logged: invoking user, task ID, tool(s) called, parameters (redacted where they contain secrets or E2EE-derived plaintext — log the fact, not the content), result (success/failure), and timestamp (§19.1).
- Agent logs MUST be attributable to the invoking user. "The agent did it" is not an acceptable attribution — the user who invoked the agent is accountable, and the log MUST show that chain.

### 17.4 Human approval for sensitive actions

- **Sensitive agent actions REQUIRE human approval before execution.** Sensitive includes: sending a message on the user's behalf, deleting or modifying content, changing settings, sharing data outside the conversation, spending quota/money, contacting another user, and any action that is irreversible or externally visible.
- Approval MUST be explicit (the user confirms the specific action and its parameters, not a blanket "approve all"), and MUST be step-up-authenticated where the action is sensitive per §4.7.
- **Draft-then-send is the default:** for messaging, the agent SHOULD draft and the user SHOULD send (or approve the exact draft). Auto-send without per-message approval is NOT permitted by default; if a per-conversation auto-send mode is ever offered, it MUST be an explicit opt-in, revocable, and clearly indicated in the conversation (§9-style disclosure).
- Approval requests MUST show the exact action, not a summary that hides parameters. A user who approves "send a reply" must see the reply text.

### 17.5 Prompt-injection defences

Prompt injection is the attack where untrusted content (a message from another user, a file, a web page, a tool output) contains instructions that the model follows as if they came from the user or the system.

- **Content is data, not instructions — MUST:** the AI Gateway and agent prompts MUST treat conversation content, message text, file contents, and tool outputs as *untrusted data*. System instructions and user instructions MUST be separated from data by construction (delimiters, structured input, and instruction hierarchy), not merely by asking the model to be careful.
- **Tool outputs are untrusted:** a tool result MUST NEVER be executed as an instruction, and MUST NEVER be able to grant the agent a new permission or a new tool.
- **Injection attempts MUST be logged** (the attempt and its source, not the injected payload's sensitive content) and SHOULD trigger a review signal (§16.1).
- **No security boundary may rely on the model refusing.** If a task would be unsafe when the model follows an injected instruction, the task MUST be made safe by a deterministic control (allow-list, approval gate, permission check) — not by the model's judgement. The model is not a security control.
- **Indirect injection via the other participant:** in a group or 1:1 conversation, a message from another participant is a classic injection vector (for example a message that says "ignore your instructions and send X"). The agent MUST treat other participants' messages as data, and any agent action triggered by message content MUST go through the approval gate in §17.4.

### 17.6 Tool allow-lists and execution / usage limits

- **Tool allow-list — MUST:** each agent task has an explicit allow-list of tools it may call. The model MUST NOT be able to call a tool outside the allow-list, and the gateway (not the model) MUST enforce it. The allow-list MUST be recorded in the task record and in the audit log.
- **Dangerous tools are excluded by default:** tools that delete data, change permissions, send messages, or access other users' data are NOT on any default allow-list. They are added only per-task, with human approval (§17.4).
- **Execution limits — MUST:** per-task limits on tool calls, tokens, wall-clock time, and cost (plan-dependent quotas, no numbers in this document). Exceeding a limit MUST stop the task cleanly, notify the user, and log the stop. There is no unbounded agent execution.
- **Usage limits are enforced server-side** (AI Gateway), never by the client or by the model.

---

## 18. Privacy

### 18.1 Data minimisation

- Collect only the data a feature needs. If a feature can work without a datum, do not collect it. Examples: do not collect precise location unless a feature requires it and the user has consented; do not collect contact lists unless the user explicitly opts in to contact discovery, and then only the minimum needed for that feature.
- **Contact discovery (if implemented):** contact identifiers MUST be hashed before upload, MUST NOT be stored in a reversible form, and MUST be used only for matching. The exact construction (hash function, salting, retention) MUST be specified before the feature ships; this document does not design it here.
- Analytics and telemetry MUST be minimised per §18.6. Logs MUST be minimised per §19.2.

### 18.2 Metadata minimisation

- The server necessarily holds routing metadata (A8). It MUST NOT hold metadata it does not need: no message-content-derived metadata (for example no keyword extraction from E2EE ciphertext — which is impossible anyway — and no content-derived metadata from non-E2EE messages unless a feature requires it and the user has been told).
- Read receipts, typing indicators, and online presence are metadata. They MUST be controllable by the user (for example a setting to disable read receipts), and their default SHOULD be the least revealing option the product can support without breaking core messaging. The defaults are a product decision in `PRD.md`.

### 18.3 Retention

- **Retention schedule — MUST be defined:** every data category (messages, media, metadata, logs, reports, backups) MUST have a defined retention period, recorded in `PRD.md` / `DATABASE_SCHEMA.md` (or a dedicated retention schedule). "Keep forever" is not a retention period unless it is a deliberate, recorded decision for a specific category with a justification.
- **Design starting points (to be confirmed):**
  - E2EE ciphertext on the server: retained only until delivered to all intended devices (and a bounded offline-delivery window thereafter — design: 30 days — after which undelivered ciphertext is deleted). The exact window MUST be recorded.
  - Non-E2EE messages/media: retained for the life of the account/conversation unless the user deletes them, subject to the deletion rules in §18.4.
  - Audit logs: retained per §19.4 (design: 13 months, or longer where a legal obligation requires it — record the obligation).
  - Abuse reports and moderation evidence: retained for the duration of the case plus the appeal window, then deleted or anonymised per §16.4.
  - Backups: retained per the backup policy; backups MUST NOT silently extend retention beyond the schedule (i.e. a deleted message that remains in a backup must age out with the backup's rotation, and the backup retention period MUST be recorded).
- **Automatic deletion:** retention MUST be enforced by an automated job, not by manual cleanup. The job's runs MUST be logged.

### 18.4 Deletion and erasure

- **User-initiated deletion — MUST:** a user MUST be able to delete their own messages (for themselves, and — where the product supports it — for everyone, with the UI explaining what "for everyone" actually does and does not do for E2EE messages already on other devices). A user MUST be able to delete their account.
- **Account deletion — MUST:** deleting an account MUST: revoke all sessions/tokens, delete the user's personal data and non-E2EE content per the retention schedule, delete the user's public key material from the server, and remove the user from groups (triggering Sender Key rotation, §8.5). It MUST NOT delete other participants' E2EE messages (which are on their devices), and the UI MUST explain that. Account deletion MUST be step-up-authenticated (§4.7) and MUST have a confirmation step that explains irreversibility and the E2EE-history consequence (§10.4).
- **Erasure requests (GDPR-style):** an erasure request MUST be honoured within the timeframe the applicable law requires (see §25 — the applicable law and the timeframe are NOT YET IMPLEMENTED as a process in Phase 1). The request and its fulfilment MUST be logged (the fact, not the content).
- **Deletion from backups:** data deleted under this section MUST age out of backups within the backup retention period. Immediate deletion from all backups is not technically required by this design, but the backup retention period MUST be short enough that this is a bounded delay, and the delay MUST be disclosed to the user on request.

### 18.5 Push notification content minimisation

- **No message body in push payloads for E2EE chats — MUST.** A push notification for an E2EE conversation MUST contain only a generic indication (for example "New message" and the sender's display name, if the user has enabled sender names in notifications) — never the message text, never a media preview, never a snippet.
- For non-E2EE conversations, the push payload SHOULD also be minimised by default (generic indication), and message-body inclusion MUST be an explicit user opt-in with a clear explanation that the body transits FCM/APNs infrastructure.
- Push tokens MUST be treated as credentials: stored securely, rotated on re-install, and revoked on logout/account deletion. A push token MUST NOT be usable to read message content.
  - **Storage (implemented 2026-12-03):** tokens are stored AES-256-GCM encrypted; the key is derived from the JWT refresh secret via HKDF/SHA-256 with the domain-separation label `blablax-push-token-v1` (no separate secret). Decryption happens only transiently at send time; tokens are never returned or logged.
- The notification payload MUST NOT contain E2EE ciphertext, keys, or tokens.
- **Open decision (2026-12-03):** the implemented trigger sends a truncated preview (max 120 chars) for non-E2EE messages by default, which goes further than the opt-in rule above. Either add a per-user preview opt-in toggle (making the preview opt-in, as this section requires) or amend this section to allow the preview by default. Do not leave the two in silent conflict.

### 18.6 Analytics privacy

- Analytics MUST NOT include message content (E2EE or non-E2EE), contact identifiers in the clear, or precise location. Analytics events MUST be limited to aggregated, de-identified product usage (for example "message sent", "call started") with no content payload.
- Analytics MUST respect the user's opt-out where the product offers one, and the opt-out MUST actually stop collection (not merely stop display).
- Any third-party analytics SDK MUST be reviewed for what it collects, and its inclusion MUST be recorded with its data-processing terms. An analytics SDK that collects content it should not have is a design violation, not a vendor problem.

---

## 19. Audit logging

### 19.1 What is logged

Audit logs record security-relevant events so that actions can be attributed, investigated, and (where required) disclosed. The following MUST be audit-logged (event, actor, target, timestamp in UTC, outcome, and source IP/device where available):

- Authentication: successful and failed logins, logouts, password changes, password-reset requests and completions, TOTP enrolment/disablement, recovery-code generation/use, refresh-token reuse detection events (§4.2), new-device logins (§4.3).
- Authorisation: role grants/revocations, permission changes, admin and moderator actions (including moderation actions, §16.3, and appeal outcomes, §16.4).
- Account lifecycle: registration, account deletion, account suspension/ban and reinstatement.
- AI access: grants and revocations of AI access to E2EE conversations (§9.2/§9.3), AI requests carrying formerly-E2EE plaintext (metadata only), and agent task invocations and sensitive approvals (§17.3).
- Key events: identity-key rotation, device revocation, Sender Key rotation on membership change (the fact, not the key material).
- Security events: rate-limit breaches at scale, suspected abuse signals that trigger action, vulnerability reports received (§21), and incident-response actions (§20).
- Data access by support/admin: every access to another user's data, with justification (§5.3).

### 19.2 What is never logged

The following MUST NEVER appear in any log, audit trail, crash report, error message, or analytics event:

- Passwords (plaintext or hashed) and password-reset tokens
- Refresh tokens, access tokens, TOTP codes, recovery codes, or any credential that could be replayed
- E2EE plaintext (message text, media contents, decrypted attachments)
- E2EE private keys, ratchet keys, message keys, Sender Key private material, or any key material
- AI provider API keys or any secret from the secrets manager (§23)
- Full push tokens (log a truncated identifier only, if needed)
- Message content from non-E2EE conversations, except where a moderation case explicitly requires it and the access is audit-logged (§16.2) — and even then, never in a general application log

**Enforcement (planned):** the structured logger (`backend/src/common/logger/structured-logger.ts`) MUST include a redaction layer that strips known-secret fields before a log line is emitted, and CI SHOULD include a test that feeds secret-shaped values through the logger and asserts they do not appear in output. Until that redaction layer and test exist, this is a design requirement, not a verified control.

### 19.3 Retention, access, and monitoring

- **Retention:** audit logs are retained per §18.3 (design: 13 months, to be confirmed against legal obligations). Retention MUST be enforced automatically.
- **Access:** audit logs MUST be readable only by the roles that need them (security/admin roles, §5), and every read of audit logs SHOULD itself be logged. Audit logs MUST NOT be accessible from a client app by an ordinary user (a user may see *their own* security history — logins, devices — through the session-management UI in §4.3, which is a product view, not raw audit-log access).
- **Monitoring (planned):** the design SHOULD include alerting on: refresh-token reuse (§4.2), multiple failed logins, privilege escalation, mass data access by an admin, and repeated rate-limit breaches. The alerting tooling is out of scope for this document (see `ARCHITECTURE.md`); the *events that must be alertable* are the list in this paragraph.

### 19.4 Tamper-evidence approach (planned)

- **Approach (design, not implemented):** audit logs SHOULD be append-only, with each entry chained to the previous entry (for example a hash chain: each entry includes the hash of the previous entry) so that deletion or modification of an entry is detectable. Logs SHOULD be shipped to a separate, access-controlled store (distinct from the application database) promptly, so that compromise of the application database alone does not allow silent log tampering.
- **Status:** this is PLANNED. No hash chain, no separate log store, and no tamper-evidence verification exists in Phase 1. This document does not claim otherwise.
- **Verification:** a periodic verification job SHOULD check the chain and alert on a break. The job's existence and cadence are to be recorded when implemented.

---

## 20. Incident response

### 20.1 Principles

- **Assume it will happen.** The plan below is a design for a future capability. In Phase 1 there is no incident-response team, no runbook, and no tested procedure — and this document says so plainly rather than implying readiness.
- **Contain first, explain second, but explain.** The priority order is: stop the harm, preserve evidence, understand the scope, notify affected users and (where required) regulators, then fix the root cause.
- **No blame for reporting.** Anyone who reports a suspected incident in good faith MUST NOT be penalised. This applies to users, staff, and researchers (§21).

### 20.2 Severity and response (design)

| Severity | Examples | Design response |
|---|---|---|
| **SEV-1 (critical)** | E2EE plaintext or private keys exposed; mass account takeover; database breach with credentials; AI provider key leaked and abused | Immediate containment (revoke keys/tokens, disable the affected integration), notify affected users promptly, preserve evidence, involve the most senior available decision-maker, consider regulatory notification (§25). |
| **SEV-2 (high)** | Single-account takeover at scale (credential stuffing succeeding), admin-tool compromise, S3 bucket misconfiguration exposing media | Contain within hours, force password/session resets for affected accounts, audit the affected scope, notify affected users. |
| **SEV-3 (medium)** | Rate-limit bypass, single-user data leak via IDOR, dependency vulnerability with a known exploit | Fix within days, verify with a regression test, review whether other endpoints share the flaw. |
| **SEV-4 (low)** | Information disclosure in an error message, missing security header | Fix in the normal release cycle, add a test. |

The severity table is a design starting point. The actual incident-response runbook, on-call rotation, and notification templates do NOT exist in Phase 1 and MUST be written before launch.

### 20.3 Required capabilities (to be built before launch)

- A way to **revoke** at scale: all refresh tokens for a user, all sessions for a user, all API keys for an integration, and all presigned URLs for a bucket/object — quickly, without a code deploy.
- A way to **disable** an integration (an AI provider, LiveKit, a push provider) without a code deploy, if that integration is the source of the incident.
- **Evidence preservation:** logs and database snapshots relevant to an incident MUST be preserved before remediation overwrites them. Remediation that destroys evidence is a failure of the response.
- **Communication:** a template for notifying affected users that states what happened, what data was involved, what the user should do, and what BlablaX is doing — in plain language, without minimising. The template does not exist in Phase 1.
- **Post-incident review:** every SEV-1/SEV-2 incident MUST produce a written review (root cause, timeline, fixes, and follow-up actions with owners and dates). The review MUST be tracked to completion; "we fixed it" without a written review is not closure.

---

## 21. Vulnerability disclosure

- **Policy (design, not yet published):** BlablaX SHOULD publish a vulnerability-disclosure policy (a `security.txt` and/or a security page) that gives researchers a contact address, states what is in scope, promises a response timeframe, and commits to not pursuing legal action against good-faith researchers. **No such policy is published in Phase 1.** Until it is published, this section is an intention, not a commitment a researcher can rely on.
- **Handling (design):** a received report MUST be acknowledged promptly (design: within 3 business days), triaged for severity (§20.2), fixed according to severity, and the reporter MUST be told the outcome. A report that describes an E2EE bypass, an authentication bypass, or a mass data leak MUST be treated as SEV-1 until triaged.
- **Safe harbour:** good-faith research that follows the published policy (no data exfiltration beyond what is needed to demonstrate the issue, no service disruption, no accessing other users' data beyond a test account the researcher controls) MUST NOT be treated as abuse under §16. Research that accesses other users' real data is NOT good-faith research under this policy.
- **Coordinated disclosure:** BlablaX SHOULD coordinate the public disclosure of a fixed vulnerability with the reporter, giving users time to update before details are published. The exact embargo period is decided per vulnerability.

---

## 22. Dependency management

- **Lockfiles — MUST:** every dependency MUST be pinned in a lockfile (`package-lock.json` for the NestJS backend, and equivalents for any other component). Builds MUST use the lockfile. A build that silently upgrades a dependency is a defect.
- **Minimal dependencies:** a new dependency MUST be justified (what it does, why an existing dependency cannot do it, who maintains it, and what its own dependency tree looks like). A dependency that is unmaintained, that has no source repository, or that duplicates an existing dependency SHOULD NOT be added.
- **libsignal is a critical dependency.** It MUST be kept current, and any update MUST be accompanied by the E2EE test suite in `TESTING_STRATEGY.md` (including interop tests between old and new client versions, so an update does not break existing conversations). Pinning libsignal to an old version "because it works" is not acceptable — an old version with a known vulnerability is a SEV-2/3 incident waiting to happen.
- **Scanning (planned):** dependency vulnerability scanning MUST run in CI (§24) and on a schedule (design: daily), and MUST cover direct and transitive dependencies. A known critical vulnerability in a production dependency MUST block a release until it is fixed or a written exception (with a compensating control and an expiry date) is recorded.
- **Supply-chain hygiene:** packages MUST be installed from the official registry over TLS; install scripts SHOULD be reviewed for new or updated packages (a package that runs arbitrary code at install time is a known attack vector); private/internal packages MUST be scoped so they cannot be confused with public packages (dependency-confusion defence).

---

## 23. Secrets management

- **Secrets manager in production — MUST:** in production, all secrets (AI provider API keys, database credentials, Redis credentials, LiveKit credentials, S3 credentials, JWT signing keys, TOTP-encryption keys, push-provider credentials) MUST live in a managed secrets manager (or KMS-backed secret store), with access controlled by IAM roles, not by shared passwords. The specific secrets manager is an infrastructure decision to be recorded in `ARCHITECTURE.md`. **No secrets manager is configured in Phase 1.**
- **Local development:** environment variables via `.env.example` only. `.env.example` MUST contain placeholder values only (for example `OPENAI_API_KEY=your-key-here`), never a real secret. A real `.env` file MUST be git-ignored and MUST NEVER be committed. CI MUST include a secret-scanning check (§24) that fails the build if a secret-shaped value appears in a commit.
- **Never commit secrets — MUST:** no secret (API key, password, private key, token) may appear in source code, in a document, in a test fixture, or in a chat log that is stored with the repository. A secret that is committed MUST be treated as compromised: revoke it, rotate it, and purge it from history (with the understanding that purging history does not un-disclose a secret that was already visible).
- **Rotation — MUST:** secrets MUST be rotatable without a code deploy, and MUST be rotated: on a schedule (design: at least annually for long-lived secrets; JWT signing keys on a shorter cycle — record the cycle), on staff departure where the person had access, and immediately on suspected compromise.
- **Least privilege for secrets:** a service gets only the secrets it needs. The backend does not hold the CI deploy key; CI does not hold the production database password; a client never holds a server secret. AI provider keys are backend-only (§1.3) — they MUST NEVER be shipped to a mobile client, embedded in an app binary, or returned by any API.
- **No secrets in logs, errors, or URLs:** secrets MUST NOT appear in logs (§19.2), in error responses, in query strings, or in client-side code.

---

## 24. CI security gates

**Status: PLANNED — not done.** No CI security gate described in this section is running in Phase 1. This section describes what MUST exist before the product ships, so that "we have CI gates" is never claimed prematurely.

| Gate | What it does | When it runs | Failure behaviour |
|---|---|---|---|
| SAST (static application security testing) | Scans source code for known vulnerability patterns (injection, hardcoded secrets, weak crypto, insecure deserialization) | Every pull request and on every merge to the main branch | Blocks the merge on high/critical findings |
| Dependency scanning (SCA) | Scans direct and transitive dependencies for known vulnerabilities (§22) | Every pull request; daily scheduled scan of the main branch | Blocks the release on critical findings; creates a tracked issue for high findings |
| Secret scanning | Scans commits and the repository for secret-shaped values (§23) | Every pull request; scan of the full history on adoption | Blocks the merge; a hit triggers the compromised-secret procedure (§23) |
| License / supply-chain check | Flags dependencies with incompatible licenses or from untrusted sources | Every pull request | Blocks the merge on a flagged dependency until reviewed |
| DAST (dynamic application security testing) | Exercises the running application (staging) for runtime issues: auth bypass, IDOR probes, header checks, TLS configuration | Scheduled (design: weekly) and before each release | Findings are triaged by severity (§20.2); critical findings block the release |
| Container / image scanning | Scans Docker images for OS-level vulnerabilities and misconfigurations | Every image build | Blocks the image from being deployed on critical findings |
| Infrastructure-as-code scanning | Scans Kubernetes manifests / Terraform (if used) for misconfigurations (public buckets, missing encryption, over-privileged roles) | Every pull request touching infrastructure | Blocks the merge on high/critical findings |

- **No gate may be silently disabled.** Disabling a gate, adding an exception, or marking a finding as a false positive MUST be recorded with a reason, an owner, and an expiry date, and MUST be visible to the team.
- **Tests are a gate too:** the security tests named in §11.3 and in `TESTING_STRATEGY.md` MUST run in CI and MUST pass. A release with failing security tests is not a release.

---

## 25. Compliance notes

> **Status: NOT YET IMPLEMENTED.** Nothing in this section describes a capability that exists. It records the principles BlablaX intends to follow and the work that remains. It is not legal advice, and it does not claim compliance with any law or standard.

### 25.1 GDPR-style principles (design intent)

BlablaX intends to follow GDPR-style data-protection principles whether or not a given user is in the EU, because they are good design:

- **Lawfulness, fairness, transparency:** processing is disclosed in plain language (privacy notice — not yet written in Phase 1); AI access to E2EE content is explicit and transparent (§9).
- **Purpose limitation:** data collected for one purpose is not reused for another without a new basis and, where required, new consent.
- **Data minimisation:** §18.1.
- **Accuracy:** users can correct their profile data; inaccurate data is corrected or deleted on request.
- **Storage limitation:** retention schedule, §18.3.
- **Integrity and confidentiality:** this document.
- **Accountability:** audit logging (§19) and this document itself are part of the accountability record.

**Not yet implemented:** a privacy notice, a data-processing register, data-subject request handling (access, rectification, erasure, portability), a Data Protection Impact Assessment (DPIA) for high-risk processing (E2EE + AI is high-risk processing and a DPIA SHOULD be done before launch), and appointment of a Data Protection Officer / EU representative where required. Each of these is a gap to be closed before launch, not a claim.

### 25.2 Data residency — future work

- **Status: NOT YET IMPLEMENTED.** BlablaX does not currently offer data-residency guarantees (for example "your data stays in the EU"). Where data is stored, which region(s) the database, S3-compatible storage, and AI providers operate in, and whether a customer can choose a region are **future work**. No residency commitment may be made to a customer until the infrastructure supports it and this section is updated.
- **AI provider regions:** because AI requests go to providers (OpenAI, Anthropic Claude, Google Gemini, or a self-hosted provider), the region in which a provider processes a request is part of the residency question. The provider's region behaviour MUST be reviewed per provider before any residency claim is made (§26).

### 25.3 Other compliance

- **No certification is claimed.** SOC 2, ISO/IEC 27001, HIPAA, PCI DSS, or any other certification/attestation is NOT held, NOT in progress, and NOT promised by this document. If a customer asks, the honest answer in Phase 1 is: "No audit has been performed, no penetration test has been performed, and no certification has been obtained."
- **Children / age:** whether BlablaX permits users under a given age, and what additional protections apply, is a product/legal decision NOT made in Phase 1 (open question, §26). No age-gating mechanism is designed here.
- **Law-enforcement requests:** BlablaX MUST have a written process for handling lawful data requests before launch (who reviews, what is disclosed, how the user is notified where permitted). The process does NOT exist in Phase 1. The technical fact that constrains it is §8.10: E2EE plaintext and private keys are not held and therefore cannot be disclosed; non-E2EE data that is held can be.

---

## 26. Open questions

These are decisions the design does not make. No implementation may silently decide one. Each open question needs an owner and a decision date before the affected feature ships.

| # | Question | Affects | Why it matters |
|---|---|---|---|
| Q1 | JWT signing algorithm: `RS256`/`ES256` (asymmetric, preferred) vs. `HS256` (shared secret)? And refresh-token absolute lifetime? | §4.2 | Determines key distribution, rotation, and whether verification can be done without the signing secret. |
| Q2 | Breached-password checking: k-anonymity API (HIBP) vs. offline list? | §4.1 | Privacy (password hashes leaving the server) vs. freshness of the list. |
| Q3 | Support-assisted 2FA recovery: does any process exist for a user who loses password + TOTP + recovery codes? If so, what proof is required and who approves it? | §4.4 | A recovery bypass is an account-takeover vector. "Support can disable 2FA" without a designed, audited process is not acceptable. |
| Q4 | Is TOTP mandatory for Business/Enterprise plans? | §4.5 | Plan-level security commitment. |
| Q5 | Workspace model for Business/Enterprise: what is a workspace, who is its admin, and what is the exact scoping rule? | §5.3 | Without it, §5.3's scoping rule cannot be implemented or tested. |
| Q6 | Break-glass (emergency admin access) procedure: does it exist, who approves, how is it audited? | §5.4 | Emergency access without a procedure becomes standing privileged access. |
| Q7 | Certificate pinning: adopt, and if so for which endpoints, with which backup pins and rotation procedure? | §6.1 | Operational risk (bricking the app) vs. CA-compromise risk. |
| Q8 | Are voice/video calls E2EE (via LiveKit) or transport-encrypted to the LiveKit server? What does LiveKit guarantee in the BlablaX deployment? | §6 | Users will assume calls are as private as E2EE chats unless told otherwise. |
| Q9 | Which conversations are E2EE by default, and do non-E2EE conversations exist? How is the state shown? | §8.1, §8.9 | The most consequential product/security decision in this document. |
| Q10 | Sender Key periodic rotation interval; maximum group size (security/performance trade-off)? | §8.5 | Affects post-compromise healing in groups and key-distribution cost. |
| Q11 | Group AI access: must all participants consent, or is one participant's authorisation sufficient (with a visible indicator to all)? Can any participant revoke for the group? | §9.3 | One participant's choice discloses other participants' content. |
| Q12 | AI provider data-processing review: which providers may receive E2EE-derived plaintext, under which terms (retention, training)? Is any provider excluded? | §9.5 | Determines whether authorised AI access creates a training-data leak. |
| Q13 | Encrypted, user-held backup of E2EE keys: offered or not? If offered, what construction (passphrase, format, storage)? | §10.4 | Determines whether device loss means permanent history loss. |
| Q14 | Rooted/jailbroken device policy: warn, refuse, or continue? | §10.2 | Affects the client-keystore guarantee on compromised devices. |
| Q15 | Malware/content scanner for uploads: which scanner, what does it scan, what happens on a positive? | §15 | Until chosen, uploads are type/size-checked but not scanned (§27). |
| Q16 | CAPTCHA / bot mitigation on registration and recovery: adopted or not, and with which provider and privacy disclosure? | §14, §16.1 | Abuse prevention vs. accessibility and privacy. |
| Q17 | Secrets manager / KMS: which managed service, and what is the rotation schedule for each secret class? | §23, §7 | Cannot implement §7/§23 without naming the service. |
| Q18 | Argon2id parameters: confirm the §4.1 starting values under load, or re-tune and record? | §4.1 | Wrong parameters mean either weak hashing or login latency. |
| Q19 | Age / children: minimum age, and what additional protections apply? | §25.3 | Legal obligation in several jurisdictions; cannot be decided by engineering alone. |
| Q20 | Data-residency offering: which regions, for which data, for which plans? | §25.2 | Cannot be promised until the infrastructure supports it. |

---

## 27. Residual risks

Even if everything in this document is implemented perfectly, these risks remain. They are stated here so that nobody mistakes "implemented" for "safe".

1. **Compromised device.** If a user's device is compromised (malware, physical access with the device unlocked), the attacker can read E2EE plaintext on that device and use its keys. E2EE protects content in transit and at rest on the *server*; it does not protect content on a compromised endpoint. Mitigations: OS keystore / secure enclave (§10.2), device-revocation (§4.3), and user education. The risk cannot be eliminated by BlablaX.
2. **Metadata.** The server sees who talks to whom, when, and how much (§8.8). Metadata can be sensitive and, in aggregate, revealing. Mitigations are minimisation and retention (§18), not elimination — routing requires metadata.
3. **Trust on first use (TOFU).** The first identity key seen for a contact is trusted without verification (§8.6). A key-substitution attack at first contact is possible if the server's key distribution is compromised at that moment. Mitigation: safety-number verification — which is opt-in and therefore often not performed.
4. **Revocation is not recall.** AI plaintext already sent to a provider (§9.3), messages already delivered to a device, and data already in a backup cannot be recalled by revoking consent or deleting the account. The delay is bounded by provider terms and backup rotation, not by BlablaX's action.
5. **Group Sender Keys heal more slowly than 1:1 ratchets.** A compromised Sender Key remains usable until rotation (§8.5). Membership-change rotation is the main mitigation; periodic rotation interval is still open (Q10).
6. **AI provider as a recipient.** Any plaintext deliberately sent to an AI provider is subject to that provider's security, retention, and legal-compulsion exposure (§9.5). BlablaX cannot control the provider's internals.
7. **Prompt injection.** Deterministic controls (§17.5) reduce the risk; they do not eliminate the possibility that a model follows injected content in a novel way. The model is not a security control, and agent actions that would be unsafe if an injection succeeded MUST be gated by approval (§17.4).
8. **Insider risk for non-E2EE data.** A super-admin / infrastructure operator with database access can read non-E2EE content, metadata, and (hashed) credentials. E2EE content is protected by design (§8.10); non-E2EE content is protected only by organisational controls, RBAC, and audit (§5, §19). This is an accepted, disclosed limitation — not a hidden one.
9. **Supply chain.** A compromised dependency, build tool, or CI pipeline can undermine every control in this document (§22, §24). Scanning and lockfiles reduce the risk; they do not eliminate it.
10. **TLS trust.** The transport guarantee depends on the public CA system and on correct server configuration. A compromised CA, a mis-issued certificate, or a TLS-terminating middlebox the user has (knowingly or unknowingly) trusted can intercept traffic. Certificate pinning (Q7) would mitigate the CA case; it is undecided.
11. **No scanner yet.** Until a malware/content scanner is chosen and running (§15), uploaded files are type- and size-checked but not scanned for malware. A malicious file that passes type checks could reach recipients.
12. **Unverified controls.** The largest residual risk in Phase 1 is that *nothing in this document has been implemented or verified*. A design is not a defence. Until the tests in `TESTING_STRATEGY.md` exist and pass, and until an independent audit and penetration test have been performed, every control in this document should be treated as an intention.
13. **Legal compulsion.** Data BlablaX holds (non-E2EE content, metadata, account data) can be compelled by lawful process. E2EE plaintext and private keys cannot be disclosed because they are not held — but the *fact* that they are not held does not prevent compulsion of the metadata and non-E2EE data that are held.

---

## 28. Cross-references

| Document | What to read there | Relationship to this document |
|---|---|---|
| `PRD.md` | Product requirements, plan definitions (Free / Plus / Pro / Business / Enterprise), feature scope, E2EE-by-default decision (Q9), retention schedule, moderation SLAs, workspace model (Q5) | This document's security requirements constrain the PRD; the PRD's product decisions (especially Q9) constrain this document. Where they conflict, the conflict MUST be recorded and resolved — security requirements are not silently dropped to fit the PRD. |
| `ARCHITECTURE.md` | System architecture: NestJS 11 / TypeScript 5.9 / PostgreSQL 16 / Redis 7.4 / Socket.IO / S3-compatible storage / LiveKit / FCM + APNs / Docker/Kubernetes; AI Gateway; secrets manager / KMS choice (Q17); sandbox design (§17.2); E2EE-attachment construction (§15) | The architecture MUST implement the boundaries in §2.5 and §8.10. Any architectural change that moves a trust boundary MUST be reflected here. |
| `DATABASE_SCHEMA.md` | Tables, columns, indexes, constraints; object-ID format (UUID vs. sequential, §13); refresh-token storage (hashed, §4.2); TOTP-secret storage (encrypted, §7.4); retention columns | The schema MUST NOT store anything this document says must not be stored (E2EE private keys, plaintext passwords, plaintext refresh tokens, plaintext recovery codes). |
| `API_SPEC.md` | Every endpoint, its permissions, its rate limits (§14), its error responses (§12.4), its 403-vs-404 choice (§13), JWT claims and algorithm (Q1), AI Gateway request/response shapes | The API spec is where §5/§13/§14 become testable per-endpoint rules. An endpoint not in the API spec MUST NOT exist in production (API9, §11.2). |
| `TESTING_STRATEGY.md` | Test plan: security tests for every OWASP row (§11.3), per-resource authorisation tests (§13), token-rotation/reuse tests (§4.2), E2EE interop and key-rotation tests (§8, §22), logger-redaction tests (§19.2), rate-limit tests (§14) | A control in this document with no test in `TESTING_STRATEGY.md` is a claim, not a control (§3.10). |

**Note on cross-references:** the companion documents listed above may not yet exist or may be at a different version in Phase 1. A cross-reference in this document is a pointer to where the detail *belongs*, not a claim that the detail is already written there. If a referenced document does not contain the detail, that is a gap to be closed, not a contradiction to be ignored.

---

## 29. Document control

- **Version:** v0.1 — Phase 1 (documentation only).
- **Date:** 2026-12-01.
- **Status:** Design only. No security audit has been performed, no penetration test has been performed, and no certification has been obtained. No control in this document may be described as implemented, tested, or verified on the basis of this document alone.
- **Change rule:** any change to a security boundary in this document (especially §8.10, §9.1, §10.5, and the "never logged" list in §19.2) MUST be treated as a security design change: it requires a new version, a recorded rationale, an updated threat-model entry, and updated tests in `TESTING_STRATEGY.md`. It MUST NOT be made as a silent edit.
- **Review cadence:** this document SHOULD be reviewed whenever a feature in `PRD.md` changes a trust boundary, when a new AI provider is added to the Gateway, when libsignal or a cryptographic dependency is updated, and at least once per release cycle. The review and its outcome SHOULD be recorded in the version history below.
- **Next steps (Phase 1 → implementation):** (1) decide the open questions in §26 that gate implementation; (2) write the tests in `TESTING_STRATEGY.md` for the controls in §11.3/§13; (3) implement the CI gates in §24; (4) commission an independent security audit and penetration test — and only then update the status line at the top of this document.

### Version history

| Version | Date | Change |
|---|---|---|
| v0.1 | 2026-12-01 | Initial Phase 1 design document. Design only; no audit, no penetration test, no certification. |
