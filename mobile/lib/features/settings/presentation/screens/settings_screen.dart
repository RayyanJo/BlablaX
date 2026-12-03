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
import 'package:blablax/core/theme/design_tokens.dart';
import 'package:blablax/features/auth/presentation/providers/auth_provider.dart';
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
// theme; dark stays available via the Appearance setting. There is
// no persisted theme yet — the choice is session-only — so this
// default is what every fresh launch shows.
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

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  // Notification toggles are local state only.
  // TODO(backend): sync notification preferences with the backend.
  bool _pushNotifications = true;
  bool _messageNotifications = true;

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
              onTap: () => context.push('/profile'),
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
                  Icons.block_outlined,
                  color: BlablaXColors.blue,
                ),
                title: Text(l10n.privacy),
                subtitle: Text(l10n.blockedUsersNotAvailable),
                trailing: const Icon(Icons.chevron_right),
                onTap: () {
                  // TODO: blocked-users screen (backend).
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(l10n.blockedUsersNotAvailable),
                    ),
                  );
                },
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

          // ---- (3) Chats: starred messages + archived chats ----
          SectionHeader(title: l10n.chats),
          _SettingsCard(
            children: <Widget>[
              ListTile(
                dense: true,
                visualDensity: VisualDensity.compact,
                leading: const Icon(
                  Icons.star,
                  color: BlablaXColors.starGold,
                ),
                title: Text(l10n.starredMessages),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.push('/starred'),
              ),
              ListTile(
                dense: true,
                visualDensity: VisualDensity.compact,
                leading: const Icon(
                  Icons.archive_outlined,
                  color: BlablaXColors.blue,
                ),
                title: Text(l10n.archived),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.push('/archived'),
              ),
            ],
          ),

          // ---- (4) Notifications (local state only) ----
          SectionHeader(title: l10n.notifications),
          _SettingsCard(
            children: <Widget>[
              SwitchListTile(
                dense: true,
                visualDensity: VisualDensity.compact,
                title: Text(l10n.pushNotifications),
                value: _pushNotifications,
                onChanged: (value) =>
                    setState(() => _pushNotifications = value),
              ),
              SwitchListTile(
                dense: true,
                visualDensity: VisualDensity.compact,
                title: Text(l10n.messageNotifications),
                value: _messageNotifications,
                onChanged: (value) =>
                    setState(() => _messageNotifications = value),
              ),
            ],
          ),

          // ---- (5) Voice & AI: transcription language + output style ----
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

          // ---- (6) Sounds: app sounds on/off (default ON, persisted) ----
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

          // ---- (7) About ----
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
                onTap: () => _logout(context),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _logout(BuildContext context) async {
    // TODO(auth): call the auth logout provider if available and navigate
    // to /login ONLY after the provider confirms logout. Do NOT fake
    // logout success.
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Log out: Not implemented yet')),
    );
    // Intentionally no navigation here: navigation to /login happens only
    // after the auth provider confirms logout.
    // TODO(auth): logout then context.go('/login').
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
