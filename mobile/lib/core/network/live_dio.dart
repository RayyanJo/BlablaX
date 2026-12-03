import 'package:dio/dio.dart';

import '../router/auth_state.dart';
import '../storage/secure_storage_service.dart';
import 'retry_interceptor.dart';
import 'token_refresh.dart';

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
      onError: (error, handler) async {
        if (error.response?.statusCode != 401) {
          handler.next(error);
          return;
        }
        final RequestOptions request = error.requestOptions;
        // Never refresh for the refresh call itself, and never retry a
        // request twice — both would loop or replay a revoked session.
        if (request.path.endsWith('/auth/refresh') ||
            request.extra['blablax_retried'] == true) {
          handler.next(error);
          return;
        }
        final String? newToken =
            await TokenRefresh.refresh(storage: storage, dio: dio);
        if (newToken == null) {
          // Session is unrecoverable: drop the credentials and let the
          // router (listening on authState) send the user to login.
          await storage.clearAuth();
          authState.value = false;
          handler.next(error);
          return;
        }
        request.headers['Authorization'] = 'Bearer $newToken';
        request.extra['blablax_retried'] = true;
        try {
          final Response<dynamic> response =
              await dio.fetch<dynamic>(request);
          handler.resolve(response);
        } on DioException catch (e) {
          handler.next(e);
        }
      },
    ),
  );
  // Added last so its onError runs first: retry DNS/connection failures
  // (up to 3 attempts) before the error reaches the caller.
  dio.interceptors.add(RetryOnConnectionErrorInterceptor(dio));
  return dio;
}
