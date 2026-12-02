# BlablaX — Flutter App

BlablaX is a cross-platform messaging and AI communication ecosystem.
This Flutter codebase is the **mobile + web client**: one codebase targets
**Android, iOS, and web** (Flutter web). The backend API, admin dashboard,
and AI gateway live in sibling directories under `~/workspace/blablax/`
(`backend/`, `admin/`, `ai-gateway/`).

> **Honest status:** this scaffold was written on a VM **without the
> Flutter/Dart SDK installed**. It has **not** been compiled, `flutter pub get`
> has **not** been run, and `flutter analyze` has **not** been run.
> See [BUILD_STATUS.md](BUILD_STATUS.md) for the full verification record
> and the known gaps to close before treating this as runnable.

## Quick start

```bash
# 1. Install Flutter 3.24.x (Dart SDK ^3.5.0) — https://docs.flutter.dev/get-started/install
flutter doctor

# 2. From this directory (~/workspace/blablax/mobile)
cp .env.example .env        # then edit .env — never commit real secrets
flutter pub get             # resolves dependencies + runs flutter gen-l10n
flutter analyze             # static analysis (must pass before any release claim)
flutter test                # unit/widget tests (see "Testing" below)

# 3. Run
flutter run                          # Android emulator / iOS simulator / Chrome
flutter run -d chrome                # web explicitly
flutter run --dart-define BLABLAX_API_URL=http://localhost:3000
```

### Environment config

Copy `.env.example` to `.env` (git-ignored). Keys:

| Key | Purpose | Default |
| --- | --- | --- |
| `BLABLAX_API_BASE_URL` | NestJS backend REST base URL | `https://api.blablax.example` |
| `BLABLAX_WS_URL` | Socket.io base URL | `https://api.blablax.example` |
| `SENTRY_DSN` | Crash reporting (optional) | empty |

`--dart-define BLABLAX_API_URL=...` overrides the API URL at build time
for local development. No secrets are hardcoded anywhere in the app;
provider API keys for AI models **must stay on the backend** — the app
only ever calls the backend AI Gateway.

### Backend

The auth/chat repositories are aligned to the NestJS backend in
`~/workspace/blablax/backend/src/` (endpoints such as
`POST /auth/login|register|refresh|logout`, `GET /users/me`,
`GET/POST /conversations`, `GET/POST /conversations/:id/messages`,
`POST /media/presign`). If the backend contract changes, update the
repositories in `lib/features/*/data/repositories/` first — the UI
depends on the repository interfaces, not on raw HTTP.

## Architecture

```
lib/
  main.dart            Entry point: dotenv load, ProviderScope, BlablaXApp
  app.dart             MaterialApp.router, themes, locales
  core/
    constants/         ApiConfig, routes, storage keys, limits
    theme/             BlablaX brand theme (Material 3, light + dark)
    router/            go_router routes + auth redirect + HomeScreen shell
    network/           Dio ApiClient (Bearer interceptor), Socket.io service
    storage/           FlutterSecureStorage wrapper
    errors/            AppException hierarchy
    utils/             Form validators
  l10n/                app_en.arb / app_ar.arb (generated code -> lib/l10n/gen/)
  shared/widgets/      EmptyState, LoadingSkeleton
  features/
    auth/              Login / register / 2FA, session, AuthNotifier
    chat/              Conversation list, chat screen, bubbles, voice-note UI
    groups/            Group list + detail, member management
    ai/                AI chat (streaming), model selector, agent list/detail
    calls/             Call screen UI + signalling interface (see below)
    settings/          Profile, appearance, language, notifications, logout
    admin/             Admin dashboard, RBAC-gated
```

### State management — Riverpod

Riverpod (`flutter_riverpod` 2.5.1) was chosen over Bloc because it gives
compile-time-safe providers, testable state without a `BuildContext`, and
first-class async/streaming state (`AsyncValue`, `StreamProvider`) for
chat, presence, and AI streaming — the same reactive benefits as Bloc
with far less boilerplate for this app's many small, composable states.

