# BlablaX Mobile — BUILD STATUS

**Date:** 2026-12-01
**Location:** `~/workspace/blablax/mobile/`
**Flutter/Dart SDK on this VM:** Installed — Flutter **3.24.5** (stable), Dart **3.5.4**, at `/home/hatch/flutter` (corrected 2026-12-01; this line previously read "NOT installed" in the Phase 1 record).

## Update 2026-12-01 ~14:07–14:41 UTC — APK build attempted (no APK yet)

Flutter **is now installed**: 3.24.5 (stable) at `/home/hatch/flutter`
(`~/flutter/bin/flutter --version` verified). JDK 17.0.21.1 (Temurin) at
`/home/hatch/jdk17`. The header line above was corrected 2026-12-01 (it previously read
"NOT installed"); the verdict below still stands because
**no APK was produced**.

Verified this run (all commands run on this VM, times UTC 2026-12-01):

- `flutter pub get` — SUCCEEDED 14:07 (deps resolved; `.dart_tool/`,
  `pubspec.lock`, `lib/l10n/gen/` generated).
- `flutter analyze` — **0 errors** (8.4 s). 8 issues only: 2 dead-code
  warnings (`agent_detail_screen.dart:93,95`), 6 info
  (`prefer_const_constructors`, `avoid_renaming_method_parameters`,
  `prefer_final_fields`). First clean static-analysis result for this code.
- Android SDK installed at `/home/hatch/Android`: cmdline-tools (already
  present) + `platform-tools` r37.0.3 + `platforms;android-34` (ext7 r03) +
  `build-tools;34.0.0`, installed by direct `curl` download + unzip
  (see proxy note). `flutter config --android-sdk /home/hatch/Android`
  set; `flutter doctor` now reports the Android toolchain (SDK 34.0.0).
  Licences written to `~/Android/licenses/android-sdk-license`; the
  `flutter build` runs got past the licence check (reached the Gradle task).
- Gradle 8.3: `gradle-8.3-all.zip` downloaded via `curl` (191 MB, `unzip -t`
  clean) to `/home/hatch/blablax_build/gradle-8.3-all.zip`; the wrapper
  installed it in its dists cache. Flutter engine artifacts for Android
  were already cached (`~/flutter/bin/cache/artifacts/engine/`).

Why there is still no APK — the remaining blocker is the host, not the code:

- 4× `flutter build apk --debug` (and 1× direct `./gradlew assembleDebug
  --no-daemon`) all fail after 7–17 s with `Could not receive a message
  from the daemon`. The Gradle daemons do start; one (pid 9481) accepted
  the Build and began executing, but the client times out on the daemon
  handshake on this slow, memory-starved host.
- The daemons then stall in a `DefaultMemoryManager` loop: a worker
  requests 831,960,268 bytes (~793 MB) while only ~420–740 MB is free
  (host: 8 GB RAM, ~400–700 MB available, shared with other tenants).
  `drop_caches` is not permitted (`/proc/sys/vm/drop_caches: read-only`).
- No `mobile/build/` directory and no `.apk` were produced.

Environment notes for the next attempt:

- `/tmp` is a 512 MB tmpfs: it filled to 100% during the first Gradle
  download and truncated the zip. Use `/home/hatch/blablax_build/tmp` as
  `TMPDIR` / `-Djava.io.tmpdir` (plenty of disk: 146 GB free under /home).
- `sdkmanager` and `flutter doctor --android-licenses` fail here: Java's
  `HttpURLConnection` breaks on the egress proxy (`NoSuchElementException`
  in `doTunneling0`). `curl` through the same proxy works — download SDK
  packages / Gradle with `curl` instead.
- Gradle's user home is `/root/.gradle` (Java `user.home`), not
  `/home/hatch/.gradle` where the Flutter tool writes its proxy settings;
  export `GRADLE_USER_HOME=/home/hatch/.gradle` so the daemon sees them.
- Release signing needs no keystore: `android/app/build.gradle` signs
  release with the debug keys.
