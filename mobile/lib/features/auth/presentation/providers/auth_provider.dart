import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:blablax/core/errors/app_exceptions.dart';
import 'package:blablax/core/network/live_dio.dart';
import 'package:blablax/core/notifications/push_notification_service.dart';
import 'package:blablax/core/storage/secure_storage_service.dart';
import 'package:blablax/core/router/auth_state.dart';
import '../../data/models/auth_models.dart';
import '../../data/repositories/auth_repository.dart';

/// Auth state held by [AuthNotifier].
class AuthState {
  const AuthState({
    this.status = AuthStatus.initial,
    this.user,
    this.error,
  });

  const AuthState.initial() : this(status: AuthStatus.initial);
  const AuthState.loading({UserModel? user})
      : this(status: AuthStatus.loading, user: user);
  const AuthState.authenticated(UserModel user)
      : this(status: AuthStatus.authenticated, user: user);
  const AuthState.unauthenticated({String? error})
      : this(status: AuthStatus.unauthenticated, error: error);

  final AuthStatus status;
  final UserModel? user;
  final String? error;

  bool get isAuthenticated => status == AuthStatus.authenticated;
  bool get isLoading => status == AuthStatus.loading;

  AuthState copyWith({
    AuthStatus? status,
    UserModel? user,
    String? error,
  }) {
    return AuthState(
      status: status ?? this.status,
      user: user ?? this.user,
      error: error,
    );
  }
}

enum AuthStatus { initial, loading, authenticated, unauthenticated }

// Shared live-backend Dio (see core/network/live_dio.dart): base URL from
// --dart-define BLABLAX_API_URL (with the /api/v1 prefix) and the stored
// access token attached as `Authorization: Bearer <token>`, so authenticated
// calls such as `GET /users/me` work.
final dioProvider = Provider<Dio>((ref) {
  return buildLiveDio();
});

final authRepositoryProvider = Provider<AuthRepository>((ref) {
  return AuthRepositoryImpl(ref.watch(dioProvider));
});

final secureStorageProvider = Provider<SecureStorageService>((ref) {
  return SecureStorageService();
});

/// Notifier for the auth flow. Persists tokens in secure storage and
/// restores the session on startup via [restoreSession].
class AuthNotifier extends StateNotifier<AuthState> {
  AuthNotifier(this._repository, this._storage)
      : super(const AuthState.initial()) {
    // Keep the router's login flag in sync with the auth state, so the
    // router lets a signed-in user reach the main screen and sends a
    // signed-out user back to /login. Runs on every state change
    // (login, register, Google, 2FA, logout, session restore).
    addListener((AuthState s) {
      authState.value = s.isAuthenticated;
    });
  }

  final AuthRepository _repository;
  final SecureStorageService _storage;

  /// Email + password retained from a login that answered 401
  /// `TWO_FACTOR_REQUIRED` (the backend issues NO tokens for such a
  /// login, so the `/2fa` screen has no session yet). The verify call
  /// needs them — `POST /auth/2fa/verify {email, password, code}`.
  /// Cleared on success, on a fresh login, and on logout. Null when
  /// no 2FA challenge is pending (e.g. a deep link straight to `/2fa`).
  ({String email, String password})? _pendingTwoFactor;

  /// True while a 2FA challenge from a login is waiting for its code.
  bool get hasPendingTwoFactor => _pendingTwoFactor != null;

  /// Restores a saved session, if any. Call once at app startup.
  /// If the access token is expired but a refresh token exists, a refresh
  /// is attempted; on failure the user is signed out.
  Future<void> restoreSession() async {
    state = const AuthState.loading();
    try {
      final String? refreshToken = await _storage.readRefreshToken();
      if (refreshToken == null || refreshToken.isEmpty) {
        state = const AuthState.unauthenticated();
        return;
      }
      final UserModel user = await _repository.getCurrentUser();
      state = AuthState.authenticated(user);
    } on AppException catch (e) {
      // The stored token may be expired; try a refresh before giving up.
      final String? refreshToken = await _storage.readRefreshToken();
      if (refreshToken != null && refreshToken.isNotEmpty) {
        try {
          final AuthSession session = await _repository.refreshSession(
            refreshToken: refreshToken,
          );
          await _persist(session);
          state = AuthState.authenticated(session.user);
          return;
        } on AppException {
          // Refresh failed — fall through to sign out.
        }
      }
      await _storage.clearAuth();
      state = AuthState.unauthenticated(error: e.message);
    } catch (_) {
      state = const AuthState.unauthenticated();
    }
  }