### Theming & localisation

- Material 3, light + dark + system themes; appearance is switchable from
  Settings (`themeModeProvider` in `features/settings` — **note:** `app.dart`
  currently hardcodes `ThemeMode.system`; wire it to that provider).
- Original BlablaX brand identity: deep indigo/violet palette
  (`#5B4DFF` family). No WhatsApp/Telegram logos, colours, or assets.
- Full Arabic RTL + English LTR via `flutter_localizations` and ARB files
  (`lib/l10n/app_en.arb`, `app_ar.arb`, 62 keys each, identical key sets).
  Generated localisations are produced by `flutter gen-l10n` into
  `lib/l10n/gen/` (do not hand-edit generated files).

### Routing

`go_router` 14. Key routes: `/login`, `/register`, `/2fa`, `/` (bottom-nav
shell: Chats / Groups / AI / Settings), `/chat/:conversationId`,
`/groups/:groupId`, `/ai-chat`, `/agents`, `/agents/:agentId`,
`/call/:conversationId?video=true`, `/admin`. Unauthenticated users are
redirected to `/login`. The router currently uses a self-contained
`ValueNotifier<bool> authState` — **TODO: wire it to `AuthNotifier`**
after a successful login / on logout.

## What works, what is honestly a stub

No mock buttons are presented as working. Every stub shows
"Not implemented yet" and carries a `TODO` in code. Summary:

| Area | Status |
| --- | --- |
| Auth UI + repository (login/register/2FA screens, token storage) | Implemented, **not tested**; 2FA verify endpoint does not exist in the backend yet, so verify surfaces an honest error |
| Chat list / chat screen / bubbles / typing / offline banner | Implemented, **not tested**; socket + local cache not wired, so typing/presence/offline state is local-only |
| Groups list/detail, add member | Implemented, **not tested**; remove/mute/leave are stubs |
| AI chat streaming UI, model selector, agent list/detail | Implemented, **not tested**; streaming parser is provisional until the AI Gateway SSE format is final; `aiRepositoryProvider` throws `UnimplementedError` until core wires Dio + auth |
| Settings (theme/language/notifications) | Partially implemented; theme + locale are not yet wired into `app.dart` |
| Admin dashboard | UI shell only, RBAC-gated (`isAdmin` defaults to `false`); no real admin data |
| Calls | **UI + signalling interface only** — not a working call without a TURN/STUN server, signalling backend, and `flutter_webrtc` wiring |
| Voice-note recording/playback | UI only — no audio is captured or sent yet |
| Media upload | Not implemented — presigned-upload flow is a TODO in `chat_repository` |

See [BUILD_STATUS.md](BUILD_STATUS.md) for the full feature matrix.

## Testing

There are currently **no tests** in this scaffold — that is a known gap,
not an oversight to hide. Before any release claim, add:

```bash
flutter test                                   # unit + widget tests
flutter test --coverage
flutter analyze
```

Priority test targets: `AuthNotifier` (login/2FA/logout flows),
`ChatNotifier` (optimistic send → sent/failed + retry), AI streaming
incremental updates, router redirects, ARB key parity (en vs ar).

## Contributing / next steps

1. Run `flutter pub get && flutter analyze` and fix every error — the
   scaffold is uncompiled (see BUILD_STATUS.md § Known compile risks).
2. Wire `authState` in the router to `AuthNotifier`; wire
   `aiRepositoryProvider` to core's Dio `ApiClient`; attach the Bearer
   interceptor to the auth/chat repositories' Dio instances.
3. Wire `themeModeProvider` into `app.dart` and persist locale selection.
4. Implement the Socket.io connection in `ChatNotifier` (typing, presence,
   message delivery) and a local outbox cache (drift/hive) for offline send.
5. Add tests (see above) and CI (`flutter analyze` + `flutter test`).
