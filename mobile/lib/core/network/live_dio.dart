import 'package:dio/dio.dart';

import '../storage/secure_storage_service.dart';
import 'retry_interceptor.dart';

/// Dio pointed at the BlablaX backend.
///
/// The base URL comes from `--dart-define BLABLAX_API_URL` and MUST include
/// the `/api/v1` prefix, because repositories call bare paths
/// (`/auth/login`, `/conversations`, `/ai/stream/free`, ...). CI passes the
/// live Render URL; local runs default to the dev server.
///
/// Every request carries the stored access token as
/// `Authorization: Bearer <token>` when one is signed in, so authenticated
/// calls (conversations, `/users/me`, AI chat) work. Login and registration
/// need no token and simply send none. This is the same pattern the shared
/// core [ApiClient] uses; the feature providers share this helper instead
/// of each building their own unauthenticated Dio.
Dio buildLiveDio({SecureStorageService? secureStorage}) {
  final storage = secureStorage ?? SecureStorageService();
  final dio = Dio(
    BaseOptions(
      baseUrl: const String.fromEnvironment(
        'BLABLAX_API_URL',
        defaultValue: 'http://localhost:3000',
      ),
      // Generous timeouts for slow connections and for the free tier's
      // cold start (the first request after ~15 min idle can take ~50 s
      // while the host wakes the service). DNS failures are retried by
      // [RetryOnConnectionErrorInterceptor] below.
      connectTimeout: const Duration(seconds: 30),
      receiveTimeout: const Duration(seconds: 60),
      headers: const <String, String>{
        'Content-Type': 'application/json',
        'Accept': 'application/json',
      },
    ),
  );
  dio.interceptors.add(
    InterceptorsWrapper(
      onRequest: (options, handler) async {
        final token = await storage.readAccessToken();
        if (token != null && token.isNotEmpty) {
          options.headers['Authorization'] = 'Bearer $token';
        }
        handler.next(options);
      },
    ),
  );
  // Added last so its onError runs first: retry DNS/connection failures
  // (up to 3 attempts) before the error reaches the caller.
  dio.interceptors.add(RetryOnConnectionErrorInterceptor(dio));
  return dio;
}