  Future<bool> login({
    required String email,
    required String password,
  }) async {
    state = AuthState.loading(user: state.user);
    try {
      final LoginResult result = await _repository.login(
        email: email,
        password: password,
      );
      if (result.requiresTwoFactor) {
        _pendingTwoFactor = (email: email, password: password);
        state = const AuthState.unauthenticated(
          error: 'Two-factor authentication is required.',
        );
        return false;
      }
      final AuthSession session = result.session!;
      await _persist(session);
      state = AuthState.authenticated(session.user);
      return true;
    } on AppException catch (e) {
      state = AuthState.unauthenticated(error: e.message);
      return false;
    } catch (_) {
      state = const AuthState.unauthenticated(
        error: 'Something went wrong. Please try again.',
      );
      return false;
    }
  }

  /// Returns `true` when login succeeded without 2FA, `false` when the
  /// backend requires a second factor (caller navigates to `/2fa`).
  /// Callers that need to distinguish the two cases should use [login]
  /// together with [state.error]; [loginOrNeedsTwoFactor] is the explicit
  /// variant: it returns `LoginOutcome`.
  Future<LoginOutcome> loginOrNeedsTwoFactor({
    required String email,
    required String password,
  }) async {
    state = AuthState.loading(user: state.user);
    try {
      final LoginResult result = await _repository.login(
        email: email,
        password: password,
      );
      if (result.requiresTwoFactor) {
        // Keep the credentials: POST /auth/2fa/verify needs them and
        // the backend issued no tokens with the challenge.
        _pendingTwoFactor = (email: email, password: password);
        state = const AuthState.unauthenticated();
        return LoginOutcome.needsTwoFactor;
      }
      final AuthSession session = result.session!;
      _pendingTwoFactor = null;
      await _persist(session);
      state = AuthState.authenticated(session.user);
      return LoginOutcome.success;
    } on AppException catch (e) {
      state = AuthState.unauthenticated(error: e.message);
      return LoginOutcome.failed;
    } catch (_) {
      state = const AuthState.unauthenticated(
        error: 'Something went wrong. Please try again.',
      );
      return LoginOutcome.failed;
    }
  }

  /// Signs in with Google ("Continue with Google").
  /// Opens the native account picker; on success the Google ID token is
  /// sent to POST /auth/google and the session is stored exactly like
  /// the email login (same secure-storage flow, no second mechanism).
  /// Returns true on success. A user-cancelled account picker returns
  /// false silently (no error banner); real failures set [AuthState.error].
  Future<bool> signInWithGoogle() async {
    // The WEB OAuth client id from Google Cloud Console, baked in by CI
    // with --dart-define GOOGLE_WEB_CLIENT_ID. Empty until Ibrahim
    // creates the OAuth client and the value is configured.
    const String webClientId = String.fromEnvironment(
      'GOOGLE_WEB_CLIENT_ID',
      defaultValue: '',
    );
    if (webClientId.isEmpty) {
      state = const AuthState.unauthenticated(
        error: 'Google sign-in is not set up yet.',
      );
      return false;
    }
    state = AuthState.loading(user: state.user);
    try {
      final GoogleSignInAccount? account =
          await GoogleSignIn(serverClientId: webClientId).signIn();
      if (account == null) {
        // User dismissed the account picker — not an error.
        state = const AuthState.unauthenticated();
        return false;
      }
      final GoogleSignInAuthentication auth = await account.authentication;
      final String? idToken = auth.idToken;
      if (idToken == null || idToken.isEmpty) {
        state = const AuthState.unauthenticated(
          error: 'Google did not return a sign-in token. Please try again.',
        );
        return false;
      }
      final AuthSession session =
          await _repository.loginWithGoogle(idToken: idToken);
      await _persist(session);
      state = AuthState.authenticated(session.user);
      return true;
    } on AppException catch (e) {
      state = AuthState.unauthenticated(error: e.message);
      return false;
    } on PlatformException catch (e) {
      // ApiException 10 (DEVELOPER_ERROR) means the Android OAuth client
      // for this package + signing key is missing in Google Cloud.
      final String detail = e.toString();
      state = AuthState.unauthenticated(
        error: detail.contains('ApiException: 10')
            ? 'Google sign-in is not configured for this app yet.'
            : 'Google sign-in failed. Please try again.',
      );
      return false;
    } catch (_) {
      state = const AuthState.unauthenticated(
        error: 'Google sign-in failed. Please try again.',
      );
      return false;
    }
  }

