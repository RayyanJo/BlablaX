# BlablaX — Free-Tier Setup Guide (Zero Budget)

**Date:** 2026-12-01 · **Status:** implementation wired; no live call tested yet.
**Rule:** everything here is free. If any step asks for a card, stop —
that step is not part of the free tier. Never paste a real key into
chat, email, or a ticket: keys go in the backend `.env` file (local)
or the host's secret store only (see §9).

**What "free" means here:** the accounts below have free tiers that
are genuinely usable at small scale. No free tier safely carries a
production chat app alone — that is why BlablaX runs a fallback chain
(Groq → Gemini → OpenRouter) with per-user daily caps. Limits are
research as of 2026-12-01; free tiers change — verify each limit in
the provider's console before relying on it.

---

## 1. How the free AI chain works

| Order | Provider / model | Role | Free limit (research, 2026-12-01) |
|---|---|---|---|
| 1 (primary) | Groq — `openai/gpt-oss-120b` | Reasoning + tool calling + agents | 30 req/min, 1,000 req/day, 8,000 tok/min, 200,000 tok/day |
| 1 (Arabic) | Groq — `qwen/qwen3.8-27b` | Arabic-heavy chats (strongest Arabic open model) | Same Groq bucket, separate model |
| 1 (lighter) | Groq — `openai/gpt-oss-20b` | Faster / lighter reasoning | Same Groq bucket |
| 2 (fallback) | Google Gemini — `gemini-3.8-flash` | Smartest reserve, 1M context, multimodal | Scarce; Google no longer publishes a fixed table — treat as reserve, not primary |
| 3 (emergency) | OpenRouter — `openrouter/free` | Auto-routed free models | 50 req/day at strict $0 |
| Local only | Ollama (see §5) | Dev / privacy, no cloud | Hardware-limited, not multi-user hosting |

How it runs (code: `backend/src/ai/free-tier.ts`,
`backend/src/ai/ai-gateway.service.ts`):

- `POST /ai/chat/free` and `POST /ai/stream/free` (or `GET /ai/free-tier`
  to inspect the chain) — authenticated by the real JWT guard.
- Arabic-heavy messages start on Qwen; everything else starts on
  gpt-oss-120b. An explicit `model` in the request body starts the
  chain at that model instead.
- History is truncated to `AI_FREE_TIER_MAX_PROMPT_TOKENS` (default
  8,000) before the call, so long conversations cannot burn a whole
  day's quota in one request.
- A provider with no key is skipped. A 429 / 5xx failure fails over
  to the next link. A provider that fails 3 times in a row is
  circuit-broken for 60 s. Per-user daily cap: `AI_FREE_TIER_DAILY_REQUESTS`
  (default 50 requests/day, resets midnight UTC) — on top of the
  plan token quotas in `src/subscriptions/plans.ts`.
- With no provider configured at all, the gateway throws a clear
  error naming the env vars to set. It never fabricates a reply.
- E2EE rule unchanged: encrypted messages are never sent to any AI
  provider without the user's explicit, per-conversation authorisation.

---

## 2. Accounts Ibrahim must create himself

Nobody else can create these for him — each one is tied to his own
email / Google / GitHub account. Each takes a few minutes. Create
them in this order; stop after any step and the rest still works
(the chain simply skips the missing provider).

### 2.1 Groq (primary AI) — free, no card

1. Go to https://console.groq.com and sign up (email or Google).
2. Create an API key (API Keys → Create API Key). Copy it once —
   Groq shows it only once.
3. Paste it as `GROQ_API_KEY=` in `backend/.env` (never in chat).
4. Limits to expect: 30 req/min, 1,000 req/day per model (see §1).
   If you hit 429s, the gateway fails over to Gemini automatically.

### 2.2 Google AI Studio / Gemini (fallback) — free, no card

1. Go to https://aistudio.google.com and sign in with Google.
2. Create an API key (Get API Key → Create API key).
3. Paste it as `GEMINI_API_KEY=` in `backend/.env`.
   (`GOOGLE_GEMINI_API_KEY` also works as a legacy alias.)
