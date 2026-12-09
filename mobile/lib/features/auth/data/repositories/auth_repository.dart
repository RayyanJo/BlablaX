import 'package:dio/dio.dart';
import 'package:blablax/core/errors/app_exceptions.dart';
import 'package:blablax/core/network/retry_interceptor.dart';
import '../models/active_session.dart';
import '../models/auth_models.dart';

/// Result of a login that may require a second factor.
/// The backend throws 401 with code `TWO_FACTOR_REQUIRED` (and issues
/// NO tokens) when the account has 2FA enabled — see
/// `backend/src/auth/auth.service.ts` — so [requiresTwoFactor] is set
/// when [AuthRepositoryImpl.login] catches that challenge. The client
/// then completes the login with [verifyTwoFactorLogin]
/// (`POST /auth/2fa/verify {email, password, code}`).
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

  /// Starts 2FA setup for the signed-in user (`POST /auth/2fa/setup`,
  /// JWT-guarded — only for a user who is already signed in). Returns
  /// the TOTP secret + otpauth URI + recovery codes; the user proves
  /// possession with `POST /auth/2fa/confirm`. This is NOT the login
  /// resend path: a user at the `/2fa` screen has no token yet, and
  /// TOTP codes come from their authenticator app (they refresh every
  /// 30 s), so there is nothing to resend — see TwoFactorScreen.
  Future<void> requestTwoFactor();

  /// Completes a login that returned 401 `TWO_FACTOR_REQUIRED`:
  /// `POST /auth/2fa/verify {email, password, code}` (public — no
  /// token yet, the login issued none). Returns the normal session.
  /// Kept separate from [verifyTwoFactor] (the old code-only shape)
  /// so the existing test fakes implementing that shape keep
  /// compiling; the new method has a default throwing implementation
  /// here for the same reason.
  Future<AuthSession> verifyTwoFactorLogin({
    required String email,
    required String password,
    required String code,
  }) {
    throw const AppException(
      'Two-factor verification is not available yet.',
    );
  }

  /// Verifies a 6-digit 2FA code for an already-signed-in user.
  /// Kept for the test fakes and the setup flow; the login flow uses
  /// [verifyTwoFactorLogin] instead (it needs the email + password,
  /// which this shape never carried).
  Future<AuthSession> verifyTwoFactor({required String code});

  /// Returns the signed-in user.
  /// The backend has no `GET /auth/me`; the equivalent is `GET /users/me`
  /// (`backend/src/users/users.controller.ts`).
  Future<UserModel> getCurrentUser();

  /// Updates the signed-in user's profile (`PATCH /users/me`, body:
  /// `displayName` ≤ 100 chars, `bio` ≤ 500 chars, `avatarUrl`).
  /// Only non-null fields are sent. Returns the updated user as the
  /// backend stored it.
  Future<UserModel> updateProfile({String? displayName, String? bio});

  /// Sets the signed-in user's profile picture (`POST /users/me/avatar`
  /// `{mediaId}`). The server resolves `avatarUrl` to a fresh presigned
  /// GET URL in serialization. Returns the updated user as the backend
  /// stored it.
  Future<UserModel> setAvatar({required String mediaId});

  /// Lists the user's active sessions (`GET /auth/sessions`, JWT).
  /// Kept with a default throwing implementation (like
  /// [verifyTwoFactorLogin]) so existing test fakes implementing this
  /// interface keep compiling; the real implementation lives in
  /// [AuthRepositoryImpl].
  Future<List<ActiveSession>> listSessions() {
    throw const AppException('Active sessions are not available yet.');
  }

  /// Revokes one session (`DELETE /auth/sessions/:id`, JWT). Revoking
  /// the current session is a 400 from the backend — the UI offers no
  /// End button for it. Same default-throwing rule as [listSessions].
  Future<void> revokeSession(String sessionId) {
    throw const AppException('Active sessions are not available yet.');
  }
}

class AuthRepositoryImpl implements AuthRepository {
  AuthRepositoryImpl(this._dio);

  final Dio _dio;

  /// Auth calls get at most one retry (see
  /// [RetryOnConnectionErrorInterceptor.maxRetriesExtraKey]): on a dead
  /// connection a failed login must surface an error within ~60 s
  /// (2 × 30 s connect timeout) instead of ~2 min, while still getting
  /// a second chance at a flaky DNS lookup.
  static final Options _authOptions = Options(
    extra: <String, dynamic>{
      RetryOnConnectionErrorInterceptor.maxRetriesExtraKey: 1,
    },
  );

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
        options: _authOptions,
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
      // A 401 carrying the 2FA challenge is NOT a failed login: the
      // backend issued no tokens and the client must complete the login
      // via POST /auth/2fa/verify. Map it to the challenge result
      // instead of throwing "wrong password".
      final AppException mapped = _mapError(e);
      if (mapped is UnauthorizedException &&
          mapped.code == 'TWO_FACTOR_REQUIRED') {
        return const LoginResult(requiresTwoFactor: true);
      }
      throw mapped;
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
        options: _authOptions,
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
        options: _authOptions,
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
  Future<AuthSession> verifyTwoFactorLogin({
    required String email,
    required String password,
    required String code,
  }) async {
    try {
      final Response<Map<String, dynamic>> res =
          await _dio.post<Map<String, dynamic>>(
        '/auth/2fa/verify',
        data: <String, dynamic>{
          'email': email,
          'password': password,
          'code': code,
        },
        options: _authOptions,
      );
      return AuthSession.fromJson(res.data ?? <String, dynamic>{});
    } on DioException catch (e) {
      throw _mapError(e);
    }
  }

