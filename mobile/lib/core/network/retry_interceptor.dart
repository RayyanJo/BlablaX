import 'dart:async';

import 'package:dio/dio.dart';

/// Retries requests that never reached the server.
///
/// On a slow or flaky connection the DNS lookup for the backend host can
/// fail even though the network itself is up (the browser retries the
/// lookup behind the scenes, so the same failure is invisible there).
/// A failed lookup / refused connection means nothing was sent, so
/// retrying is safe for every method, including POSTs: the server never
/// saw the first attempt, so it cannot be double-applied.
///
/// Only [DioExceptionType.connectionError] (DNS failure, connection
/// refused, socket closed before sending) and
/// [DioExceptionType.connectionTimeout] (TCP never established) are
/// retried. A [DioExceptionType.receiveTimeout] is NOT retried: the
/// request may already have been applied server-side (e.g. the account
/// was created while the response was still travelling); the receive
/// timeout is instead long enough (60 s) to cover a cold start of the
/// free hosting tier.
class RetryOnConnectionErrorInterceptor extends Interceptor {
  RetryOnConnectionErrorInterceptor(this._dio);

  final Dio _dio;

  static const _maxAttempts = 3;
  static const _attemptExtraKey = 'blablax_retry_attempt';

  static const _delays = <Duration>[
    Duration(seconds: 1),
    Duration(seconds: 2),
    Duration(seconds: 4),
  ];

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) async {
    final attempt = err.requestOptions.extra[_attemptExtraKey] as int? ?? 0;
    if (!_shouldRetry(err) || attempt >= _maxAttempts) {
      handler.next(err);
      return;
    }
    await Future<void>.delayed(_delays[attempt]);
    err.requestOptions.extra[_attemptExtraKey] = attempt + 1;
    try {
      final response = await _dio.fetch(err.requestOptions);
      handler.resolve(response);
    } on DioException catch (retryErr) {
      handler.next(retryErr);
    }
  }

  bool _shouldRetry(DioException err) {
    return err.type == DioExceptionType.connectionError ||
        err.type == DioExceptionType.connectionTimeout;
  }
}
