# BlablaX — AI Gateway

> Status: **skeleton implemented and unit-tested** (routing, failover, quota,
> rate limiting, injection scan). Live provider calls are **not** tested —
> they require real provider keys, which are never committed. See
> [Honest limitations](#honest-limitations).
>
> Code: `backend/src/ai/` — gateway service, provider adapters, model
> registry, usage/quota, rate limiting, controller.

## 1. Purpose

The AI Gateway is the single backend entry point for every AI model call
in BlablaX (direct AI chats, agent runs, RAG, multimodal). Clients never
talk to a model provider directly. The gateway exists to guarantee four
things:

1. **Provider independence** — swap, add or remove a vendor without
   touching callers.
2. **Cost & abuse control** — quotas, rate limits, usage tracking and
   cost estimation on every call.
3. **Reliability** — routing, retryable-error failover, and graceful
   degradation.
4. **Security boundary** — credentials stay on the backend, and
   end-to-end encrypted (E2EE) content is never sent to a provider
   without explicit user authorisation (§7).

## 2. Architecture

```
Flutter / Web client
        │  HTTPS + JWT, never a provider key
        ▼
AiController  (POST /ai/chat, POST /ai/stream SSE, GET /ai/models, GET /ai/usage)
        │
        ▼
AiGatewayService  ── E2EE boundary → quota → rate limit → routing → provider → usage record
        │                │              │           │
        │          QuotaTracker   TokenBucket   ModelRegistry
        │          UsageService   RateLimiter   (selectRoute / failover)
        ▼
IAiProvider (one adapter per vendor)
   ├─ OpenAiAdapter        (OpenAI, chat completions)
   ├─ AnthropicAdapter     (Claude, messages API)
   ├─ GeminiAdapter        (Gemini, generateContent)
   └─ CompatibleAdapter    (any OpenAI-compatible API: self-hosted
                            vLLM / Ollama, Together, Groq, Mistral, DeepSeek…)
```

The gateway only depends on the `IAiProvider` interface
(`providers/provider.interface.ts`): `chat()`, `streamChat()` (async
generator of deltas), `listModels()`, `supportsModel()`, `healthCheck()`.
Adding a vendor = one new adapter file + one registration line. No
caller changes.

## 3. Provider adapters

| Provider | Endpoint | Auth (env var, backend only) | Streaming |
|---|---|---|---|
| OpenAI | `POST /v1/chat/completions` | `OPENAI_API_KEY` (Bearer) | SSE, `data: [DONE]` |
| Anthropic Claude | `POST /v1/messages` | `ANTHROPIC_API_KEY` (`x-api-key` + `anthropic-version: 2023-06-01`) | SSE, `content_block_delta` / `message_delta` |
| Google Gemini | `POST /v1beta/models/{model}:generateContent` (+ `:streamGenerateContent?alt=sse`) | `GEMINI_API_KEY` (`x-goog-api-key` header) | SSE |
| Compatible / self-hosted | `{COMPATIBLE_AI_BASE_URL}/chat/completions` | `COMPATIBLE_AI_API_KEY` (Bearer) | SSE, OpenAI protocol |

Each adapter maps the provider's wire format (Anthropic's separate
`system` prompt and required `max_tokens`; Gemini's `role: "model"` and
`systemInstruction`) internally, so callers always use the same
`ChatRequest` shape.

**Missing key behaviour:** adapters throw `ProviderKeyMissingError` at
call time (not import/boot time), naming the env var. The app boots and
other providers keep working when one vendor is unconfigured. No key is
ever logged, returned to a client, or defaulted.

**Timeouts:** every provider call uses an abortable fetch (60 s default,
120 s for streams) so a hung provider cannot hang the gateway.

## 4. Model registry & routing

`model-registry.ts` is pure logic (no I/O, unit-tested):

- **Catalogue** — each adapter publishes `AiModelInfo`: context window,
  max output, streaming/vision/tools support, per-1k-token prices,
  `premium` flag, `enabled` flag.
- **Routes** — a model id maps to an ordered provider list
  `[primary, ...failovers]`. Admin routes override the default
  ("any enabled provider that serves this model"). The same model id on
  a second provider is an automatic failover candidate.
- **No silent substitution** — if no enabled provider serves the exact
  model requested, routing throws. A request for `gpt-4o` is never
  silently served by `gpt-4o-mini` or any other model.
