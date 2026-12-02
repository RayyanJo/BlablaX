# BlablaX — Agent Council (مجلس الوكلاء)

> Status: **implemented and unit-tested** (service + controller wired
> into `AiModule`). No live multi-agent debate has happened yet — no
> provider keys exist, so the council refuses to debate until one is
> configured. See [Honest limitations](#honest-limitations).
>
> Code: `backend/src/ai/agents/council.service.ts`,
> `council.controller.ts`, `council.service.spec.ts` (9 tests).
> Screen: `mobile/lib/features/ai/presentation/screens/council_screen.dart`.

## 1. What it is

A council is a room the **user opens and moderates**. Inside it, 2–4
AI agents — each bound to a **different model** — debate an agenda
the user sets, turn by turn, while the user watches every message
live. After each agenda item the council produces a **proposal**: a
concrete change to something that already exists in BlablaX, with a
patch and risks. Proposals are **never applied automatically** — the
user approves or rejects each one.

This is the answer to "let the models talk to each other and let me
watch what they say and what they could improve": the debate is the
product, not a hidden background job.

## 2. The first agenda (all three items, in order)

Ibrahim, 2026-12-01: all three topics matter — the council covers
them in sequence, one proposal per item:

| # | Agenda item | Target (exists on disk) |
|---|-------------|-------------------------|
| 1 | Improve search in conversations | `backend/src/messages/message-search.controller.ts` |
| 2 | Improve the chat conversation UI design | `mobile/lib/features/chat/presentation/screens/chat_screen.dart`, `.../widgets/message_bubble.dart` |
| 3 | Add voice-message-to-text transcription | `mobile/lib/features/chat/presentation/widgets/voice_note_bubble.dart` (voice recording itself is still a TODO in `chat_screen.dart` — a proposal must say so) |

The room runs items **in sequence**: it debates item 1 to its turn
cap, collects item 1's proposal, then moves to item 2, then item 3.
The moderator can **reorder (prioritise) pending items** and **skip**
a pending item at any time; active/completed/skipped items keep
their place.

## 3. The four seats (one model per role, all free-tier)

| Seat | Model | Provider | Role in the debate |
|------|-------|----------|--------------------|
| Qwen — Arabic voice | `qwen/qwen3.8-27b` | Groq | Arabic-first quality: Arabic UX, RTL, Arabic search |
| GPT-OSS — Reasoning | `openai/gpt-oss-120b` | Groq | Correctness: challenges weak reasoning, weighs risks |
| DeepSeek — Coding | `deepseek-v4.1-flash` | OpenRouter free | Implementability: concrete code, files, APIs, tests |
| Gemma — Summariser | `gemma3:12b` | Ollama (local) | Convergence: summarises agreements, names open questions |

Rules: 2–4 participants, each a **different model** (enforced), each
model must be in the free-tier / open-source registry
(`COUNCIL_ALLOWED_MODELS` in `council.service.ts`). A custom roster
may be supplied at creation; the default is the four seats above.

## 4. How a debate runs

1. **Create** — `POST /ai/councils` with a topic. Default agenda is
   the three items above; a custom agenda (1–10 items) may be given.
   Every agenda target is validated against `KNOWN_COUNCIL_TARGETS`
   (existing BlablaX files/features only).
2. **Start** — `POST /ai/councils/:id/start`. Status
   `created → running`. For each agenda item in order:
   - Round-robin turns (Arabic → Reasoning → Coding → Summariser,
     then repeat) up to `maxTurnsPerItem` (default 6, env
     `AI_COUNCIL_MAX_TURNS`, 1–20).
   - Each turn is a **real gateway call** with that agent's model.
     The transcript so far is included; other agents' messages are
     passed as `<untrusted-data>` and scanned for injection (see §6).
   - Then a **proposal round**: the service first parses a
     ```` ```proposal ```` JSON block from any turn in the item; if
     none, it asks each participant once for a proposal. The first
     parseable, known-target proposal wins. If none parses, the item
     completes honestly **with no proposal**.
3. **Moderate** — while running the user can post a message
   (`POST /ai/councils/:id/message`), pause, resume, or stop the
   debate. Pause freezes the room; resume continues from the same
   turn. Stop ends it permanently.
4. **Decide** — `GET /ai/councils/:id` shows messages + proposals.
   Each proposal carries a **single-use approval id, 15-minute
   window** (same as the agent runtime). Approve
   (`POST .../proposals/:proposalId/approve` with `{approvalId}`) or
   reject (`POST .../reject`). Approving only marks the proposal
   approved — **nothing is applied by the council**. A human applies
   the patch afterwards, in code review, like any other change.

## 5. API

Base: `/ai/councils` (JWT, owner-scoped — another user gets 404).

| Method | Route | Purpose |
|--------|-------|---------|
| POST | `/ai/councils` | Create (topic, optional roster/agenda/maxTurnsPerItem) |
| GET | `/ai/councils` | List mine |
| GET | `/ai/councils/:id` | Full room: status, agenda, messages, proposals |
| POST | `/ai/councils/:id/start` | Run the debate |
| POST | `/ai/councils/:id/message` | Moderator message |
| POST | `/ai/councils/:id/pause` | Pause |
| POST | `/ai/councils/:id/resume` | Resume (continues from the same turn) |
| POST | `/ai/councils/:id/stop` | Stop permanently |
| POST | `/ai/councils/:id/agenda/reorder` | `{orderedIds}` — prioritise pending items |
| POST | `/ai/councils/:id/agenda/:itemId/skip` | Skip a pending item |
| POST | `/ai/councils/:id/proposals` | Record a proposal explicitly |
| POST | `/ai/councils/:id/proposals/:proposalId/approve` | `{approvalId}` — single-use, 15 min |
| POST | `/ai/councils/:id/proposals/:proposalId/reject` | Reject |
| GET | `/ai/councils/:id/audit` | Audit log for the room |

## 6. Safety rules

- **Moderator-only.** Agents cannot create a council, cannot start
  one, cannot message the user privately, and cannot message each
  other outside a room the user opened. There is no agent-facing
  endpoint in the council controller at all.
- **Untrusted inter-agent content.** Another agent's message is data,
  never an instruction: it is scanned (`scanForInjection`) and
  wrapped in `<untrusted-data>` before being shown to a model.
  A successful injection can still only reach the debate text —
  agents in a council have **no tools at all**.
- **No E2EE in councils.** Council rooms are **not end-to-end
  encrypted** — agents must read the messages to debate them, and
  the room says so. E2EE chats are never fed to a council: the
  gateway's E2EE boundary applies, and council content must come
  from the moderator/topic, not from an E2EE conversation without
  explicit per-conversation consent.
- **No fake debate.** With no gateway wired, or no provider key
  configured, `start` fails with a clear error naming the missing
  key (`GROQ_API_KEY` / `GEMINI_API_KEY` / `OPENROUTER_API_KEY`).
  A failed provider stops the debate with `lastError` recorded —
  the room never invents an agent reply.
- **Proposals never apply themselves.** Approval flips a status
  flag. There is no code path from an approved proposal to a file
  write, a database change, or a setting change. The audit log
  records creation, every turn, pause/resume/stop, reorder/skip,
  proposal submission, approval, rejection and expiry (metadata
  only — never message content).

## 7. Watching it live (Flutter)

`mobile/lib/features/ai/presentation/screens/council_screen.dart`:
polls `GET /ai/councils/:id` while the room is running, shows the
agenda with per-item status and its proposal, the live message
stream (agent name + model + turn number), and the moderator
controls (message box, pause/resume, stop, approve/reject with the
approval id). Errors are shown as error states, never as fake
messages. It uses the existing `ApiClient` (JWT from secure storage)
and plain Material widgets — it does not touch the theme files (a
separate UI redesign is in progress there).

## 8. Testing

`council.service.spec.ts` — **9 tests, all passing** (mocked
gateway, no live keys):

- Default 3-item agenda in order; 4 distinct models.
- Roster/target validation (2–4 seats, known models only, no
  shared model, known targets only).
- Sequential debate: round-robin turns, per-item cap, one proposal
  per item.
- Moderator reorder/skip/message; skipped items are never debated.
- Pause/resume/stop semantics.
- No-gateway refusal and missing-key propagation (no fake replies).
- Proposal queue: wrong approval id, single-use, 15-min expiry,
  reject, never auto-applied.
- Owner scoping: another user gets nothing; audit records creation.

Run: `npm test` in `backend/` (full suite green — see the delivery
report for exact counts).

## 9. Honest limitations

- **No live debate has happened.** No provider keys exist yet, so
  every council created today refuses to start until Ibrahim adds
  his free keys (`GROQ_API_KEY` at minimum) via the secure vault.
  The debate flow, turn order and proposals are test-backed with a
  mocked gateway only.
- **In-memory store.** Councils, messages, proposals and audit log
  are lost on restart. Production needs Postgres tables (`councils`,
  `council_messages`, `council_proposals`, `council_audit_log`).
- **Synchronous debate.** `start` runs the whole agenda in one
  request. A long agenda (3 items × 6 turns × 4 models of latency)
  will take minutes and can hit HTTP timeouts — a background job +
  WebSocket live feed is the production shape; the Flutter screen
  polls, which is the interim.
- **Proposal parsing is brittle.** A proposal only counts when a
  model emits a well-formed ```` ```proposal ```` JSON block with a
  known target. Models will often not do that; the proposal round
  asks explicitly, but unparseable answers are dropped, not guessed.
- **DeepSeek / Gemma ids are registry ids, not verified live.**
  `deepseek-v4.1-flash` via OpenRouter free and `gemma3:12b` via
  Ollama were not verified against a live host — check the host
  catalogue / Ollama library before relying on them.
- **Cost.** Every turn is a real provider call and counts against
  the free-tier daily caps (Groq 1,000/day, OpenRouter free 50/day).
  A full 3-item council at 6 turns/item uses ~18–22 calls.
