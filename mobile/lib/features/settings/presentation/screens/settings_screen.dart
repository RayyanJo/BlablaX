// BlablaX — settings screen.
//
// Reorganised (polish round, item 56) into grouped sections in a fixed
// logical order — (1) Account / Profile, (2) Appearance, (3) Chats,
// (4) Notifications, (5) Voice & AI, (6) Sounds, (7) About — with one
// header style, one card style and compact list density throughout, so
// the options sit closer together (typography pass, item 59). Every
// pre-existing setting still works; this is reorganisation only, no
// feature was removed. The Sounds toggle lives in its own section now
// (it used to be a local-only switch inside Notifications) and is
// persisted via [soundEnabledProvider] / [persistSoundEnabled].

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:blablax/core/errors/app_exceptions.dart';
import 'package:blablax/core/notifications/push_notification_service.dart';
import 'package:blablax/core/theme/design_tokens.dart';
import 'package:blablax/features/auth/presentation/providers/auth_provider.dart';
import 'package:blablax/features/settings/data/notification_preferences.dart';
import 'package:blablax/features/settings/data/sound_service.dart';
import 'package:blablax/l10n/gen/app_localizations.dart';
import 'package:blablax/shared/widgets/premium_widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../ai/data/transcription_locales.dart';
import '../../../ai/data/transcription_service.dart';
import '../transcription_settings.dart';

// NOTE: app.dart watches themeModeProvider and localeProvider from here
// and passes them to MaterialApp, so theme and language changes apply
// instantly without a restart.
//
// Default is light (BLUE rebrand, decided 2026-12-03 21:58,
// confirmed 22:00): the primary BlablaX look is the blue light
// theme; dark stays available via the Appearance setting. The choice
// is persisted ([persistThemeMode] / [loadSavedThemeMode], loaded in
// main.dart) so it survives restarts.
final themeModeProvider = StateProvider<ThemeMode>((ref) => ThemeMode.light);

/// App language override, watched by [BlablaXApp] in app.dart.
/// `null` means "follow the system language". Exported (not private) so
/// app.dart can watch it and MaterialApp rebuilds instantly on change —
/// no restart and no device-language change needed.
final localeProvider = StateProvider<Locale?>((ref) => null);

const String _localePrefsKey = 'blablax_locale';

/// Persist the language choice so it survives restarts.
Future<void> persistLocaleChoice(Locale? locale) async {
  final SharedPreferences prefs = await SharedPreferences.getInstance();
  await prefs.setString(_localePrefsKey, locale?.languageCode ?? 'system');
}

/// Load the saved language choice (`null` = system / nothing saved yet).
Future<Locale?> loadSavedLocale() async {
  final SharedPreferences prefs = await SharedPreferences.getInstance();
  final String? code = prefs.getString(_localePrefsKey);
  if (code == 'en') return const Locale('en');
  if (code == 'ar') return const Locale('ar');
  return null;
}

/// Whether the user has ever picked an app language (any stored value
/// counts, including an explicit "system" choice). The first-start
/// language screen (fix round, item 22) is shown only while this is
/// false — see the router redirect in `app_router.dart`.
Future<bool> hasSavedLocaleChoice() async {
  final SharedPreferences prefs = await SharedPreferences.getInstance();
  return prefs.getString(_localePrefsKey) != null;
}

const String _themeModePrefsKey = 'blablax_theme_mode';

/// Persist the theme choice so it survives restarts (it used to reset
/// to Light on every launch).
Future<void> persistThemeMode(ThemeMode mode) async {
  final SharedPreferences prefs = await SharedPreferences.getInstance();
  await prefs.setString(_themeModePrefsKey, mode.name);
}

/// Load the saved theme choice (Light = the default when nothing was
/// saved yet).
Future<ThemeMode> loadSavedThemeMode() async {
  final SharedPreferences prefs = await SharedPreferences.getInstance();
  switch (prefs.getString(_themeModePrefsKey)) {
    case 'dark':
      return ThemeMode.dark;
    case 'system':
      return ThemeMode.system;
    default:
      return ThemeMode.light;
  }
}

