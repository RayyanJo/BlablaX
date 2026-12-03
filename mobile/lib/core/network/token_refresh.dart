import 'package:dio/dio.dart';

import '../storage/secure_storage_service.dart';

/// Single-flight access-token refresh, shared by every Dio in the app.
///
/// The backend access token lives 15 minutes (`JWT_ACCESS_TTL_SECONDS`,
/// default 900) while the refresh token lives 7 days, and
/// `POST /auth/refresh` rotates the refresh token (single-use). Without
/// this, every 401 forced a fresh login.
///
/// Usage: on a 401, call [refresh] with the Dio that failed. Concurrent
/// 401s coalesce onto one in-flight refresh instead of racing each
/// other (and invalidating each other's rotated refresh tokens).
/// Returns the new access token, or `null` when no usable refresh token
/// exists or the server rejects the refresh — the caller must then clear
/// auth and route to login.
///
/// The refresh POST goes through the passed Dio (same base URL and
/// adapter), so tests can stub it. It carries no bearer token — the
/// endpoint is public — and the 401 handler must never try to refresh
/// the refresh call itself (guard on the `/auth/refresh` path).
class TokenRefresh {
  TokenRefresh._();

  /// True while a refresh is in flight; concurrent callers await it.
  static Future<String?>? _inFlight;

  /// Refreshes the access token once (single-flight) and stores the
  /// rotated pair. Returns the new access token or `null`.
  static Future<String?> refresh({
    required SecureStorageService storage,
    required Dio dio,
  }) async {
    final Future<String?>? inFlight = _inFlight;
    if (inFlight != null) return inFlight;
    final Future<String?> future =
        _doRefresh(storage: storage, dio: dio);
    _inFlight = future;
    try {
      return await future;
    } finally {
      _inFlight = null;
    }
  }

  static Future<String?> _doRefresh({
    required SecureStorageService storage,
    required Dio dio,
  }) async {
    final String? refreshToken = await storage.readRefreshToken();
    if (refreshToken == null || refreshToken.isEmpty) return null;
    try {
      final Response<Map<String, dynamic>> res =
          await dio.post<Map<String, dynamic>>(
        '/auth/refresh',
        data: <String, dynamic>{'refreshToken': refreshToken},
      );
      final Map<String, dynamic> data = res.data ?? <String, dynamic>{};
      // The backend returns a bare TokenPair
      // `{accessToken, refreshToken, userId}`; accept a `tokens` envelope
      // too so a future wrapped shape keeps working.
      final Map<String, dynamic> tokens =
          (data['tokens'] as Map<String, dynamic>?) ?? data;
      final String? accessToken = tokens['accessToken'] as String?;
      final String? nextRefreshToken =
          tokens['refreshToken'] as String?;
      if (accessToken == null || accessToken.isEmpty) return null;
      await storage.saveAccessToken(accessToken);
      if (nextRefreshToken != null && nextRefreshToken.isNotEmpty) {
        await storage.saveRefreshToken(nextRefreshToken);
      }
      return accessToken;
    } catch (_) {
      // Any failure (401 revoked, network, malformed body) means the
      // session cannot be recovered here — the caller logs out.
      return null;
    }
  }
}
