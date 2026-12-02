# Council Proposals — Implementation (2026-12-02)

All three proposals from the first live Agent Council debate
(`docs/COUNCIL_DEBATE_2026-12-02.md`) were approved by Ibrahim and
implemented in this round. His extra requirement — voice transcription
in Arabic **dialects (colloquial, per country)** and **British English**
— is implemented in Proposal 3.

Verification (run 2026-12-02, this sandbox):
- Backend `npm test`: **31 suites passed, 2 skipped; 193 tests passed,
  6 skipped, 0 failures** (was 171 tests — +22 new).
- Backend `npm run build`: succeeds, 0 errors.
- Flutter `flutter analyze`: **0 errors, 9 issues** (2 pre-existing
  dead-code warnings + 7 infos, all pre-existing).
- Flutter `flutter test`: **4/4 passed** (Arabic normalisation).
- No live AI call, live Postgres query, or on-device recording was made
  in this round. All provider calls in tests are mocked.

## Proposal 1 — Improve search in conversations

### Built
- **Arabic normalisation** (`backend/src/messages/arabic-normalize.ts`,
  mirrored in `mobile/lib/core/utils/arabic_normalize.dart`): hamza
  أإآٱ→ا, ؤ→و, ئ→ي; ى→ي; ة→ه; diacritics + tatweel stripped; Latin
  lower-cased. Same rules both sides; the spec files are the shared
  contract. Display text is never rewritten — normalisation is
  search-only.
- **Ranked search**: exact normalised matches first, then trigram
  similarity (Dice coefficient, threshold 0.3). In-memory repository
  uses the TypeScript implementation; the Postgres repository ranks
  with `ts_rank(to_tsvector('simple', …))` + `similarity()` over the
  `content_normalized` column. `GET /messages/search` now returns
  `normalizedQuery` alongside results.
- **Migration** (`backend/migrations/002_search_trgm.sql`): enables
  `pg_trgm`, adds the generated `content_normalized` column (via the
  immutable SQL function `blablax_normalize_arabic`), GIN trigram +
  FTS indexes. **Not applied to any live database** — no Postgres runs
  here; apply with `psql $DATABASE_URL -f migrations/002_search_trgm.sql`.
  The Pg search query intentionally fails (rather than silently falling
  back to ILIKE) on a database where 002 has not been applied.
- **Flutter** (`conversation_list_screen.dart`, `chat_repository.dart`):
  the search box sends normalised terms; instant suggestions appear
  as the user types (matching conversation titles + recent searches,
  max 5); backend search runs debounced (300 ms) and results are
  cached in memory for 60 s per normalised query; recent searches
  persist in SharedPreferences. A failed server search never breaks
  the list — local normalised filtering still works.

### Not done / needs a live environment
- The Postgres ranked query has never run against a real Postgres.
  The in-memory ranking is tested; the SQL is reviewed but unexecuted.

## Proposal 2 — Improve the chat conversation UI design

### Built
- **Fonts bundled** (the council asked for Cairo/Tajawal): `Cairo.ttf`
  (variable font, OFL) and `Tajawal-Regular/Medium/Bold.ttf` (OFL) are
  in `mobile/assets/fonts/`, declared in `pubspec.yaml`; `AppTheme`
  sets `fontFamily: 'Cairo'` with fallback
  `['Tajawal', 'IBM Plex Sans Arabic', 'Inter']`. Verified real TTFs
  (`file` output). Inter itself is still not bundled — Latin renders
  in Cairo/Tajawal's Latin glyphs first.
- **Fixed bubble colours by type** (`design_tokens.dart`
  `BlablaXColors.bubbleFillFor()`, `message_bubble.dart`): text own =
  brand gradient; voice own = fixed teal gradient; incoming = fixed
  surface / teal-tinted surface. Nothing changes colour with time.
- **Fixed status corner**: time + ticks in a fixed bottom-end pill
  with a 12% scrim for contrast. No animated indicators.
- **RTL**: own bubbles right; tail corner mirrors directionally.
- Documented in `docs/DESIGN_SYSTEM.md` §22.3 (fonts) and §22.8
  (council UI rules).

### Not done / needs a device
- No screenshots or on-device visual QA; no APK. The font rendering
  and bubble layout are verified only by `flutter analyze` + `flutter test`.

## Proposal 3 — Voice-message-to-text transcription (dialects + British English)

### Built, in the debate's prerequisite order
1. **Recording + playback first.**
   - Recording: `chat_screen.dart` now wires the `record: 5.1.2`
     package (already in pubspec): tap the mic to start, tap again to
     stop and send, with a live timer in the input bar. Short
     recordings (< 1 s) are discarded; microphone denial and recorder
     errors surface as snackbars. Audio is AAC-LC 16 kHz mono in the
     device temp dir.
   - Sending: `ChatNotifier.sendVoice()` posts the voice message with
     the local file path as its media reference (optimistic insert,
     failed-state on error, same as text).
   - Playback: `voice_note_bubble.dart` is now stateful and plays real
     audio with `just_audio: ^0.9.46` (added via `flutter pub add`,
     resolved cleanly). Local paths use `setFilePath`, URLs use
     `setUrl`; progress bar, position/duration, completion handling,
     and a clear error line when playback fails. Only one note plays
     at a time (parent tracks the playing id).
   - **Honest limit:** the audio file lives on the recording device.
     Cross-device playback needs the S3 media-upload flow
     (`ChatRepository.uploadMedia`), which is still unimplemented and
     throws — voice notes are never presented as uploaded anywhere.
     No on-device recording/playback has been tested on a real device
     (no APK/device QA here).
