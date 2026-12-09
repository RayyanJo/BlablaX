import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:blablax/core/theme/app_theme.dart';
import 'package:blablax/core/theme/brand_background.dart';
import 'package:blablax/core/theme/design_tokens.dart';
import 'package:blablax/features/chat/presentation/widgets/dolphin_widgets.dart';
import 'package:blablax/features/settings/presentation/screens/settings_screen.dart';
import '../providers/auth_provider.dart';
import '../widgets/google_sign_in_button.dart';

/// Login screen — layout, fields, buttons and texts are UNCHANGED
/// (rebrand 2026-12-09 12:18, approved mockup v4): only the logo
/// and the background changed. The screen is now deep blue in both
/// themes ([BrandBackground] + the white B logo), so the form renders
/// with the app's own dark theme for legibility; the AppBar is
/// transparent with a white title.

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _obscurePassword = true;

  /// Which sign-in is in flight (item 61): [AuthState.isLoading] is ONE
  /// shared flag for every auth operation (email login, Google, register,
  /// session restore), so it cannot tell the two buttons apart — the old
  /// code passed it straight to [GoogleSignInButton], which is why an
  /// email login spun BOTH circles. This screen-local flag marks a
  /// Google sign-in specifically; the email spinner shows only when the
  /// shared flag is set AND this flag is not.
  bool _isGoogleLoading = false;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    final LoginOutcome outcome =
        await ref.read(authProvider.notifier).loginOrNeedsTwoFactor(
              email: _emailController.text.trim(),
              password: _passwordController.text,
            );
    if (!mounted) return;
    switch (outcome) {
      case LoginOutcome.success:
        context.go('/');
      case LoginOutcome.needsTwoFactor:
        context.go('/2fa');
      case LoginOutcome.failed:
        // The error is shown inline below from authProvider state.
        break;
    }
  }

  Future<void> _signInWithGoogle() async {
    setState(() => _isGoogleLoading = true);
    try {
      final bool ok =
          await ref.read(authProvider.notifier).signInWithGoogle();
      if (!mounted) return;
      if (ok) {
        context.go('/');
      }
    } finally {
      // On failure the error is shown inline below from authProvider state;
      // a cancelled account picker is silent by design.
      if (mounted) setState(() => _isGoogleLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final AuthState authState = ref.watch(authProvider);
    final bool isLoading = authState.isLoading;
    // Only the email login spins the Sign in button: while Google is
    // signing in, [isLoading] is true too (shared flag) but the spinner
    // belongs to the Google button alone (item 61).
    final bool isEmailLoading = isLoading && !_isGoogleLoading;
    final String? error = authState.error;
    // Language picker (fix round 2, item 6): the language-choice
    // screen only appears when NO locale is saved, so after logout it
    // never shows for a user who already picked Arabic. The picker
    // lives on the login screen itself instead — same
    // [localeProvider] + [persistLocaleChoice] mechanism as Settings,
    // so it switches the app language immediately and remembers it.
    // Nothing else on this screen changes (layout, logo, background).
    final Locale? savedLocale = ref.watch(localeProvider);
    final String localeCode = savedLocale?.languageCode ??
        Localizations.localeOf(context).languageCode;
    final Set<String> selectedLocale =
        <String>{localeCode == 'en' ? 'en' : 'ar'};

    return Scaffold(
      // Deep-blue identity surface: the solid top stop of the
      // gradient sits behind the transparent AppBar; the gradient
      // itself paints the body (see BrandBackground below).
      backgroundColor: BlablaXColors.brandDeepTop,
      appBar: AppBar(
        title: const Text('BlablaX'),
        backgroundColor: Colors.transparent,
        foregroundColor: Colors.white,
        elevation: 0,
      ),
      body: BrandBackground(
        child: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Theme(
              // The form keeps the app's own dark theme, so the
              // fields, buttons and texts stay legible on the deep
              // blue — same widgets, same texts, dark rendering.
              data: AppTheme.darkTheme,
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    const SizedBox(height: 16),
                    // Rebrand 2026-12-09: the white B on the deep blue.
                    const Center(
                      child: DolphinLogo(
                        key: Key('login-logo'),
                        size: 96,
                        variant: BlablaXLogoVariant.dark,
                      ),
                    ),
                    const SizedBox(height: 24),
                Text(
                  'Welcome back',
                  style: Theme.of(context).textTheme.headlineMedium,
                ),
                const SizedBox(height: 8),
                Text(
                  'Sign in to continue to BlablaX.',
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
                const SizedBox(height: 32),
                TextFormField(
                  controller: _emailController,
                  keyboardType: TextInputType.emailAddress,
                  textInputAction: TextInputAction.next,
                  autocorrect: false,
                  decoration: const InputDecoration(
                    labelText: 'Email',
                    prefixIcon: Icon(Icons.email_outlined),
                  ),
                  validator: (String? value) {
                    final String email = (value ?? '').trim();
                    if (email.isEmpty) return 'Email is required.';
                    final bool valid = RegExp(
                      r'^[^@\s]+@[^@\s]+\.[^@\s]+$',
                    ).hasMatch(email);
                    if (!valid) return 'Enter a valid email address.';
                    return null;
                  },
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _passwordController,
                  obscureText: _obscurePassword,
                  textInputAction: TextInputAction.done,
                  onFieldSubmitted: (_) => _submit(),
                  decoration: InputDecoration(
                    labelText: 'Password',
                    prefixIcon: const Icon(Icons.lock_outlined),
                    suffixIcon: IconButton(
                      icon: Icon(
                        _obscurePassword
                            ? Icons.visibility_outlined
                            : Icons.visibility_off_outlined,
                      ),
                      onPressed: () {
                        setState(() {
                          _obscurePassword = !_obscurePassword;
                        });
                      },
                    ),
                  ),
                  validator: (String? value) {
                    if ((value ?? '').isEmpty) {
                      return 'Password is required.';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 16),
                if (error != null)
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Theme.of(context)
                          .colorScheme
                          .errorContainer,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      error,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.onErrorContainer,
                      ),
                    ),
                  ),
                const SizedBox(height: 24),
                FilledButton(
                  onPressed: isLoading ? null : _submit,
                  child: isEmailLoading
                      ? const SizedBox(
                          height: 20,
                          width: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text('Sign in'),
                ),
                // While the request is in flight the spinner alone looks
                // frozen on a slow connection — say so in Arabic.
                if (isEmailLoading)
                  const Padding(
                    padding: EdgeInsets.only(top: 12),
                    child: Text(
                      'جارٍ الاتصال بالسيرفر… قد يستغرق الأمر بعض الوقت على اتصال بطيء',
                      textAlign: TextAlign.center,
                    ),
                  ),
                const SizedBox(height: 16),
                TextButton(
                  onPressed: isLoading ? null : () => context.go('/register'),
                  child: const Text("Don't have an account? Create one"),
                ),
                const SizedBox(height: 8),
                Row(
                  children: <Widget>[
                    const Expanded(child: Divider()),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      child: Text(
                        'or',
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                    ),
                    const Expanded(child: Divider()),
                  ],
                ),
                const SizedBox(height: 16),
                GoogleSignInButton(
                  // Item 61: the Google button spins ONLY for a Google
                  // sign-in — never for an email login (the shared
                  // [AuthState.isLoading] flag covers both, so passing
                  // it here spun both circles at once).
                  isLoading: _isGoogleLoading,
                  onPressed: _signInWithGoogle,
                ),
                // Compact language picker (fix round 2, item 6): the
                // only addition to this screen. Switches the app locale
                // immediately and persists it — logout deliberately
                // does NOT clear the saved locale.
                const SizedBox(height: 24),
                Center(
                  child: SegmentedButton<String>(
                    key: const Key('loginLanguagePicker'),
                    segments: const <ButtonSegment<String>>[
                      ButtonSegment<String>(
                        value: 'ar',
                        label: Text('العربية'),
                      ),
                      ButtonSegment<String>(
                        value: 'en',
                        label: Text('English'),
                      ),
                    ],
                    selected: selectedLocale,
                    showSelectedIcon: false,
                    onSelectionChanged: (Set<String> value) {
                      final Locale next = value.first == 'en'
                          ? const Locale('en')
                          : const Locale('ar');
                      ref.read(localeProvider.notifier).state = next;
                      unawaited(persistLocaleChoice(next));
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
        ),
      ),
    );
  }
}
