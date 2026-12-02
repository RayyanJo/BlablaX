import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:blablax/core/errors/app_exceptions.dart';
import 'package:blablax/core/storage/secure_storage_service.dart';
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

// TODO: move this Dio construction into core (ApiClient) once the core agent
// lands it, and inject the shared instance here instead. The base URL is
// the local NestJS dev server; configure it via --dart-define
// BLABLAX_API_URL for other environments.
// TODO: the shared client must attach the stored access token as an
// `Authorization: Bearer <token>` header (e.g. via a Dio interceptor that
// reads SecureStorageService), otherwise authenticated calls such as
// `GET /users/me` will return 401. This local Dio does not do that yet.
final dioProvider = Provider<Dio>((ref) {
  return Dio(
    BaseOptions(
      baseUrl: const String.fromEnvironment(
        'BLABLAX_API_URL',
        defaultValue: 'http://localhost:3000',
      ),
      connectTimeout: const Duration(seconds: 15),
      receiveTimeout: const Duration(seconds: 15),
      headers: <String, String>{'Content-Type': 'application/json'},
    ),
  );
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
      : super(const AuthState.initial());

  final AuthRepository _repository;
  final SecureStorageService _storage;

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
        state = const AuthState.unauthenticated();
        return LoginOutcome.needsTwoFactor;
      }
      final AuthSession session = result.session!;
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

  Future<void> logout() async {
    final String? refreshToken = await _storage.readRefreshToken();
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

  Future<bool> verifyTwoFactor({required String code}) async {
    state = AuthState.loading(user: state.user);
    try {
      final AuthSession session =
          await _repository.verifyTwoFactor(code: code);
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
  }
}

enum LoginOutcome { success, needsTwoFactor, failed }

final authProvider =
    StateNotifierProvider<AuthNotifier, AuthState>((ref) {
  return AuthNotifier(
    ref.watch(authRepositoryProvider),
    ref.watch(secureStorageProvider),
  );
});

/// Convenience alias requested by the feature spec.
final authStateProvider = authProvider;