4. Expect a scarce free quota — Google no longer publishes a fixed
   table; check your per-project quota in AI Studio. This is why
   Gemini is the fallback, not the primary.

### 2.3 OpenRouter (emergency) — free, no card

1. Go to https://openrouter.ai and sign up.
2. Create an API key (Keys → Create Key).
3. Paste it as `OPENROUTER_API_KEY=` in `backend/.env`.
4. Expect ~50 free requests/day at strict $0. This link exists so a
   total Groq + Gemini outage still leaves the app answering.

### 2.4 Neon (PostgreSQL, free)

1. Go to https://neon.tech and sign up.
2. Create a project + database; copy the connection string.
3. Paste it as `DATABASE_URL=` in `backend/.env`, then run
   `npm run migrate` from `backend/`.
4. Free tier (research 2026-12-01): 1 GB storage per project,
   scales to zero after 5 min idle. Prefer Neon over Render's
   Postgres, whose free database expires after 30 days.

### 2.5 Upstash (Redis, free)

1. Go to https://upstash.com and sign up.
2. Create a Redis database; copy the `rediss://` URL.
3. Paste it as `REDIS_URL=` in `backend/.env`.
4. Free tier (research 2026-12-01): 256 MB, 500k commands/month.
   Without it, presence and the offline queue use the in-memory
   fallback (lost on restart, single instance only).

### 2.6 Render (backend hosting, free)

1. Go to https://render.com and sign up (GitHub sign-in is easiest).
2. Create a Web Service from the BlablaX repo, root `backend/`,
   build `npm ci && npm run build`, start `node dist/main`.
3. Add every variable from `backend/.env.example` as Render
   **Environment Variables** (Render's secret store — never commit
   a real `.env` to git).
4. Free tier (research 2026-12-01): 750 hours/month, 512 MB RAM,
   sleeps after 15 min idle (~1 min wake-up on the next request).
   That sleep is the main free-hosting trade-off; a paid instance
   is the only fix, and it is NOT required to launch.

### 2.7 Firebase (push notifications, free)

1. Go to https://console.firebase.google.com, create a project.
2. Add Android + iOS apps; download `google-services.json` /
   `GoogleServiceInfo.plist` into `mobile/android/app/` and
   `mobile/ios/Runner/` (these files are NOT secrets, but keep them
   out of public repos anyway).
3. FCM itself is free (no-cost messaging). The backend currently
   returns 503 `PUSH_NOT_CONFIGURED` until the FCM service-account
   JSON is configured — see `backend/DELIVERY.md` §9.5.

### 2.8 LiveKit Cloud (voice/video, free tier)

1. Go to https://livekit.io, create a Cloud project (Build plan,
   $0 tier).
2. Copy the URL + API key + secret into `LIVEKIT_URL`,
   `LIVEKIT_API_KEY`, `LIVEKIT_API_SECRET` in `backend/.env`.
3. Free tier (research 2026-12-01): 5,000 WebRTC minutes/month.
   The backend currently returns 503 `LIVEKIT_NOT_CONFIGURED`
   until these are set.

### 2.9 GitHub (APK builds, free)

1. Push BlablaX to a **public** GitHub repository (public repos get
   unlimited standard runners; private repos are metered).
2. The workflow `.github/workflows/android-apk.yml` builds the APK
   on every push to `main` (or on demand). Download it from the
   run's Artifacts. No key or card is needed.
3. Build command (what the workflow runs):
   `flutter build apk --debug` (then `--release` once the debug
   APK installs and runs cleanly).

---

## 3. Open-source models (GitHub / Hugging Face)

### 3.1 GitHub vs Hugging Face — do not confuse them

- **GitHub** hosts the **code and tools**: Ollama, llama.cpp,
  LM Studio, vLLM, and the model authors' repositories.