- **Premium gating** — premium models are routed only for plans allowed
  to use them (checked by the gateway from the caller's plan).

### Failover policy

- **Failover-eligible (retryable):** HTTP 429, 408, 5xx, network errors,
  timeouts. The gateway tries the next candidate in order.
- **Fail fast (non-retryable):** 400, 401, 403, 404. Retrying another
  model on the same broken configuration cannot help; the error is
  surfaced immediately.
- Failover is bounded by the candidate list; when exhausted, the last
  error is returned. Every failover is logged (model, provider, depth).

### Streaming & failover

A stream that already yielded chunks and then fails cannot be cleanly
replayed — the client may already have displayed partial text. On a
retryable mid-stream failure the gateway ends the stream with an error
event and the client discards the partial output (documented in
`ai-gateway.service.ts`). Preferring non-streaming `chat()` for
agent tool-calling runs avoids this entirely.

## 5. Rate limiting

Per-user token bucket (`rate-limit.ts`): 30-request burst, 1 req/s
refill by default, scoped `user:{userId}`. Exceeding it returns HTTP
429 with a `retryAfterMs`.

> **Limitation:** the shipped store is in-memory. On a multi-instance
> deployment each instance enforces its own bucket, so the effective
> limit is N× the configured limit. Production must swap in the Redis
> store behind the same `RateLimitStore` interface (same key scheme,
> store `(tokens, timestamp)` as a hash). This is a documented gap, not
> a silent behaviour change.

## 6. Token usage, quotas & cost

`usage.service.ts` — two layers:

1. **`QuotaTracker` (pure, tested).** Before a call, the gateway
   estimates the request size (prompt estimate ≈ 4 chars/token +
   per-message overhead, plus requested `maxTokens`) and checks it
   against the caller's plan policy:
   - per-request token cap, daily token cap, monthly token cap.
   - `0` = unlimited (Enterprise). Refusals name the limit and the
     amount already used.
2. **`UsageService` + `UsageStore`.** After a call, the gateway records
   the **provider-reported** token counts only. Estimates are never
   billed; they exist only for the pre-check and are reconciled by the
   real usage afterwards. Cost is computed from the registry prices
   (`promptTokens/1000 × inputPrice + completionTokens/1000 × outputPrice`).

Default policies (`DEFAULT_QUOTA_POLICIES`, admin-configurable, prices
are not hardcoded in billing):

| Plan | Daily tokens | Monthly tokens | Max / request |
|---|---|---|---|
| Free | 50,000 | 500,000 | 4,096 |
| Plus | 500,000 | 5,000,000 | 8,192 |
| Pro | 2,000,000 | 20,000,000 | 16,384 |
| Business | 10,000,000 | 100,000,000 | 32,768 |
| Enterprise | unlimited | unlimited | model limit |

> **Limitation:** the shipped `UsageStore` is in-memory — usage is lost
> on restart and is not consistent across instances. Production MUST use
> the Postgres implementation (table `ai_usage`, migration owned by the
> database module). In-memory usage must never be presented as billing
> data.

## 7. E2EE boundary — the rule that must never be broken

> **E2EE messages must NOT be sent to any AI provider without explicit
> user authorisation.**

Enforcement, in code (`ai-gateway.service.ts`, `ai.controller.ts`):

- Every chat request carries `isE2eeConversation` and
  `aiAccessAuthorized`. If a conversation is E2EE and authorisation is
  absent, the gateway throws `E2eeAiAccessDeniedError` (HTTP 403)
  **before** quota, rate limiting, or any provider call.
- Authorisation is **per-conversation, explicit, and revocable** by the
  user. It is recorded (who, when, which conversation) — the record, not
  the message content, goes in the audit log.
- The gateway never decrypts E2EE content. Decryption, if authorised,
  happens in the messaging layer under the user's key; the gateway only
  ever receives plaintext the user has explicitly released for AI use.
- AI services must not silently receive E2EE content through any other
  path either: agents, RAG indexing, and memory all inherit this check
  (see `AGENT_RUNTIME.md`).
- Clients must never send E2EE plaintext "just in case" — the flags are
  the contract, and the server enforces them. A client bug that omits
  the flags fails closed (refused), never open.

## 8. Context & memory (with user controls)

- **Conversation context** is the message list the caller passes in.
  The gateway is stateless about history: the messaging layer owns
  history, truncation, and summarisation policy.
- **Conversation memory** (opt-in, per user/agent): the agent runtime
  keeps up to `maxTurns` recent turns (default 20, retention 30 days).
  Users can disable memory per agent and clear it at any time; clearing
  is unrecoverable by design.
- **Memory never crosses the E2EE boundary** — memory is only stored
  for conversations where AI access was authorised, and memory content
  is never used to train models or shared with other users/agents.
- **Summarisation:** when context exceeds a model's window, the caller
  (or a summariser agent) condenses older turns. The gateway never
  silently truncates the middle of a conversation.

## 9. RAG (optional design)

Retrieval-augmented generation is designed, not yet implemented:

1. **Ingestion** — only from sources the user explicitly authorised
   (their documents, authorised channels). E2EE sources are excluded
   unless AI access was authorised for that conversation/file.
2. **Embeddings** — generated via the gateway's embedding path
   (provider-agnostic; same adapter pattern), stored in Postgres with
   `pgvector`, scoped by `owner_id` + `source_id`.
3. **Retrieval** — top-k chunks by vector similarity + recency, with a
   similarity floor; retrieved chunks are injected as **delimited
   untrusted data** (see `AGENT_RUNTIME.md` § Prompt injection), never
   as instructions.
4. **Controls** — users can list, disable, and delete their RAG sources
   and embeddings. Deleting a source deletes its embeddings.
5. **Audit** — every retrieval records which chunks were used for a
   response (chunk ids, not content).

## 10. Error recovery

| Failure | Gateway behaviour |
|---|---|
| Provider 429 / 5xx / timeout | Fail over to next candidate; else 502 with a retryable signal |
| Provider 401 / 403 | Fail fast, 502 "provider authentication failed — contact an administrator" (key itself never exposed) |
| Provider 400 | Fail fast, 502 with the provider's (truncated) message |
| Quota exceeded | 402 with the limit and usage so far |
| Rate limited | 429 with `retryAfterMs` |
| Usage recording fails | Logged loudly for ops; the user's chat call still succeeds (never fail a reply over metering) |
| `listModels` fails for one provider | That provider is skipped; other providers' models are still listed |

## 11. API

All routes are authenticated (JWT; the shipped guard is a placeholder
— see §12). Base: `/ai`.

| Method | Route | Purpose |
|---|---|---|
| `POST` | `/ai/chat` | Non-streaming completion. Body: `ChatRequest` + `conversationId`, `isE2eeConversation`, `aiAccessAuthorized`. |
| `POST` | `/ai/stream` | SSE stream. Same body; emits `data: {delta, done, usage?}` chunks, then `data: [DONE]`; errors arrive as `event: error`. |
| `GET` | `/ai/models` | Models the gateway can currently serve. |
| `GET` | `/ai/usage?days=30` | Caller's usage summary. |
| `GET` | `/ai/health` | Per-provider health (admin-only in production). |

Error mapping lives in `AiController.mapError` — provider internals are
never leaked to clients beyond a truncated message and a status code.

## 12. Configuration

Environment variables (backend only — never in a client build, never
committed; see `.env.example` owned by the backend skeleton):

| Variable | Purpose |
|---|---|
| `OPENAI_API_KEY` | OpenAI adapter |
| `ANTHROPIC_API_KEY` | Anthropic adapter |
| `GEMINI_API_KEY` | Gemini adapter |
| `COMPATIBLE_AI_BASE_URL` | Compatible adapter base URL |
| `COMPATIBLE_AI_API_KEY` | Compatible adapter key |
| `COMPATIBLE_AI_MODELS` | Optional JSON list of model ids to advertise |
| `COMPATIBLE_AI_INPUT_PRICE_PER_1K` / `COMPATIBLE_AI_OUTPUT_PRICE_PER_1K` | Admin pricing for the compatible provider (0 = track tokens only) |
| `AI_ENABLED_PROVIDERS` | Comma list, e.g. `openai,anthropic` (default: all registered) |

## 13. Testing

- **Unit (Jest, run):** `backend/src/ai/__tests__/routing.spec.ts`
  (routing, failover selection, failover eligibility, cost) and
  `quota.spec.ts` (quota decisions, usage recording, rate limiter,
  injection scan, tool validation) — **24 tests, all passing**.
- **Standalone runner (no dependencies):**
  `node --experimental-transform-types src/ai/__tests__/run-tests.ts`
  from `backend/` — mirrors the Jest assertions, **19 checks, all
  passing**. Useful before `npm install` exists.
- **Static analysis:** `tsc --strict` over `src/ai` — **0 errors**
  (checked with a scratch toolchain; the backend skeleton's `npm run
  build` is the canonical check once it lands).
- **Not tested:** live provider calls (require keys), SSE end-to-end
  over HTTP, multi-instance rate limiting, Postgres usage store.
  These are integration tests, owned by the QA track.

## 14. Honest limitations

- No live provider call has been tested without keys; adapters are
  written against the providers' documented APIs but are unverified
  against the live endpoints until keys are configured.
- In-memory rate-limit store and usage store (see §5, §6) — not
  production-safe for multi-instance deployments or billing.
- `AiAuthGuardPlaceholder` is **not** real authentication — it only
  rejects requests with no `request.user`. It must be replaced by the
  real JWT guard from `src/auth/` and deleted.
- `/ai/health` is not yet restricted to admins (TODO in the controller).
- RAG is a design only (§9); no embedding, ingestion, or pgvector code
  exists yet.
- Prices in the static catalogues are defaults; the admin-configured
  model registry is the source of truth in production.
- The compatible adapter assumes an OpenAI-compatible protocol;
  providers that deviate (non-SSE streaming, different usage fields)
  will fall back to token estimates for usage.