2. **Transcription endpoint** (`backend/src/ai/transcription/`):
   - `POST /ai/transcribe` (multipart `audio`, fields `language`,
     `outputStyle`) → Groq `whisper-large-v3-turbo` via the
     OpenAI-compatible audio endpoint. `GET /ai/transcribe/locales`
     returns the registry. Wired into `AiModule`; guarded by
     `AiAuthGuard` + `AiRateLimitGuard`.
   - No `GROQ_API_KEY` → clear 502 naming the variable. Never a fake
     transcript. Per-user daily cap (env `AI_TRANSCRIBE_DAILY_LIMIT`,
     default 20, in-memory). 25 MB file limit (Groq's).
   - **The Whisper model id is research-based, not live-verified:**
     unlike the chat models, no live Whisper call has been made from
     this sandbox. If Groq renames the model, only `WHISPER_MODEL`
     changes.
3. **Dialect + language registry** (backend
   `transcription-locales.ts`, mirrored in Flutter
   `transcription_locales.dart` — same ids, the client/server contract):
   - Arabic by country: Levantine (Jordan, Palestine, Syria, Lebanon),
     Egyptian, Gulf (Saudi, UAE, Kuwait, Qatar, Bahrain, Oman),
     Iraqi, Yemeni, Sudanese, Maghrebi (Morocco, Algeria, Tunisia,
     Libya), plus MSA (`ar`) and Auto-detect.
   - English: **en-GB (British) first-class** alongside en-US.
   - **Honest limit, stated in code and docs:** Whisper has ONE
     Arabic model. The BCP-47 tag (ar-JO, ar-EG…) is metadata shown on
     the transcript; Whisper itself receives only the base language
     (`ar` / `en`). Per-dialect accuracy varies — Maghrebi/deep
     dialects are hardest, and each registry entry says so in its
     `accuracyNote`.
4. **Output style** (council proposal): per-user choice in Settings
   (persisted in SharedPreferences, restored on launch) — *As spoken
   (dialect)* or *Convert to Modern Standard Arabic*. MSA conversion
   is an optional post-step through the free-tier gateway
   (gpt-oss-120b); converted text is always labelled
   ("Converted to Modern Standard Arabic") and the verbatim original
   is preserved and shown with it. If conversion fails, the verbatim
   transcript is returned instead — a failed conversion never loses
   the transcript.
5. **Flutter UI**: voice-note bubbles get a "Show text" action that
   calls the endpoint and shows the transcript inline with its
   language/dialect chip; Settings gets a transcription language
   picker (Auto + full dialect/country list + English (British) /
   English (US)) and the output-style choice.

### Not done / needs a key, device, or live service
- No live transcription has happened (needs `GROQ_API_KEY` on the
  backend; the key Ibrahim connected is for chat — the same key works
  for Whisper, but no Whisper call has been made with it).
- No on-device recording/playback QA (no APK/device here).
- The council's preferred "on-device Whisper" (privacy) is NOT built:
  this implementation sends audio to Groq. On-device Whisper remains
  a documented future option; the current endpoint's privacy note
  (audio leaves the device) is stated in the service header.
- Audio is not stored by the backend (forwarded to Groq only).

## Files changed (this round)

Backend:
- `backend/src/messages/arabic-normalize.ts` (+ spec)
- `backend/src/messages/messages-search.spec.ts`
- `backend/src/messages/messages.service.ts`,
  `message-search.controller.ts`
- `backend/src/database/in-memory-repositories.ts`,
  `pg-repositories.ts`, `repositories.ts`
- `backend/migrations/002_search_trgm.sql` (not applied anywhere)
- `backend/src/ai/transcription/transcription-locales.ts` (+ spec),
  `transcription.service.ts` (+ spec), `transcription.controller.ts`
- `backend/src/ai/ai.module.ts`, `backend/.env.example`

Flutter:
- `mobile/pubspec.yaml` (fonts bundled, `just_audio: ^0.9.46` added),
  `pubspec.lock`, `mobile/assets/fonts/` (Cairo.ttf, Tajawal ×3)
- `mobile/lib/core/theme/design_tokens.dart`,
  `mobile/lib/core/theme/app_theme.dart`
- `mobile/lib/core/utils/arabic_normalize.dart`,
  `mobile/test/arabic_normalize_test.dart`
- `mobile/lib/features/ai/data/transcription_locales.dart`,
  `transcription_service.dart`
- `mobile/lib/features/chat/data/repositories/chat_repository.dart`
- `mobile/lib/features/chat/presentation/providers/chat_provider.dart`
- `mobile/lib/features/chat/presentation/screens/conversation_list_screen.dart`,
  `chat_screen.dart`
- `mobile/lib/features/chat/presentation/widgets/message_bubble.dart`,
  `voice_note_bubble.dart`
- `mobile/lib/features/settings/presentation/transcription_settings.dart`,
  `mobile/lib/features/settings/presentation/screens/settings_screen.dart`
- `mobile/lib/main.dart` (restores saved transcription prefs)

Docs: this file; `docs/DESIGN_SYSTEM.md` §22.3/§22.8; `DELIVERY.md`
§12 addendum.