- **Hugging Face Hub** hosts the **model weights** (2.4M+ models).
  You download weights from there — or let Ollama pull them for you.
- **Hugging Face Inference Providers is NOT a free hosted API.**
  As of autumn 2026 a free account gets HTTP 402 and must buy
  credits. It is listed here only as a weight-download source for
  self-hosting, never as a free hosted API. Do not wire it as a
  provider.

### 3.2 Registry

The full registry lives in code: `backend/src/ai/open-source-models.ts`
(13 models; every entry is marked `verifiedLive: false` until a real
call succeeds — nothing here claims a live call works).

| Model | Licence | Reached via | Best for |
|---|---|---|---|
| Qwen3 / Qwen3.8-27b | Apache 2.0 | Groq (hosted) · Ollama `qwen3:8b` / `qwen3:14b` | Best overall; strongest Arabic |
| openai/gpt-oss-120b | Apache 2.0 | Groq (primary) · Ollama `gpt-oss:120b` | Reasoning + tool calling + agents |
| openai/gpt-oss-20b | Apache 2.0 | Groq · Ollama `gpt-oss:20b` | Lighter reasoning, faster calls |
| DeepSeek V4 | MIT | OpenRouter free / compatible host, where listed | Frontier open reasoning |
| DeepSeek V4.1-Flash | MIT | OpenRouter free / compatible host, where listed | Fast frontier open model |
| Google Gemma 3 12B / 27B | Gemma licence | OpenRouter free / Ollama `gemma3:12b` / `gemma3:27b` | Laptop-friendly, multimodal, 128k |
| Mistral Small 3.1 | Apache 2.0 | Compatible host / Ollama `mistral-small3.1` | Multimodal, 128k |
| Devstral | Apache 2.0 | Ollama `devstral` / compatible host | Coding agent |
| Phi-4-mini (3.8B) | MIT | Ollama `phi4-mini` | Light local option, low-resource |
| GLM-5.3-Flash | MIT | Compatible host, where listed | Frontier open option |

Notes:

- **DeepSeek V4 / V4.1-Flash and GLM-5.3-Flash:** reached via
  OpenRouter free / compatible providers *where available* — check
  `openrouter.ai/models` for the current `:free` id before use.
  Ids rotate and were not verified live here; the gateway's
  `openrouter/free` auto-router is the safe way to use them.
- **Licences** are recorded from the model cards (research
  2026-12-01). Re-check the licence on the model's Hugging Face
  page before commercial use.
- **How agents use them:** an agent is a bot user account with its
  own model (see `docs/AGENT_RUNTIME.md`). Pick the model per
  agent: Qwen3 for Arabic agents, gpt-oss-120b for reasoning agents,
  Devstral for the coding agent, Phi-4-mini for light local agents.
  The model is stored on the agent (`provider` + `model`), and the
  gateway routes it — no code change per agent.

### 3.3 Ollama self-hosting (local only)

The gateway has an Ollama adapter (`backend/src/ai/providers/ollama.adapter.ts`,
provider name `ollama`, env `OLLAMA_BASE_URL`, default
`http://localhost:11434`). It reuses the OpenAI-compatible adapter;
Ollama needs no API key.

```bash
# Install Ollama (https://ollama.com), then:
ollama pull qwen3:8b      # ~5 GB RAM — runs on 8 GB machines
ollama pull qwen3:14b     # ~9 GB RAM — better Arabic, needs 16 GB
ollama pull gpt-oss:20b
ollama pull gemma3:12b
ollama pull phi4-mini
ollama serve              # serves http://localhost:11434
```

Hardware reality: local models are for **dev / privacy** (about
one user at a time on CPU). A free CPU tier cannot serve them to
many users, and `gpt-oss:120b` needs tens of GB — it is not a laptop
model. Only set `OLLAMA_BASE_URL` when a local Ollama server is
actually running; otherwise the adapter reports unhealthy and the
gateway skips it. Ollama tags move — verify each tag in the Ollama
library before pulling.

---

## 4. Environment variables (complete free-tier set)

