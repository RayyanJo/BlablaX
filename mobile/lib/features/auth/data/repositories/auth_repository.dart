import 'package:dio/dio.dart';
import 'package:blablax/core/errors/app_exceptions.dart';
import '../models/auth_models.dart';

/// Result of a login that may require a second factor.
/// The backend does not yet expose a 2FA verify endpoint (see
/// `backend/src/auth/auth.service.ts`: `setupTwoFactor` / `verifyTwoFactor`
/// throw `NotImplementedException` in Phase 1, and only `POST /auth/2fa/setup`
/// exists). Until the backend ships it, [requiresTwoFactor] is driven by a
/// `requiresTwoFactor` / `twoFactorRequired` flag in the login response if
/// present, and defaults to `false`.
class LoginResult {
  const LoginResult({this.session, this.requiresTwoFactor = false});

  final AuthSession? session;
  final bool requiresTwoFactor;
}

abstract class AuthRepository {
  Future<LoginResult> login({
    required String email,
    required String password,
  });

  Future<AuthSession> register({
    required String displayName,
    required String email,
    required String password,
  });

  /// Signs in with a Google ID token (from the native Google account
  /// picker). The backend verifies the token and creates or links the
  /// account; returns the same session shape as [login]/[register].
  Future<AuthSession> loginWithGoogle({required String idToken});

  Future<void> logout({required String refreshToken});

  Future<AuthSession> refreshSession({
    required String refreshToken,
    UserModel? currentUser,
  });

  /// Starts 2FA setup for the signed-in user.
  /// TODO: backend endpoint is `POST /auth/2fa/setup` today and it is a
  /// Phase 1 stub that throws `NotImplementedException` — do not treat a
  /// success here as a working 2FA flow until the backend implements it.
  Future<void> requestTwoFactor();

  /// Verifies a 6-digit 2FA code.
  /// TODO: no backend endpoint exists for this yet (`POST /auth/2fa/verify`
  /// is planned, not implemented). This method throws [AppException] until
  /// the backend spec lands; the UI surfaces that instead of fake success.
  Future<AuthSession> verifyTwoFactor({required String code});

  /// Returns the signed-in user.
  /// The backend has no `GET /auth/me`; the equivalent is `GET /users/me`
  /// (`backend/src/users/users.controller.ts`).
  Future<UserModel> getCurrentUser();
}

class AuthRepositoryImpl implements AuthRepository {
  AuthRepositoryImpl(this._dio);

  final Dio _dio;

  @override
  Future<LoginResult> login({
    required String email,
    required String password,
  }) async {
    try {
      final Response<Map<String, dynamic>> res =
          await _dio.post<Map<String, dynamic>>(
        '/auth/login',
        data: <String, dynamic>{'email': email, 'password': password},
      );
      final Map<String, dynamic> data = res.data ?? <String, dynamic>{};
      final bool requiresTwoFactor =
          (data['requiresTwoFactor'] as bool?) ??
              (data['twoFactorRequired'] as bool?) ??
              false;
      if (requiresTwoFactor) {
        return const LoginResult(requiresTwoFactor: true);
      }
      return LoginResult(session: AuthSession.fromJson(data));
    } on DioException catch (e) {
      throw _mapError(e);
    }
  }

  @override
  Future<AuthSession> register({
    required String displayName,
    required String email,
    required String password,
  }) async {
    try {
      final Response<Map<String, dynamic>> res =
          await _dio.post<Map<String, dynamic>>(
        '/auth/register',
        data: <String, dynamic>{
          'email': email,
          'displayName': displayName,
          'password': password,
        },
      );
      return AuthSession.fromJson(res.data ?? <String, dynamic>{});
    } on DioException catch (e) {
      throw _mapError(e);
    }
  }

  @override
  Future<AuthSession> loginWithGoogle({required String idToken}) async {
    try {
      final Response<Map<String, dynamic>> res =
          await _dio.post<Map<String, dynamic>>(
        '/auth/google',
        data: <String, dynamic>{'idToken': idToken},
      );
      return AuthSession.fromJson(res.data ?? <String, dynamic>{});
    } on DioException catch (e) {
      throw _mapError(e);
    }
  }

  @override
  Future<void> logout({required String refreshToken}) async {
    try {
      await _dio.post<void>(
        '/auth/logout',
        data: <String, dynamic>{'refreshToken': refreshToken},
      );
    } on DioException catch (e) {
      throw _mapError(e);
    }
  }

  @override
  Future<AuthSession> refreshSession({
    required String refreshToken,
    UserModel? currentUser,
  }) async {
    try {
      final Response<Map<String, dynamic>> res =
          await _dio.post<Map<String, dynamic>>(
        '/auth/refresh',
        data: <String, dynamic>{'refreshToken': refreshToken},
      );
      final Map<String, dynamic> data = res.data ?? <String, dynamic>{};
      // POST /auth/refresh returns only a TokenPair (no user), so the
      // caller passes the currently signed-in user to rebuild the session.
      // TODO: confirm with the backend spec whether refresh should also
      // return the user; if it does, parse it here instead of [currentUser].
      final Map<String, dynamic> tokens =
          (data['tokens'] as Map<String, dynamic>?) ?? data;
      final String accessToken = tokens['accessToken'] as String? ?? '';
      final String newRefreshToken =
          tokens['refreshToken'] as String? ?? refreshToken;
      final UserModel? user = data['user'] is Map<String, dynamic>
          ? UserModel.fromJson(data['user'] as Map<String, dynamic>)
          : currentUser;
      if (accessToken.isEmpty || user == null) {
        throw const AppException('Invalid refresh response from server.');
      }
      final int expiresInSeconds =
          (tokens['expiresIn'] as num?)?.toInt() ?? 900;
      return AuthSession(
        accessToken: accessToken,
        refreshToken: newRefreshToken,
        user: user,
        expiresAt:
            DateTime.now().add(Duration(seconds: expiresInSeconds)),
      );
    } on DioException catch (e) {
      throw _mapError(e);
    } on AppException {
      rethrow;
    }
  }

  @override
  Future<void> requestTwoFactor() async {
    try {
      await _dio.post<void>('/auth/2fa/setup');
    } on DioException catch (e) {
      throw _mapError(e);
    }
  }

  @override
  Future<AuthSession> verifyTwoFactor({required String code}) async {
    // TODO: backend endpoint `POST /auth/2fa/verify` does not exist yet —
    // the backend 2FA methods are Phase 1 stubs. Do not fake a session.
    throw const AppException('Two-factor verification is not available yet.');
  }

  @override
  Future<UserModel> getCurrentUser() async {
    try {
      final Response<Map<String, dynamic>> res =
          await _dio.get<Map<String, dynamic>>('/users/me');
      return UserModel.fromJson(res.data ?? <String, dynamic>{});
    } on DioException catch (e) {
      throw _mapError(e);
    }
  }

  AppException _mapError(DioException e) {
    final Object? data = e.response?.data;
    Object? rawMessage;
    if (data is Map<String, dynamic>) {
      rawMessage = data['message'];
    }
    // NestJS validation errors return `message` as a list of strings.
    final String? serverMessage = rawMessage is List
        ? rawMessage.map((Object? v) => v.toString()).join(', ')
        : rawMessage?.toString();
    final String message =
        serverMessage ?? e.message ?? 'Something went wrong.';
    final int? status = e.response?.statusCode;
    if (status == 401 || status == 403) {
      return UnauthorizedException(message);
    }
    return AppException(message);
  }
}
