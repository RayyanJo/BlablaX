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

  /// Per-request override: set
  /// `RequestOptions.extra['blablax_max_retries']` to cap the retries for
  /// that request (default [_maxAttempts]). Auth calls set it to 1 so a
  /// failed login surfaces an error within ~60 s (2 × 30 s connect
  /// timeout) instead of ~2 min on a dead connection, while still
  /// getting a second chance at a flaky DNS lookup.
  static const maxRetriesExtraKey = 'blablax_max_retries';

  static const _delays = <Duration>[
    Duration(seconds: 1),
    Duration(seconds: 2),
    Duration(seconds: 4),
  ];

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) async {
    final attempt = err.requestOptions.extra[_attemptExtraKey] as int? ?? 0;
    final int maxAttempts =
        err.requestOptions.extra[maxRetriesExtraKey] as int? ?? _maxAttempts;
    if (!_shouldRetry(err) || attempt >= maxAttempts) {
      handler.next(err);
      return;
    }
    await Future<void>.delayed(
      _delays[attempt.clamp(0, _delays.length - 1)],
    );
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