- `android/gradle/wrapper/gradle-wrapper.properties` and
  `android/gradle.properties` were temporarily modified during this attempt
  (local `file://` Gradle URL; `-Xmx2G`) and **restored to original**;
  backups are in `/home/hatch/blablax_build/`.

What unblocks the APK: a host (or a quiet moment on this one) with ~2 GB
free RAM, then `flutter build apk --debug` (then `--release`) with
`JAVA_HOME=/home/hatch/jdk17`, `ANDROID_HOME=/home/hatch/Android`.
No APK is claimed until this file records a successful build (ROADMAP
open item 10).

## Update 2026-12-01 ~12:36–15:00 UTC — Second independent attempt (this agent)

A second agent worked the same task on this VM in parallel with the
attempt above (its activity is visible in `/home/hatch/blablax_build/`:
`gradle-8.3-all.zip`, `gradle-wrapper.properties.orig`,
`gradle.properties.orig`, `ziptest.log`). The findings below are this
agent's own, verified independently; where they differ from the section
above, both are recorded rather than reconciled.

Toolchain installed by this agent (all under `~`, all verified):

- Flutter **3.24.5** (stable, framework `dec2ee5c1f`, engine `a18df97ca5`)
  at `/home/hatch/flutter`; Dart **3.5.4**. Tarball SHA-256
  `a7c82f551a9eae018e078f6bb186171e5a77920d35a3d75a61d9a593d0a9e4ae`
  matches the official releases index. (Chosen over latest 3.50.1
  because the scaffold pins `flutter: 3.24.x`.)
- JDK Temurin **17.0.21.1+2** at `/home/hatch/jdk17` (Hatch egress CA
  imported into its cacerts, fingerprint SHA-256
  `30:63:71:DD:26:47:65:1A:71:4C:88:DA:A4:98:02:53:BD:8D:93:36:39:AD:BF:74:96:22:B3:CF:99:A7:FB:CB`).
- Android SDK at `/home/hatch/Android`: `cmdline-tools/latest`,
  `platform-tools` 37.0.3, `platforms;android-34` (rev 3),
  `build-tools;34.0.0`, `ndk;23.1.7779620`. Licences accepted via
  `sdkmanager --licenses`.
- Gradle **8.3** (wrapper dist, installed under `/root/.gradle`).

`flutter doctor` — **incomplete for this agent**: `flutter doctor -v`
hung ~33 min with zero output on the tool's first-run self-`pub get`
(`dart pub get` in `packages/flutter_tools`), was killed (SIGTERM),
and its approval request timed out unanswered. It was **not re-run**.
(The section above reports doctor later showing the Android toolchain;
this agent did not verify that.) The pending doctor approval still
needs the user's decision — do not re-run `flutter doctor` without it.
A second approval (for killing a hung `flutter pub get`) also timed out
unanswered during this session.

`flutter pub get` — **SUCCEEDED** (attempt 5, ~22 s, exit 0,
"Changed 96 dependencies!"; `pubspec.lock` + `.dart_tool/` produced).
Three mechanical `pubspec.yaml` fixes were needed first:

1. `flutter: 3.24.x` is invalid pub syntax → `">=3.24.0 <3.25.0"`.
2. `flutter_webrtc 0.11.0` conflicts with `cached_network_image 3.4.1`
   (`web ^0.5.1` vs `web ^1.0.0`) → `flutter_webrtc: 0.11.7`.
3. `uuid 4.4.0` conflicts with `flutter_cache_manager ^3.4.1`
   (needs `uuid ^4.4.2`) → `uuid: 4.4.2`.
   Also: pub's version-listing fetches stall for minutes through the
   egress proxy (one connection, frozen byte counts); `curl` to the same
   pub.dev URLs answers in ~1 s. Retries eventually succeed.

`flutter gen-l10n` — exit 0; generated `lib/l10n/gen/` (3 files).