  @override
  Future<AuthSession> verifyTwoFactor({required String code}) async {
    // No credentials travel with this shape, so it cannot complete a
    // login — the login flow uses [verifyTwoFactorLogin]. Do not fake
    // a session.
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

  @override
  Future<UserModel> updateProfile({String? displayName, String? bio}) async {
    try {
      final Response<Map<String, dynamic>> res =
          await _dio.patch<Map<String, dynamic>>(
        '/users/me',
        data: <String, dynamic>{
          if (displayName != null) 'displayName': displayName,
          if (bio != null) 'bio': bio,
        },
        options: _authOptions,
      );
      return UserModel.fromJson(res.data ?? <String, dynamic>{});
    } on DioException catch (e) {
      throw _mapError(e);
    }
  }

  @override
  Future<UserModel> setAvatar({required String mediaId}) async {
    try {
      final Response<Map<String, dynamic>> res =
          await _dio.post<Map<String, dynamic>>(
        '/users/me/avatar',
        data: <String, dynamic>{'mediaId': mediaId},
        options: _authOptions,
      );
      final Map<String, dynamic> data = res.data ?? <String, dynamic>{};
      if (data['id'] == null) {
        // The endpoint confirmed the change without returning the
        // user — re-read it so the caller gets the fresh avatarUrl
        // instead of a fabricated one.
        return getCurrentUser();
      }
      return UserModel.fromJson(data);
    } on DioException catch (e) {
      throw _mapError(e);
    }
  }

  @override
  Future<List<ActiveSession>> listSessions() async {
    try {
      final Response<List<dynamic>> res =
          await _dio.get<List<dynamic>>('/auth/sessions');
      final List<dynamic> data = res.data ?? <dynamic>[];
      return data
          .whereType<Map<String, dynamic>>()
          .map(ActiveSession.fromJson)
          .toList();
    } on DioException catch (e) {
      throw _mapError(e);
    }
  }

  @override
  Future<void> revokeSession(String sessionId) async {
    try {
      await _dio.delete<void>('/auth/sessions/$sessionId');
    } on DioException catch (e) {
      throw _mapError(e);
    }
  }

  /// Maps Dio failures to clear Arabic messages for the login/register
  /// screens. The server message is kept only where it carries specific
  /// state (the 2FA challenge); otherwise the Arabic message wins so the
  /// user gets an understandable error instead of an English raw message.
  AppException _mapError(DioException e) {
    final Object? data = e.response?.data;
    String? serverMessage;
    String? serverCode;
    if (data is Map<String, dynamic>) {
      final Object? rawMessage = data['message'];
      serverMessage = rawMessage is List
          ? rawMessage.map((Object? v) => v.toString()).join(', ')
          : rawMessage?.toString();
      serverCode = data['code'] as String?;
    }
    final int? status = e.response?.statusCode;
    switch (e.type) {
      case DioExceptionType.connectionError:
        return const AppException(
          'تعذّر الوصول إلى السيرفر. تأكد من اتصال الإنترنت وحاول مجدداً.',
        );
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
        return const AppException('السيرفر تأخر بالرد. حاول مجدداً.');
      case DioExceptionType.badResponse:
        // A 401 carrying the 2FA challenge keeps the server message AND
        // its code, so the login flow can map it to the two-factor
        // screen instead of "wrong password".
        if (status == 401 || status == 403) {
          if (serverCode == 'TWO_FACTOR_REQUIRED') {
            return UnauthorizedException(
              serverMessage ?? 'Two-factor authentication is required.',
              code: 'TWO_FACTOR_REQUIRED',
            );
          }
          return const UnauthorizedException(
            'الإيميل أو كلمة السر غير صحيحة.',
          );
        }
        if (status == 409) {
          return const AppException(
            'هذا الإيميل مسجّل من قبل. جرّب تسجيل الدخول.',
          );
        }
        return AppException(serverMessage ?? 'حدث خطأ. حاول مجدداً.');
      case DioExceptionType.cancel:
        return const AppException('تم إلغاء الطلب.');
      case DioExceptionType.badCertificate:
        return const AppException(
          'تعذّر التحقق من السيرفر. حاول مجدداً.',
        );
      case DioExceptionType.unknown:
        return AppException(
          serverMessage ?? e.message ?? 'حدث خطأ. حاول مجدداً.',
        );
    }
  }
}