/// Image-quality choice for photo sending — the contract with the
/// original-quality worker, which reads this exact key: `'compressed'`
/// (default) or `'original'`. Owned here: UI + persistence only.
const String imageQualityPrefsKey = 'blablax_image_quality';

/// `'compressed'` (default) or `'original'`, watched by the Settings
/// screen. Loaded in `main.dart` before the first frame.
final imageQualityProvider = StateProvider<String>((ref) => 'compressed');

/// Persist the image-quality choice.
Future<void> persistImageQuality(String value) async {
  final SharedPreferences prefs = await SharedPreferences.getInstance();
  await prefs.setString(imageQualityPrefsKey, value);
}

/// Load the saved image-quality choice (`'compressed'` when nothing
/// was saved yet, or when a stale value is stored).
Future<String> loadSavedImageQuality() async {
  final SharedPreferences prefs = await SharedPreferences.getInstance();
  final String? value = prefs.getString(imageQualityPrefsKey);
  if (value == 'original') return 'original';
  return 'compressed';
}

class SettingsScreen extends ConsumerStatefulWidget {
  /// When the Settings tab is hosted inside the 6-tab home shell, the
  /// profile card switches to the Profile tab instead of pushing a
  /// separate /profile route. Standalone use (no callback) keeps the
  /// old push behaviour.
  const SettingsScreen({super.key, this.onOpenProfile});

  final VoidCallback? onOpenProfile;

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  // Notification toggles — REAL, not local-only (round 1, item 10):
  // loaded from GET /notifications/preferences + the local push-device
  // flag, and every change hits the backend (PATCH /notifications/
  // preferences for messages; device register/unregister for the
  // master push switch). A failed save reverts the toggle and shows
  // an honest error instead of a silent lie.
  bool _pushNotifications = true;
  bool _messageNotifications = true;

  static const String _pushEnabledPrefsKey = 'blablax_push_enabled';

  @override
  void initState() {
    super.initState();
    _loadNotificationSettings();
  }

  Future<void> _loadNotificationSettings() async {
    bool pushEnabled = true;
    bool messagesEnabled = true;
    try {
      final SharedPreferences prefs =
          await SharedPreferences.getInstance();
      pushEnabled = prefs.getBool(_pushEnabledPrefsKey) ?? true;
    } catch (_) {
      // Local flag unreadable — defaults stand.
    }
    try {
      final NotificationPreferences prefs = await ref
          .read(notificationPreferencesRepositoryProvider)
          .getPreferences();
      // The single message toggle drives both `messages` (DMs) and
      // `groups`; show ON only when both are on.
      messagesEnabled = prefs.messages && prefs.groups;
    } catch (_) {
      // Backend unreachable — defaults stand; toggling will surface
      // the error then.
    }
    if (!mounted) return;
    setState(() {
      _pushNotifications = pushEnabled;
      _messageNotifications = messagesEnabled;
    });
  }

  Future<void> _setPushNotifications(bool value) async {
    setState(() => _pushNotifications = value);
    try {
      final SharedPreferences prefs =
          await SharedPreferences.getInstance();
      await prefs.setBool(_pushEnabledPrefsKey, value);
    } catch (_) {
      // Local persistence failing must not block the real switch.
    }
    if (value) {
      // Re-register this install's FCM token so pushes flow again.
      await PushNotificationService.registerCurrentToken();
    } else {
      // Unregister the device server-side: with no token stored, no
      // push is ever sent to this device — OFF really stops them.
      await PushNotificationService.unregisterCurrentDevice();
    }
    // register/unregister are best-effort by design and never throw;
    // there is nothing to revert here. (If Firebase is unavailable
    // the toggle still records the intent and the next launch retries
    // registration when the switch is ON.)
  }