  Future<bool> register({
    required String displayName,
    required String email,
    required String password,
  }) async {
    state = AuthState.loading(user: state.user);
    try {
      final AuthSession session = await _repository.register(
        displayName: displayName,
        email: email,
        password: password,
      );
      await _persist(session);
      state = AuthState.authenticated(session.user);
      return true;
    } on AppException catch (e) {
      state = AuthState.unauthenticated(error: e.message);
      return false;
    } catch (_) {
      state = const AuthState.unauthenticated(
        error: 'Something went wrong. Please try again.',
      );
      return false;
    }
  }

  /// Re-reads the signed-in user from `GET /users/me` and replaces the
  /// auth state with the server-confirmed user. Used by the Profile
  /// screen after a save, so the shown name/bio is what the server
  /// stored — never just a local echo.
  Future<void> refreshProfile() async {
    final UserModel user = await _repository.getCurrentUser();
    state = AuthState.authenticated(user);
  }

  /// Saves a profile edit (`PATCH /users/me`) and then re-reads the user
  /// from the server, so the state (and every screen reading it) shows
  /// the confirmed values. Throws the repository's [AppException] on
  /// failure; the caller shows the honest error.
  Future<void> updateProfile({String? displayName, String? bio}) async {
    await _repository.updateProfile(displayName: displayName, bio: bio);
    await refreshProfile();
  }

  /// Sets the profile picture (`POST /users/me/avatar` with the ready
  /// asset's id) and re-reads the user, so the avatar everywhere in
  /// the app is the server-confirmed one.
  Future<void> setAvatar({required String mediaId}) async {
    await _repository.setAvatar(mediaId: mediaId);
    await refreshProfile();
  }

  Future<void> logout() async {
    final String? refreshToken = await _storage.readRefreshToken();
    _pendingTwoFactor = null;
    state = AuthState.loading(user: state.user);
    try {
      if (refreshToken != null && refreshToken.isNotEmpty) {
        await _repository.logout(refreshToken: refreshToken);
      }
    } on AppException {
      // Logout is best-effort: the local session is cleared regardless.
    } finally {
      await _storage.clearAuth();
      state = const AuthState.unauthenticated();
    }
  }

  /// Completes a login challenged with 401 `TWO_FACTOR_REQUIRED`:
  /// `POST /auth/2fa/verify {email, password, code}` with the
  /// credentials retained from that login ([hasPendingTwoFactor]).
  /// Without a pending challenge (e.g. a deep link to `/2fa`) there is
  /// nothing to verify against — returns false with an honest error
  /// instead of calling the backend with empty credentials.
  ///
  /// There is deliberately NO resend here: 2FA is TOTP from the user's
  /// authenticator app (backend `two-factor.service.ts`), and the
  /// backend has no resend endpoint — codes refresh every 30 s in the
  /// app itself. Re-issuing setup (`POST /auth/2fa/setup`) is
  /// JWT-guarded, and a challenged login has no token yet.
  Future<bool> verifyTwoFactor({required String code}) async {
    final ({String email, String password})? pending = _pendingTwoFactor;
    if (pending == null) {
      state = const AuthState.unauthenticated(
        error: 'Your sign-in expired. Please sign in again.',
      );
      return false;
    }
    state = AuthState.loading(user: state.user);
    try {
      final AuthSession session =
          await _repository.verifyTwoFactorLogin(
        email: pending.email,
        password: pending.password,
        code: code,
      );
      _pendingTwoFactor = null;
      await _persist(session);
      state = AuthState.authenticated(session.user);
      return true;
    } on AppException catch (e) {
      state = AuthState.unauthenticated(error: e.message);
      return false;
    } catch (_) {
      state = const AuthState.unauthenticated(
        error: 'Something went wrong. Please try again.',
      );
      return false;
    }
  }

  Future<void> requestTwoFactor() async {
    try {
      await _repository.requestTwoFactor();
    } on AppException catch (e) {
      state = AuthState.unauthenticated(error: e.message);
      rethrow;
    }
  }

  Future<void> _persist(AuthSession session) async {
    await _storage.saveAccessToken(session.accessToken);
    await _storage.saveRefreshToken(session.refreshToken);
    // Now that a token exists, (re-)register this install's FCM token
    // for push. Fire-and-forget and best-effort inside the service:
    // sign-in must never fail or slow down because of push.
    unawaited(PushNotificationService.registerCurrentToken());
  }
}

enum LoginOutcome { success, needsTwoFactor, failed }

final authProvider =
    StateNotifierProvider<AuthNotifier, AuthState>((ref) {
  final AuthNotifier notifier = AuthNotifier(
    ref.watch(authRepositoryProvider),
    ref.watch(secureStorageProvider),
  );
  // Restore a saved session once at startup.
  Future<void>.microtask(notifier.restoreSession);
  return notifier;
});

/// Convenience alias requested by the feature spec.
final authStateProvider = authProvider;
