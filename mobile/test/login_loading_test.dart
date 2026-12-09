import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:blablax/core/storage/secure_storage_service.dart';
import 'package:blablax/features/auth/data/models/auth_models.dart';
import 'package:blablax/features/auth/data/models/active_session.dart';
import 'package:blablax/features/auth/data/repositories/auth_repository.dart';
import 'package:blablax/features/auth/presentation/providers/auth_provider.dart';
import 'package:blablax/features/auth/presentation/screens/login_screen.dart';
import 'package:blablax/features/auth/presentation/screens/register_screen.dart';

/// Item 61 — "two circles spin together": the login screen passed the
/// ONE shared [AuthState.isLoading] flag to both the Sign in button and
/// the Google button, so an email login spun both spinners at once.
/// These tests drive a real email login against a repository whose
/// login never returns, and assert exactly ONE spinner is visible —
/// in the Sign in button — while the Google button keeps its label.
class HangingAuthRepository implements AuthRepository {
  final Completer<LoginResult> loginCompleter = Completer<LoginResult>();
  final Completer<AuthSession> registerCompleter =
      Completer<AuthSession>();

  @override
  Future<LoginResult> login({
    required String email,
    required String password,
  }) =>
      loginCompleter.future;

  @override
  Future<AuthSession> register({
    required String displayName,
    required String email,
    required String password,
  }) =>
      registerCompleter.future;

  @override
  Future<AuthSession> loginWithGoogle({required String idToken}) =>
      throw UnimplementedError();

  @override
  Future<void> logout({required String refreshToken}) =>
      throw UnimplementedError();

  @override
  Future<AuthSession> refreshSession({
    required String refreshToken,
    UserModel? currentUser,
  }) =>
      throw UnimplementedError();

  @override
  Future<void> requestTwoFactor() => throw UnimplementedError();

  @override
  Future<AuthSession> verifyTwoFactor({required String code}) =>
      throw UnimplementedError();

  @override
  Future<AuthSession> verifyTwoFactorLogin({
    required String email,
    required String password,
    required String code,
  }) =>
      throw UnimplementedError();

  @override
  Future<UserModel> getCurrentUser() => throw UnimplementedError();

  @override
  Future<UserModel> updateProfile({String? displayName, String? bio}) =>
      throw UnimplementedError();
  @override
  Future<UserModel> setAvatar({required String mediaId}) =>
      throw UnimplementedError();

  @override
  Future<List<ActiveSession>> listSessions() => throw UnimplementedError();

  @override
  Future<void> revokeSession(String sessionId) => throw UnimplementedError();
}

/// Session restore must complete for the test to start from the idle
/// screen: the real [SecureStorageService] talks to a platform channel
/// with no mock in tests, so restore would sit in `loading` and the
/// Sign in button would already show its spinner. A storage that
/// reports "no saved session" lets restore finish at once.
class _NoSavedSessionStorage extends SecureStorageService {
  @override
  Future<String?> readRefreshToken() async => null;
}

Future<void> _pumpLogin(
  WidgetTester tester,
  HangingAuthRepository repository,
) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: <Override>[
        authRepositoryProvider.overrideWithValue(repository),
        secureStorageProvider
            .overrideWithValue(_NoSavedSessionStorage()),
      ],
      child: const MaterialApp(home: LoginScreen()),
    ),
  );
  // Let the startup session restore finish (loading -> unauthenticated)
  // so the screen starts idle, with no spinner.
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
}

Future<void> _pumpRegister(
  WidgetTester tester,
  HangingAuthRepository repository,
) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: <Override>[
        authRepositoryProvider.overrideWithValue(repository),
        secureStorageProvider
            .overrideWithValue(_NoSavedSessionStorage()),
      ],
      child: const MaterialApp(home: RegisterScreen()),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
}

void main() {
  group('login screen loading indicators (item 61)', () {
    testWidgets('idle: no spinner, both buttons show their labels',
        (WidgetTester tester) async {
      await _pumpLogin(tester, HangingAuthRepository());
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(find.text('Sign in'), findsOneWidget);
      expect(find.text('Continue with Google'), findsOneWidget);
    });

    testWidgets(
        'email login in progress: exactly ONE spinner, in the Sign in '
        'button — the Google button keeps its label',
        (WidgetTester tester) async {
      final HangingAuthRepository repository = HangingAuthRepository();
      await _pumpLogin(tester, repository);

      await tester.enterText(
        find.byType(TextFormField).at(0),
        'test@blablax.local',
      );
      await tester.enterText(
        find.byType(TextFormField).at(1),
        'password123',
      );
      await tester.tap(find.text('Sign in'));
      // The repository never answers, so the login stays in flight.
      await tester.pump();

      expect(
        find.byType(CircularProgressIndicator),
        findsOneWidget,
        reason: 'a normal login must show exactly one spinner',
      );
      // ...and it is the Sign in button's: the Google button still
      // shows "Continue with Google" instead of a second spinner.
      expect(find.text('Continue with Google'), findsOneWidget);
      expect(find.text('Sign in'), findsNothing);
    });

    testWidgets('idle register screen: no spinner, both buttons labelled',
        (WidgetTester tester) async {
      await _pumpRegister(tester, HangingAuthRepository());
      expect(find.byType(CircularProgressIndicator), findsNothing);
      // The AppBar title is 'Create account' too — scope to the button.
      expect(
        find.widgetWithText(FilledButton, 'Create account'),
        findsOneWidget,
      );
      expect(find.text('Continue with Google'), findsOneWidget);
    });

    testWidgets(
        'email registration in progress: exactly ONE spinner, in the '
        'Create account button', (WidgetTester tester) async {
      final HangingAuthRepository repository = HangingAuthRepository();
      await _pumpRegister(tester, repository);

      await tester.enterText(
        find.byType(TextFormField).at(0),
        'Tester',
      );
      await tester.enterText(
        find.byType(TextFormField).at(1),
        'test@blablax.local',
      );
      await tester.enterText(
        find.byType(TextFormField).at(2),
        'password123',
      );
      await tester.enterText(
        find.byType(TextFormField).at(3),
        'password123',
      );
      await tester.tap(find.byType(CheckboxListTile));
      await tester.pump();
      await tester.tap(
        find.widgetWithText(FilledButton, 'Create account'),
      );
      // The repository never answers, so registration stays in flight.
      await tester.pump();

      expect(
        find.byType(CircularProgressIndicator),
        findsOneWidget,
        reason: 'a normal registration must show exactly one spinner',
      );
      expect(find.text('Continue with Google'), findsOneWidget);
      expect(
        find.widgetWithText(FilledButton, 'Create account'),
        findsNothing,
      );
    });
  });
}
