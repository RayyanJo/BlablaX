// BlablaX — settings screen.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:blablax/core/theme/design_tokens.dart';
import 'package:blablax/shared/widgets/premium_widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../ai/data/transcription_locales.dart';
import '../../../ai/data/transcription_service.dart';
import '../transcription_settings.dart';

// NOTE: app.dart watches themeModeProvider and localeProvider from here
// and passes them to MaterialApp, so theme and language changes apply
// instantly without a restart.
final themeModeProvider = StateProvider<ThemeMode>((ref) => ThemeMode.system);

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
  bool _soundEnabled = true;

  @override
  Widget build(BuildContext context) {
    final themeMode = ref.watch(themeModeProvider);
    final Locale? locale = ref.watch(localeProvider);
    final String localeValue = locale?.languageCode ?? 'system';
    final String transcribeLocale = ref.watch(transcribeLocaleProvider);
    final TranscriptOutputStyle transcribeStyle =
        ref.watch(transcribeStyleProvider);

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
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        padding: const EdgeInsets.only(bottom: BlablaXSpace.xxxl),
        children: [
          // Premium profile header — gradient avatar on a glass card.
          Padding(
            padding: const EdgeInsets.fromLTRB(
              BlablaXSpace.screenPadding,
              BlablaXSpace.lg,
              BlablaXSpace.screenPadding,
              0,
            ),
            child: GlassCard(
              child: Row(
                children: <Widget>[
                  Container(
                    padding: const EdgeInsets.all(3),
                    decoration: const BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: BlablaXColors.brandGradient,
                    ),
                    child: const CircleAvatar(
                      radius: 30,
                      backgroundColor: Colors.white,
                      child: Icon(
                        Icons.person,
                        size: 32,
                        color: BlablaXColors.violet,
                      ),
                    ),
                  ),
                  const SizedBox(width: BlablaXSpace.lg),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          'Profile',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        SizedBox(height: 4),
                        Text('Sign-in details are not available yet.'),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),

          // Appearance.
          const SectionHeader(title: 'Appearance'),
          _SettingsCard(
            children: <Widget>[
              RadioListTile<ThemeMode>(
                title: const Text('Light'),
                value: ThemeMode.light,
                groupValue: themeMode,
                onChanged: (value) {
                  if (value != null) {
                    ref.read(themeModeProvider.notifier).state = value;
                  }
                },
              ),
              RadioListTile<ThemeMode>(
                title: const Text('Dark'),
                value: ThemeMode.dark,
                groupValue: themeMode,
                onChanged: (value) {
                  if (value != null) {
                    ref.read(themeModeProvider.notifier).state = value;
                  }
                },
              ),
              RadioListTile<ThemeMode>(
                title: const Text('System'),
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

          // Language — one tap, applies instantly, saved for next launch.
          const SectionHeader(title: 'Language'),
          _SettingsCard(
            children: <Widget>[
              RadioListTile<String>(
                title: const Text('System'),
                value: 'system',
                groupValue: localeValue,
                onChanged: (value) {
                  if (value != null) setLocale(value);
                },
              ),
              RadioListTile<String>(
                title: const Text('English'),
                value: 'en',
                groupValue: localeValue,
                onChanged: (value) {
                  if (value != null) setLocale(value);
                },
              ),
              RadioListTile<String>(
                title: const Text('العربية'),
                value: 'ar',
                groupValue: localeValue,
                onChanged: (value) {
                  if (value != null) setLocale(value);
                },
              ),
            ],
          ),

          // Voice transcription (Council proposal 3): which dialect /
          // language Whisper should expect, and whether transcripts are
          // shown as spoken or converted to Modern Standard Arabic.
          // The dialect tag is a hint, not a model switch — Whisper has
          // one Arabic model; Maghrebi dialects are hardest (see the
          // accuracy note under the picker).
          const SectionHeader(title: 'Voice transcription'),
          _SettingsCard(
            children: <Widget>[
              ListTile(
                title: const Text('Transcription language'),
                subtitle: Text(
                  findTranscriptionLocale(transcribeLocale).accuracyNote,
                ),
                trailing: DropdownButton<String>(
                  value: transcribeLocale,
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
                    ref.read(transcribeLocaleProvider.notifier).state = value;
                    persistTranscribeLocale(value);
                  },
                ),
              ),
              RadioListTile<TranscriptOutputStyle>(
                title: const Text('As spoken (dialect)'),
                subtitle: const Text('Transcript shows the words as said.'),
                value: TranscriptOutputStyle.verbatim,
                groupValue: transcribeStyle,
                onChanged: (TranscriptOutputStyle? value) {
                  if (value == null) return;
                  ref.read(transcribeStyleProvider.notifier).state = value;
                  persistTranscribeStyle(value);
                },
              ),
              RadioListTile<TranscriptOutputStyle>(
                title: const Text('Convert to Modern Standard Arabic'),
                subtitle: const Text(
                  'Converted text is labelled, and the original dialect text is kept with it.',
                ),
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

          // Notifications (local state only).
          const SectionHeader(title: 'Notifications'),
          _SettingsCard(
            children: <Widget>[
              SwitchListTile(
                title: const Text('Push notifications'),
                value: _pushNotifications,
                onChanged: (value) =>
                    setState(() => _pushNotifications = value),
              ),
              SwitchListTile(
                title: const Text('Message notifications'),
                value: _messageNotifications,
                onChanged: (value) =>
                    setState(() => _messageNotifications = value),
              ),
              SwitchListTile(
                title: const Text('Sounds'),
                value: _soundEnabled,
                onChanged: (value) => setState(() => _soundEnabled = value),
              ),
            ],
          ),

          // Privacy.
          const SectionHeader(title: 'Privacy'),
          _SettingsCard(
            children: <Widget>[
              ListTile(
                title: const Text('Blocked users'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () {
                  // TODO: blocked-users screen (backend).
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Blocked users: Not implemented yet'),
                    ),
                  );
                },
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
                leading: Icon(
                  Icons.logout,
                  color: Theme.of(context).colorScheme.error,
                ),
                title: Text(
                  'Log out',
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
      padding: const EdgeInsets.symmetric(
        horizontal: BlablaXSpace.screenPadding,
      ),
      child: GlassCard(
        padding: EdgeInsets.zero,
        child: Column(children: children),
      ),
    );
  }
}