`flutter analyze` — **0 errors** (final run exit 0 with
`--no-fatal-warnings --no-fatal-infos`; 8 issues remain: 2 dead-code
warnings in `agent_detail_screen.dart:93,95` — intentional scaffolding,
left alone — and 6 infos). Fixes applied (mechanical only): 4 import
lines `../data/` → `../../data/` (`auth_provider.dart`,
`chat_provider.dart`); 7 `AppException`/`UnauthorizedException` call
sites from named `message:` to positional message (`auth_repository.dart`,
`chat_repository.dart`); `ChatNotifier`: `AsyncNotifier` →
`FamilyAsyncNotifier<List<Message>, String>` (verified against
Riverpod 2.5.1 source). 81 issues → 9 → 8 across the runs.

`flutter test` — exit 1, `Test directory "test" not found`: **0 tests**,
as expected (the scaffold has none).

Android platform scaffold — generated with
`flutter create --platforms=android --org com.blablax --project-name blablax`
(30 files; AGP 8.1.0, Kotlin 1.8.22, Gradle 8.3, compileSdk/targetSdk 34,
minSdk 21, ndk 23.1.7779620). The boilerplate `test/widget_test.dart`
it created was deleted to restore the scaffold's zero-test state.

`flutter build apk --debug` — **10 attempts, no APK** (no `build/`
directory, no `.apk` anywhere). Failure history:

| # | Result |
|---|---|
| 1 | No Android SDK found. |
| 2 | Gradle wrapper SSL error (`Unsupported or unrecognized SSL message`) — wrapper JVM had no proxy settings. |
| 3 | Gradle daemon disappeared after 74.5 s — daemon ran with `-Xmx4G` while only ~891 MiB was available (host 7.7 GiB, ~7 GiB used). |
| 4–7 | `Plugin [id: 'com.android.application', version: '8.1.0'] was not found` — daemon had no proxy (plain `-D` flags in `GRADLE_OPTS` are **not** forwarded to the daemon; a foreign daemon was also reused once). |
| 8 | **AGP 8.1.0 resolved** (first dependency ever downloaded by Gradle here) — then `Plugin [id: 'org.jetbrains.kotlin.android', version: '1.8.22'] was not found` after 1 m 49 s. |
| 9 | Same Kotlin-plugin failure, 1 m 35 s. |
| 10 | Same, fresh daemon, 1 m 46 s. |

Root cause of the remaining blocker (proven with a minimal repro,
`/tmp/TestProxy.java`, Java `HttpURLConnection`, 30 s timeouts, same
proxy/auth/CA as the daemon):

- `https://dl.google.com/...` (AGP marker) → **HTTP 200**.
- `https://plugins.gradle.org/m2/...kotlin...` → **`SocketTimeoutException:
  Read timed out`** (connection establishes, zero bytes arrive).
- `https://repo.maven.apache.org/maven2/...` → **same read timeout**.
- `curl` to all three URLs through the same proxy → **HTTP 200 in ~1 s**.

So the sandbox egress proxy stalls Java's TLS reads for
`plugins.gradle.org` and `repo.maven.apache.org` while `dl.google.com`
works. The Kotlin Gradle plugin 1.8.22 is published only to the Plugin
Portal / Maven Central, so Gradle cannot resolve it here. This is a
sandbox-network limitation, not a code problem: the Dart code is
0-error clean and the AGP plugin already downloads.

Environment mechanics learned (for the next attempt):

- Gradle's user home is `/root/.gradle` (Java `user.home` = `/root`),
  not `/home/hatch/.gradle`. Proxy settings must reach the daemon as
  `systemProp.*` in a `gradle.properties` the daemon reads
  (`/root/.gradle/gradle.properties` worked) — plain `-Dhttps.proxyHost`
  in `GRADLE_OPTS` only configures the wrapper/client JVM.
- `-Djava.net.preferIPv4Stack=true` in `org.gradle.jvmargs` is
  **silently dropped by Gradle 8.3** (verified in the daemon's cmdline
  and `daemonOpts`: `-Djava.io.tmpdir` from the same line is applied,
  `preferIPv4Stack` is not). The working channel is
  `JAVA_TOOL_OPTIONS="-Djava.net.preferIPv4Stack=true"` (inherited by
  the daemon JVM); without it the daemon cannot tunnel through the
  proxy at all (IPv6 first → empty response).
