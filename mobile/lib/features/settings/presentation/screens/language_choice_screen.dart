import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:blablax/core/theme/design_tokens.dart';
import 'package:blablax/features/settings/presentation/screens/settings_screen.dart';
import 'package:blablax/l10n/gen/app_localizations.dart';

/// First-start language choice (fix round, item 22): shown once, before
/// login, when the user has never picked an app language (see the router
/// redirect in `app_router.dart` + [hasSavedLocaleChoice]). The choice
/// is persisted via [persistLocaleChoice] and applied instantly through
/// [localeProvider] — the same mechanism Settings uses, so the picker
/// here and the language radios in Settings never disagree.
///
/// Options: follow the phone ("System", with the detected phone
/// language shown), English, or العربية. This is ONLY the app language
/// — per-message text translation is NOT built here (Stream B's
/// translate button covers that separately).
class LanguageChoiceScreen extends ConsumerStatefulWidget {
  const LanguageChoiceScreen({super.key});

  @override
  ConsumerState<LanguageChoiceScreen> createState() =>
      _LanguageChoiceScreenState();
}

class _LanguageChoiceScreenState
    extends ConsumerState<LanguageChoiceScreen> {
  /// 'system' (default — the phone's language), 'en' or 'ar'.
  String _selected = 'system';

  static String _languageName(String code) {
    switch (code) {
      case 'ar':
        return 'العربية';
      case 'en':
        return 'English';
      default:
        return code;
    }
  }

  Future<void> _continue() async {
    final Locale? next = _selected == 'system'
        ? null
        : _selected == 'ar'
            ? const Locale('ar')
            : const Locale('en');
    ref.read(localeProvider.notifier).state = next;
    await persistLocaleChoice(next);
    if (!mounted) return;
    context.go('/login');
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final String detectedCode =
        PlatformDispatcher.instance.locale.languageCode;
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: BlablaXSpace.screenPadding,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              const SizedBox(height: BlablaXSpace.xxxl),
              Text(
                l10n.lang_chooseLanguage,
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
              ),
              const SizedBox(height: BlablaXSpace.sm),
              Text(
                l10n.lang_chooseLanguageHint,
                style: Theme.of(context).textTheme.bodyMedium,
              ),
              const SizedBox(height: BlablaXSpace.xxl),
              RadioListTile<String>(
                key: const Key('langSystemOption'),
                title: Text(l10n.system),
                subtitle: Text(_languageName(detectedCode)),
                value: 'system',
                groupValue: _selected,
                onChanged: (String? value) {
                  if (value != null) setState(() => _selected = value);
                },
              ),
              RadioListTile<String>(
                key: const Key('langEnglishOption'),
                title: const Text('English'),
                value: 'en',
                groupValue: _selected,
                onChanged: (String? value) {
                  if (value != null) setState(() => _selected = value);
                },
              ),
              RadioListTile<String>(
                key: const Key('langArabicOption'),
                title: const Text('العربية'),
                value: 'ar',
                groupValue: _selected,
                onChanged: (String? value) {
                  if (value != null) setState(() => _selected = value);
                },
              ),
              const Spacer(),
              FilledButton(
                key: const Key('langContinueButton'),
                onPressed: _continue,
                child: Text(l10n.lang_continue),
              ),
              const SizedBox(height: BlablaXSpace.xxl),
            ],
          ),
        ),
      ),
    );
  }
}