  Future<void> _setMessageNotifications(bool value) async {
    final bool previous = _messageNotifications;
    setState(() => _messageNotifications = value);
    try {
      await ref
          .read(notificationPreferencesRepositoryProvider)
          .updateMessagePreferences(enabled: value);
    } on AppException catch (e) {
      if (!mounted) return;
      setState(() => _messageNotifications = previous);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.message)),
      );
    } catch (_) {
      if (!mounted) return;
      setState(() => _messageNotifications = previous);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AppLocalizations.of(context).error)),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final themeMode = ref.watch(themeModeProvider);
    final Locale? locale = ref.watch(localeProvider);
    final String localeValue = locale?.languageCode ?? 'system';
    final AppLocalizations l10n = AppLocalizations.of(context);
    final String transcribeLocale = ref.watch(transcribeLocaleProvider);
    final TranscriptOutputStyle transcribeStyle =
        ref.watch(transcribeStyleProvider);
    final bool soundsEnabled = ref.watch(soundEnabledProvider);
    // Signed-in user for the profile card (same AuthNotifier state the
    // login screens use).
    final user = ref.watch(authProvider).user;
    final String profileName = user != null && user.displayName.isNotEmpty
        ? user.displayName
        : l10n.profile;
    final String profileDetail = user != null && user.email.isNotEmpty
        ? user.email
        : l10n.profileDetailsUnavailable;

    void setLocale(String value) {
      final Locale? next = value == 'system'
          ? null
          : value == 'ar'
              ? const Locale('ar')
              : const Locale('en');
      ref.read(localeProvider.notifier).state = next;
      // Fire-and-forget: the UI already switched; persistence must not
      // block it. A failure here only means "not remembered next launch".
      persistLocaleChoice(next);
    }

    return Scaffold(
      appBar: AppBar(title: Text(l10n.settings)),
      body: ListView(
        padding: const EdgeInsets.only(bottom: BlablaXSpace.xxxl),
        children: [
          // ---- (1) Account / Profile ----
          SectionHeader(title: l10n.account),
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: BlablaXSpace.screenPadding,
            ),
            child: GlassCard(
              onTap: () {
                final VoidCallback? openProfile = widget.onOpenProfile;
                if (openProfile != null) {
                  openProfile();
                } else {
                  context.push('/profile');
                }
              },
              child: Row(
                children: <Widget>[
                  PremiumAvatar(
                    label: profileName,
                    imageUrl: user?.avatarUrl,
                    radius: 28,
                    showRing: true,
                  ),
                  const SizedBox(width: BlablaXSpace.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          profileName,
                          style: Theme.of(context)
                              .textTheme
                              .titleMedium
                              ?.copyWith(fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          profileDetail,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  const Icon(Icons.chevron_right),
                ],
              ),
            ),
          ),
          _SettingsCard(
            children: <Widget>[
              ListTile(
                dense: true,
                visualDensity: VisualDensity.compact,
                leading: const Icon(
                  Icons.devices_outlined,
                  color: BlablaXColors.blue,
                ),
                title: Text(l10n.activeSessions),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.push('/settings/sessions'),
              ),
              ListTile(
                dense: true,
                visualDensity: VisualDensity.compact,
                leading: const Icon(
                  Icons.block_outlined,
                  color: BlablaXColors.blue,
                ),
                // Fix round, item 10: was a dead row showing a "not
                // available yet" snackbar — the app never called the
                // backend block endpoint. Now opens the blocked-users
                // screen, which searches users and blocks via
                // POST /users/block.
                title: Text(l10n.block_blockedUsers),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.push('/settings/blocked-users'),
              ),
            ],
          ),

          // ---- (2) Appearance: theme + language ----
          SectionHeader(title: l10n.appearance),
          _SettingsCard(
            children: <Widget>[
              RadioListTile<ThemeMode>(
                dense: true,
                visualDensity: VisualDensity.compact,
                title: Text(l10n.lightMode),
                value: ThemeMode.light,
                groupValue: themeMode,
                onChanged: (value) {
                  if (value != null) {
                    ref.read(themeModeProvider.notifier).state = value;
                    persistThemeMode(value);
                  }
                },
              ),
              RadioListTile<ThemeMode>(
                dense: true,
                visualDensity: VisualDensity.compact,
                title: Text(l10n.darkMode),
                value: ThemeMode.dark,
                groupValue: themeMode,
                onChanged: (value) {
                  if (value != null) {
                    ref.read(themeModeProvider.notifier).state = value;
                    persistThemeMode(value);
                  }
                },
              ),
              RadioListTile<ThemeMode>(
                dense: true,
                visualDensity: VisualDensity.compact,
                title: Text(l10n.systemTheme),
                value: ThemeMode.system,
                groupValue: themeMode,
                onChanged: (value) {
                  if (value != null) {
                    ref.read(themeModeProvider.notifier).state = value;
                    persistThemeMode(value);
                  }
                },
              ),
            ],
          ),
          _SettingsCard(
            children: <Widget>[
              RadioListTile<String>(
                dense: true,
                visualDensity: VisualDensity.compact,
                title: Text(l10n.system),
                value: 'system',
                groupValue: localeValue,
                onChanged: (value) {
                  if (value != null) setLocale(value);
                },
              ),
              RadioListTile<String>(
                dense: true,
                visualDensity: VisualDensity.compact,
                title: const Text('English'),
                value: 'en',
                groupValue: localeValue,
                onChanged: (value) {
                  if (value != null) setLocale(value);
                },
              ),
              RadioListTile<String>(
                dense: true,
                visualDensity: VisualDensity.compact,
                title: const Text('العربية'),
                value: 'ar',
                groupValue: localeValue,
                onChanged: (value) {
                  if (value != null) setLocale(value);
                },
              ),
            ],
          ),

          // ---- Image quality (round 1 contract): Compressed is the
          // default; Original sends photos at full quality. Persisted
          // under the exact key `blablax_image_quality` — the
          // original-quality send path reads that key.
          _SettingsCard(
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      l10n.imageQuality,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    Text(
                      l10n.imageQualityHint,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              RadioListTile<String>(
                dense: true,
                visualDensity: VisualDensity.compact,
                title: Text(l10n.imageQualityCompressed),
                value: 'compressed',
                groupValue: ref.watch(imageQualityProvider),
                onChanged: (value) {
                  if (value == null) return;
                  ref.read(imageQualityProvider.notifier).state = value;
                  persistImageQuality(value);
                },
              ),
              RadioListTile<String>(
                dense: true,
                visualDensity: VisualDensity.compact,
                title: Text(l10n.imageQualityOriginalLabel),
                value: 'original',
                groupValue: ref.watch(imageQualityProvider),
                onChanged: (value) {
                  if (value == null) return;
                  ref.read(imageQualityProvider.notifier).state = value;
                  persistImageQuality(value);
                },
              ),
            ],
          ),

          // ---- (3) Notifications — real backend wiring (round 1) ----
          SectionHeader(title: l10n.notifications),
          _SettingsCard(
            children: <Widget>[
              SwitchListTile(
                dense: true,
                visualDensity: VisualDensity.compact,
                title: Text(l10n.pushNotifications),
                subtitle: Text(l10n.pushNotificationsHint),
                value: _pushNotifications,
                onChanged: _setPushNotifications,
              ),
              SwitchListTile(
                dense: true,
                visualDensity: VisualDensity.compact,
                title: Text(l10n.messageNotifications),
                subtitle: Text(l10n.messageNotificationsHint),
                value: _messageNotifications,
                onChanged: _setMessageNotifications,
              ),
            ],
          ),

          // ---- (4) Voice & AI: transcription language + output style ----
          // The dialect tag is a hint, not a model switch — Whisper has
          // one Arabic model; Maghrebi dialects are hardest (see the
          // accuracy note under the picker).
          SectionHeader(title: l10n.voiceAndAi),
          _SettingsCard(
            children: <Widget>[
              // Language picker. It used to be a ListTile with the
              // DropdownButton in `trailing`: the dropdown sizes itself
              // to its widest item (the long dialect labels), squeezing
              // the title/subtitle to about one character wide — text
              // rendered one letter per line. The picker is now a
              // full-width row of its own, with the accuracy note
              // below it.
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      l10n.transcriptionLanguage,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    DropdownButton<String>(
                      value: transcribeLocale,
                      isExpanded: true,
                      items: transcriptionLocales
                          .map(
                            (TranscriptionLocale l) => DropdownMenuItem<String>(
                              value: l.id,
                              child: Text(l.label),
                            ),
                          )
                          .toList(),
                      onChanged: (String? value) {
                        if (value == null) return;
                        ref.read(transcribeLocaleProvider.notifier).state =
                            value;
                        persistTranscribeLocale(value);
                      },
                    ),
                    Text(
                      findTranscriptionLocale(transcribeLocale).accuracyNote,
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                  ],
                ),
              ),
              RadioListTile<TranscriptOutputStyle>(
                dense: true,
                visualDensity: VisualDensity.compact,
                title: Text(l10n.transcriptionAsSpoken),
                subtitle: Text(l10n.transcriptionAsSpokenHint),
                value: TranscriptOutputStyle.verbatim,
                groupValue: transcribeStyle,
                onChanged: (TranscriptOutputStyle? value) {
                  if (value == null) return;
                  ref.read(transcribeStyleProvider.notifier).state = value;
                  persistTranscribeStyle(value);
                },
              ),
              RadioListTile<TranscriptOutputStyle>(
                dense: true,
                visualDensity: VisualDensity.compact,
                title: Text(l10n.transcriptionToMsa),
                subtitle: Text(l10n.transcriptionToMsaHint),
                value: TranscriptOutputStyle.msa,
                groupValue: transcribeStyle,
                onChanged: (TranscriptOutputStyle? value) {
                  if (value == null) return;
                  ref.read(transcribeStyleProvider.notifier).state = value;
                  persistTranscribeStyle(value);
                },
              ),
            ],
          ),

          // ---- (5) Sounds: app sounds on/off (default ON, persisted) ----
          SectionHeader(title: l10n.sounds),
          _SettingsCard(
            children: <Widget>[
              SwitchListTile(
                dense: true,
                visualDensity: VisualDensity.compact,
                title: Text(l10n.soundsEnabled),
                subtitle: Text(l10n.soundsHint),
                value: soundsEnabled,
                onChanged: (bool value) {
                  ref.read(soundEnabledProvider.notifier).state = value;
                  persistSoundEnabled(value);
                },
              ),
            ],
          ),

          // ---- (6) About ----
          SectionHeader(title: l10n.about),
          _SettingsCard(
            children: <Widget>[
              ListTile(
                dense: true,
                visualDensity: VisualDensity.compact,
                leading: const Icon(
                  Icons.info_outlined,
                  color: BlablaXColors.blue,
                ),
                title: Text(l10n.appName),
                // Version matches pubspec.yaml `version:`; keep in sync
                // when the app version is bumped.
                subtitle: Text(l10n.aboutVersion('0.1.0+1')),
                trailing: Text(
                  l10n.splashSlogan,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: BlablaXColors.blue,
                        fontWeight: FontWeight.w600,
                      ),
                ),
              ),
            ],
          ),

          const SizedBox(height: BlablaXSpace.xxl),
          // Logout.
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: BlablaXSpace.screenPadding,
            ),
            child: GlassCard(
              child: ListTile(
                dense: true,
                visualDensity: VisualDensity.compact,
                leading: Icon(
                  Icons.logout,
                  color: Theme.of(context).colorScheme.error,
                ),
                title: Text(
                  l10n.logout,
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.error,
                  ),
                ),
                onTap: _logout,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _logout() async {
    // Real logout: POST /auth/logout + clear stored tokens (best
    // effort server-side — the local session is cleared regardless),
    // then /login. The router redirect would send the user to /login
    // anyway once authState flips, but navigate explicitly so the
    // screen leaves immediately after the provider confirms.
    await ref.read(authProvider.notifier).logout();
    if (!mounted) return;
    context.go('/login');
  }
}

/// A rounded glass group card for a settings section.
class _SettingsCard extends StatelessWidget {
  const _SettingsCard({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        BlablaXSpace.screenPadding,
        0,
        BlablaXSpace.screenPadding,
        BlablaXSpace.sm,
      ),
      child: GlassCard(
        padding: EdgeInsets.zero,
        child: Column(children: children),
      ),
    );
  }
}