- The wrapper computes **two different dist hash dirs**
  (`.../gradle-8.3-all/atjspk8z8tpkvar6fsw4l4xra/` for flutter-tool
  invocations, `.../6en3ugtfdg5xnpx44z4qbwgas/` for direct `./gradlew`
  invocations); both are now seeded with the complete 8.3 distribution
  so no re-download is needed.
- `android/gradle.properties` is currently
  `org.gradle.jvmargs=-Xmx2G -XX:MaxMetaspaceSize=1G
  -XX:+HeapDumpOnOutOfMemoryError -Djava.net.preferIPv4Stack=true
  -Djava.io.tmpdir=/home/hatch/blablax_build/tmp` (the other agent's
  2G/tmpdir settings plus the no-op-in-that-position `preferIPv4Stack`).
  It was reverted to the original `-Xmx4G` line once by the other
  agent (14:39–14:45); their backup is in `/home/hatch/blablax_build/`.
- Host memory is critically tight (~585–890 MiB available of 7.7 GiB
  even with no build running); the 4 GiB Gradle heap cannot work here.
  `JAVA_TOOL_OPTIONS` also needs the proxy `-D` flags for the wrapper
  download (via `GRADLE_OPTS`); the proxy password was kept only in
  transient `gradle.properties` files, which were deleted at the end
  of this attempt (`~/.gradle/gradle.properties` was restored to the
  other agent's single `jvmargs` line; `/root/.gradle/gradle.properties`
  was removed). No password appears in `mobile/` or the kept logs.

Files changed by this agent (all inside `mobile/` unless noted):

- `pubspec.yaml` — 3 version fixes above.
- `lib/features/auth/presentation/providers/auth_provider.dart` —
  2 import-depth fixes.
- `lib/features/chat/presentation/providers/chat_provider.dart` —
  2 import-depth fixes + `FamilyAsyncNotifier`.
- `lib/features/auth/data/repositories/auth_repository.dart` — 4
  positional-message fixes.
- `lib/features/chat/data/repositories/chat_repository.dart` — 3
  positional-message fixes.
- `android/gradle.properties` — heap 2G + `preferIPv4Stack` + tmpdir
  (see above; other agent may revert).
- Generated (not hand-edited): `pubspec.lock`, `.dart_tool/`,
  `lib/l10n/gen/` (3 files), `android/` (30 files), `.idea/`,
  `blablax.iml`, `android/blablax_android.iml`, `.env` (from `.env.example`).
- Deleted: `test/widget_test.dart` (flutter-create boilerplate).
- Outside `mobile/` (environment): `~/flutter/` + tarball,
  `~/Android/`, `~/jdk17/` + tarball, `/root/.gradle/` (wrapper dists
  + caches; `gradle.properties` removed after use).

What unblocks the APK: a network path where the Gradle daemon (a Java
client) can read `plugins.gradle.org` and `repo.maven.apache.org`
through the proxy — e.g. a host outside this sandbox, or a proxy fix
for Java TLS to those hosts. Then run, with the daemon stopped first:

```bash
export JAVA_HOME=$HOME/jdk17 ANDROID_HOME=$HOME/Android
export GRADLE_OPTS="$(python3 /tmp/proxy_opts.py)"   # proxy -D flags for the wrapper/client
export JAVA_TOOL_OPTIONS="-Djava.net.preferIPv4Stack=true"
cd ~/workspace/blablax/mobile
flutter build apk --debug   # then --release
```

plus `systemProp.*` proxy settings in a `gradle.properties` the daemon
reads (`/root/.gradle/gradle.properties`; delete it afterwards — it
holds the proxy password). The RAM constraint (~2 GiB Gradle heap max)
still applies on this host. No APK is claimed until this file records
a successful build.

## Verdict

**NOT compiled. NOT tested. Scaffold only.**