Copy `backend/.env.example` to `backend/.env` and fill only what
you have created. Empty = that provider is skipped, never faked.

```bash
GROQ_API_KEY=            # Groq (primary) — §2.1
GEMINI_API_KEY=          # Gemini (fallback) — §2.2 (GOOGLE_GEMINI_API_KEY also works)
OPENROUTER_API_KEY=      # OpenRouter (emergency) — §2.3
OLLAMA_BASE_URL=http://localhost:11434   # Ollama (local only) — §3.3
AI_FREE_TIER_DAILY_REQUESTS=50          # per-user free-tier requests/day
AI_FREE_TIER_MAX_PROMPT_TOKENS=8000     # history truncation budget
AI_DEFAULT_PROVIDER=groq
AI_DEFAULT_MODEL=openai/gpt-oss-120b
DATABASE_URL=            # Neon Postgres — §2.4
REDIS_URL=               # Upstash Redis — §2.5
LIVEKIT_URL=             # LiveKit Cloud — §2.8
LIVEKIT_API_KEY=
LIVEKIT_API_SECRET=
```

---

## 5. Deploy checklist (Render + Neon + Upstash)

- [ ] Repo pushed to GitHub (public, for free APK runners).
- [ ] Neon project created; `DATABASE_URL` set; `npm run migrate` run once.
- [ ] Upstash Redis created; `REDIS_URL` set.
- [ ] Render Web Service created from the repo; all env vars above
      added in Render (not in git); deploy succeeds; `/health` 200.
- [ ] `GROQ_API_KEY` set in Render; `POST /api/v1/ai/chat/free`
      answers (first live AI call — record the result).
- [ ] `GEMINI_API_KEY` + `OPENROUTER_API_KEY` set as fallback links.
- [ ] GitHub Actions `android-apk.yml` run green; APK downloaded
      from Artifacts and installed on a test phone.
- [ ] Firebase project created; `google-services.json` added
      (push still 503 until the FCM service account is wired).
- [ ] LiveKit Cloud project created; keys set (calls still 503
      until the token issuer is wired — see DELIVERY.md §9.5).

## 6. APK on GitHub Actions (free)

Workflow: `.github/workflows/android-apk.yml`. Triggers on push to
`main` (paths under `mobile/`) and on manual dispatch. It checks
out the repo, sets up JDK 17 + Flutter 3.24.5, runs
`flutter pub get`, `flutter analyze`, then
`flutter build apk --debug` and uploads `app-debug.apk` as an
artifact. Release (`--release`) is a second step once the debug APK
installs and runs cleanly — the app signs release with debug keys
for now (see `mobile/android/app/build.gradle`), so no keystore is
needed to test. This workflow is **not run on this VM** (no network
egress for the Flutter toolchain here and the sandbox cannot build
an APK — see `mobile/BUILD_STATUS.md`); it is documented for GitHub.

## 7. What is still NOT free / NOT done

- No paid provider is needed — but the free quotas are small
  (Groq 1,000/day, OpenRouter 50/day). At real user volume the
  app needs either higher free quotas, a paid tier, or self-hosted
  models on real hardware. The per-user caps exist to keep the
  free tier from being drained by one user.
- E2EE is design-only; calls/push are 503 until LiveKit/Firebase
  are wired; billing is not implemented. See `DELIVERY.md` §9.
- Render free sleeps after 15 min idle; Neon scales to zero after
  5 min. First request after idle is slow (~1 min wake-up).

## 8. Verification status (2026-12-01)

- `npm test` in `backend/`: 26 suites passed, 2 skipped,
  **162 tests passed**, 6 skipped, 0 failures (was 25 / 138
  before this free-tier work; +5 new free-tier/open-source tests).
- `npm run build`: succeeds.
- **No live AI call has ever been made**: no keys exist. The first
  live call is checklist item §5 and must be recorded with its
  result — do not claim it works before then.
- Free-tier limits above are research (2026-12-01), not measured.
