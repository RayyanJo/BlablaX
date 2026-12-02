import 'package:dio/dio.dart';

import '../constants/app_constants.dart';
import '../errors/app_exceptions.dart';
import '../storage/secure_storage_service.dart';
import 'retry_interceptor.dart';

/// Dio HTTP client for the BlablaX API.
///
/// Base URL comes from [ApiConfig] (`.env` `BLABLAX_API_BASE_URL`, falling
/// back to the example placeholder host). No real backend URL is hardcoded
/// beyond that example default.
class ApiClient {
  ApiClient({Dio? dio, SecureStorageService? secureStorage})
      : _secureStorage = secureStorage ?? SecureStorageService(),
        _dio = dio ??
            Dio(
              BaseOptions(
                baseUrl: ApiConfig.baseUrl,
                // Generous timeouts for slow connections and for the free
                // tier's cold start (see live_dio.dart for the reasoning).
                connectTimeout: const Duration(seconds: 30),
                receiveTimeout: const Duration(seconds: 60),
                headers: const {
                  'Content-Type': 'application/json',
                  'Accept': 'application/json',
                },
              ),
            ) {
    _dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) async {
          final token = await _secureStorage.readAccessToken();
          if (token != null && token.isNotEmpty) {
            options.headers['Authorization'] = 'Bearer $token';
          }
          handler.next(options);
        },
        onError: (error, handler) async {
          if (error.response?.statusCode == 401) {
            // TODO: Attempt a refresh-token flow here, and only if that
            // fails clear the token and route to /login. For now, clear
            // the stored credentials so a stale session cannot loop.
            // TODO: Navigate to the login route via the router's authState
            // (set authState.value = false in app_router.dart).
            await _secureStorage.clearAuth();
            handler.reject(
              DioException(
                requestOptions: error.requestOptions,
                response: error.response,
                error: const UnauthorizedException(
                  'Your session has expired. Please log in again.',
                  code: 'unauthorized',
                ),
              ),
            );
            return;
          }
          handler.next(error);
        },
      ),
    );
    // Added last so its onError runs first: retry DNS/connection failures
    // (up to 3 attempts) before the error reaches the caller.
    _dio.interceptors.add(RetryOnConnectionErrorInterceptor(_dio));
  }

  final Dio _dio;
  final SecureStorageService _secureStorage;

  Dio get dio => _dio;

  Future<Response<T>> get<T>(String path,
          {Map<String, dynamic>? queryParameters}) async {
    try {
      return await _dio.get<T>(path, queryParameters: queryParameters);
    } on DioException catch (e) {
      throw _mapError(e);
    }
  }

  Future<Response<T>> post<T>(String path, {Object? data}) async {
    try {
      return await _dio.post<T>(path, data: data);
    } on DioException catch (e) {
      throw _mapError(e);
    }
  }

  Future<Response<T>> put<T>(String path, {Object? data}) async {
    try {
      return await _dio.put<T>(path, data: data);
    } on DioException catch (e) {
      throw _mapError(e);
    }
  }

  Future<Response<T>> delete<T>(String path) async {
    try {
      return await _dio.delete<T>(path);
    } on DioException catch (e) {
      throw _mapError(e);
    }
  }

  AppException _mapError(DioException e) {
    if (e.error is AppException) return e.error as AppException;
    final status = e.response?.statusCode;
    final data = e.response?.data;
    final message = data is Map<String, dynamic>
        ? (data['message'] as String? ?? data['error'] as String?)
        : null;
    switch (e.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
      case DioExceptionType.connectionError:
        return const NetworkException(
          'Could not reach the server. Check your connection and try again.',
          code: 'network_error',
        );
      case DioExceptionType.badResponse:
        if (status == 401) {
          return UnauthorizedException(
            message ?? 'Your session has expired. Please log in again.',
            code: 'unauthorized',
          );
        }
        if (status != null && status >= 400 && status < 500) {
          final fieldErrors = data is Map<String, dynamic> &&
                  data['errors'] is Map<String, dynamic>
              ? (data['errors'] as Map<String, dynamic>).map(
                  (k, v) => MapEntry(
                      k, (v as List).map((e) => e.toString()).toList()),
                )
              : null;
          return ValidationException(
            message ?? 'The request was not valid.',
            code: 'validation_error',
            fieldErrors: fieldErrors,
          );
        }
        return ServerException(
          message ?? 'Something went wrong on the server.',
          code: 'server_error',
          statusCode: status,
        );
      case DioExceptionType.cancel:
        return const AppException('Request was cancelled.', code: 'cancelled');
      case DioExceptionType.badCertificate:
      case DioExceptionType.unknown:
        return NetworkException(
          message ?? 'A network error occurred.',
          code: 'network_error',
        );
    }
  }
}