This directory contains a complete, well-organised Flutter codebase
(40 Dart files, ~5,900 lines, plus ARB localisation files) that a Flutter
developer can open and work from — but **nobody on this VM has compiled
it**. Do not claim it builds, runs, or passes analysis until the steps in
"How to verify" have been run on a machine with the Flutter SDK.

## What was verified here (without a compiler)

- File inventory: 40 Dart files under `lib/`, plus `pubspec.yaml`,
  `analysis_options.yaml`, `l10n.yaml`, `.env.example`, `.gitignore`.
- ARB parity: `lib/l10n/app_en.arb` and `app_ar.arb` both parse as JSON,
  62 keys each, **identical key sets** (checked with Python `json.load`).
- Router/screen constructor match: `LoginScreen()`, `RegisterScreen()`,
  `TwoFactorScreen()`, `ChatScreen({required conversationId})`,
  `AgentDetailScreen({required agentId})`,
  `CallScreen({required conversationId, required isVideo})`,
  `AiChatScreen()`, `AgentListScreen()`, `SettingsScreen()`,
  `AdminScreen()` all exist with the signatures the router uses.
- Auth/chat method-level wiring: screens call `AuthNotifier` methods that
  exist (`loginOrNeedsTwoFactor`, `register`, `verifyTwoFactor`,
  `requestTwoFactor`); chat provider calls repository methods that exist
  (`getConversations`, `getMessages`, `sendMessage`, `markRead`).
- 81 `TODO` comments and 7 files with "Not implemented yet" affordances
  were counted — stubs are labelled, not hidden.

## Reconciliation fixes applied during verification

1. `lib/features/auth/presentation/providers/auth_provider.dart` called
   `_storage.clearAll()` (2×), but `SecureStorageService` only defines
   `clearAuth()`. Fixed to `clearAuth()` — this would have been a
   compile error.
