import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:blablax/l10n/gen/app_localizations.dart';
import '../providers/auth_provider.dart';

/// Two-factor login screen (`/2fa`).
///
/// Reached after a login answered 401 `TWO_FACTOR_REQUIRED`: the
/// backend issued NO tokens, so this screen has no session — the
/// email + password from that login are retained in [AuthNotifier]
/// ([AuthNotifier.hasPendingTwoFactor]) and sent with the code to
/// `POST /auth/2fa/verify {email, password, code}`.
///
/// There is deliberately NO "Resend code" button: 2FA is TOTP from the
/// user's authenticator app (`backend/src/auth/two-factor.service.ts`)
/// and the backend has NO resend endpoint — codes refresh every 30 s
/// in the authenticator app itself, so there is nothing to resend.
/// Re-issuing setup (`POST /auth/2fa/setup`) is JWT-guarded and a
/// challenged login has no token yet, so it cannot run from here
/// either. A deep link straight to `/2fa` (no pending challenge)
/// shows an honest "sign in again" state instead of a dead form.
class TwoFactorScreen extends ConsumerStatefulWidget {
  const TwoFactorScreen({super.key});

  @override
  ConsumerState<TwoFactorScreen> createState() => _TwoFactorScreenState();
}

class _TwoFactorScreenState extends ConsumerState<TwoFactorScreen> {
  final _formKey = GlobalKey<FormState>();
  final _codeController = TextEditingController();

  @override
  void dispose() {
    _codeController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    final bool ok = await ref.read(authProvider.notifier).verifyTwoFactor(
          code: _codeController.text.trim(),
        );
    if (!mounted) return;
    if (ok) {
      context.go('/');
    }
    // On failure the error is shown inline from authProvider state.
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final AuthState authState = ref.watch(authProvider);
    final bool isLoading = authState.isLoading;
    final String? error = authState.error;
    final bool hasPendingChallenge =
        ref.read(authProvider.notifier).hasPendingTwoFactor;

    return Scaffold(
      appBar: AppBar(title: Text(l10n.twoFactorTitle)),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                const SizedBox(height: 16),
                Text(
                  l10n.twoFactorHint,
                  style: Theme.of(context).textTheme.headlineMedium,
                ),
                const SizedBox(height: 8),
                Text(l10n.twoFactorCodeHint),
                const SizedBox(height: 32),
                if (!hasPendingChallenge) ...<Widget>[
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color:
                          Theme.of(context).colorScheme.errorContainer,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      l10n.twoFactorNoSession,
                      style: TextStyle(
                        color: Theme.of(context)
                            .colorScheme
                            .onErrorContainer,
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),
                  FilledButton(
                    onPressed: () => context.go('/login'),
                    child: Text(l10n.signIn),
                  ),
                ] else ...<Widget>[
                  TextFormField(
                    controller: _codeController,
                    keyboardType: TextInputType.number,
                    textInputAction: TextInputAction.done,
                    maxLength: 6,
                    inputFormatters: <TextInputFormatter>[
                      FilteringTextInputFormatter.digitsOnly,
                    ],
                    onFieldSubmitted: (_) => _submit(),
                    decoration: InputDecoration(
                      labelText: l10n.verificationCode,
                      prefixIcon: const Icon(Icons.security_outlined),
                      counterText: '',
                    ),
                    validator: (String? value) {
                      final String code = (value ?? '').trim();
                      if (code.length != 6) {
                        return l10n.enterSixDigitCode;
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 16),
                  if (error != null)
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color:
                            Theme.of(context).colorScheme.errorContainer,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        error,
                        style: TextStyle(
                          color: Theme.of(context)
                              .colorScheme
                              .onErrorContainer,
                        ),
                      ),
                    ),
                  const SizedBox(height: 24),
                  FilledButton(
                    onPressed: isLoading ? null : _submit,
                    child: isLoading
                        ? const SizedBox(
                            height: 20,
                            width: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : Text(l10n.verify),
                  ),
                ],
                const SizedBox(height: 16),
                TextButton(
                  onPressed: isLoading ? null : () => context.go('/login'),
                  child: Text(l10n.backToSignIn),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