2. `GroupsScreen` navigates to `/groups/:id`, but the router had no such
   route (tap would have 404'd). Added the import and a
   `/groups/:groupId` → `GroupDetailScreen(groupId:)` route.

## How to verify (on a machine with Flutter 3.24.x)

```bash
cd ~/workspace/blablax/mobile
cp .env.example .env
flutter pub get        # resolves deps; also runs flutter gen-l10n
flutter analyze        # must be clean before any "it works" claim
flutter test           # currently: no tests exist (see below)
flutter run -d chrome  # web smoke test
flutter run            # Android / iOS
```

## Known compile risks (unproven until `flutter analyze` runs)

- Dependency versions in `pubspec.yaml` (Riverpod 2.5.1, go_router
  14.2.7, dio 5.7.0, socket_io_client 2.0.3+1, flutter_webrtc 0.11.0,
  etc.) are plausible/stable choices but **version resolution was never
  run** — conflicts are possible.
- `socket_io_client` `OptionBuilder.setAuth` API shape and go_router 14
  API details are assumed, not verified.
- `lib/app.dart` imports `l10n/gen/app_localizations.dart`, which does
  **not exist yet** — it is generated by `flutter gen-l10n` / `pub get`.
  This is expected, not a bug.
- `firstOrNull` and other newer Dart APIs used in feature code are
  unvalidated against SDK ^3.5.0.

## Known wiring gaps (all marked TODO in code)

1. **Router auth state is provisional.** `lib/core/router/app_router.dart`
   uses a self-contained `ValueNotifier<bool> authState`; it is never set
   to `true` by login. Wire it to `AuthNotifier` / `AuthState`.
2. **AI repository is a deliberate stub.** `aiRepositoryProvider` throws
   `UnimplementedError` until core wires Dio + auth. AI screens will
   throw at runtime until this is replaced.
3. **No Bearer interceptor on feature Dio instances.** Auth/chat
   providers build a local `Dio` (base URL `http://localhost:3000`,
   overridable via `--dart-define BLABLAX_API_URL`); authenticated calls
   will 401 until core's `ApiClient` (which has the interceptor) is used.
4. **Theme/locale not wired into `app.dart`.** `themeModeProvider`
   (Settings) exists but `app.dart` hardcodes `ThemeMode.system`;
   language selection is not persisted.
5. **2FA — implemented in the backend in Phase 9–10; mobile wiring
   still unverified.** [Corrected 2026-12-01 — this item previously
   read "2FA is not implemented in the backend. `POST /auth/2fa/setup`
   is a Phase 1 stub; there is no verify endpoint."] TOTP 2FA is now
   implemented and tested server-side: `backend/src/auth/
   two-factor.service.ts` (otplib v13, RFC 6238, 6 digits, 30 s step,
   ±1 step window; 10 single-use bcrypt-hashed recovery codes;
   5 failures → 15-min lockout) with `src/auth/two-factor.spec.ts`
   (9 tests) and endpoints `POST /auth/2fa/setup|confirm|verify|
   disable`, `GET /auth/2fa/status`; login on a 2FA account returns
   401 `TWO_FACTOR_REQUIRED` with no tokens. Caveat: 2FA state is
   **in-memory only** (no `user_two_factor` table yet), so enrolment
   is lost on restart. The mobile `verifyTwoFactor()` path has not
   been run against these endpoints, so the client side of 2FA is
   still unverified end-to-end.
6. **No socket, no local cache, no connectivity.** Typing/presence/
   offline state is local-only; chat repository is network-only
   (drift/hive outbox is a TODO); voice recording/playback is UI-only.
7. **Media upload not implemented.** Presigned-upload flow is a TODO in
   `chat_repository` (backend endpoint `POST /media/presign` exists;
   response shape unconfirmed).
8. **Admin identity is a placeholder.** `isAdmin` defaults to `false`;
   the real role must come from the backend JWT/user profile.
9. **AI streaming format unconfirmed.** Endpoints (`/ai/models`,
   `/ai/agents`, `/ai/chat`, `/ai/usage`) and the SSE chunk format are
   planned, not confirmed against the AI Gateway; a real SSE parser is
   still required.

## Feature completion matrix

| Feature | Status |
| --- | --- |
| Project scaffold, pubspec, analysis options, env example | Implemented, **not tested** (uncompiled) |
| Material 3 light/dark themes, BlablaX branding | Implemented, **not tested** |
| EN + AR localisation (62 keys, RTL/LTR) | Implemented, **not tested** |
| go_router routes + auth redirect | Implemented, **not tested** (auth state provisional) |
| Dio ApiClient + Socket.io service + secure storage | Implemented, **not tested** |
| Auth screens + repository + session (login/register/2FA) | Implemented, **not tested** |
| Chat list / chat screen / bubbles / typing / offline banner | Implemented, **not tested** |
| Groups list/detail, add member | Implemented, **not tested**; remove/mute/leave = not implemented |
| AI chat streaming UI, model selector, agents | Implemented, **not tested**; repository stub blocks runtime |
| Settings (theme/language/notifications/logout) | Partially implemented |
| Admin dashboard | Partially implemented (UI shell, RBAC-gated, no real data) |
| Calls (voice/video) | Partially implemented — **UI + signalling interface only**; not a working call without TURN/STUN + signalling backend + flutter_webrtc wiring |
| Voice-note recording/playback | Not implemented (UI only) |
| Media upload | Not implemented |
| Offline message outbox / local cache | Not implemented |
| Push notifications (FCM/APNs) | Not implemented |
| Automated tests | **Not implemented — zero tests in the scaffold** |
| E2E encryption | Not implemented in this client scaffold |

## Environment notes

- No secrets are hardcoded; `.env.example` contains example URLs only.
- `pubspec.lock` is git-ignored by the scaffold's `.gitignore`; for an
  app (as opposed to a package) the team may prefer committing it for
  reproducible builds — decision left to the Flutter developer.
- Empty `assets/images/` and `assets/icons/` directories exist; no
  brand assets have been created yet (original BlablaX branding only —
  no WhatsApp/Telegram logos or assets were copied).
