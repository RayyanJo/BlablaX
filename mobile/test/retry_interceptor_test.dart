import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:blablax/core/network/retry_interceptor.dart';

/// Adapter that always fails with a connection error (DNS failure), so
/// the interceptor's retry behaviour can be counted without a network.
class _FailingAdapter implements HttpClientAdapter {
  int calls = 0;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    calls++;
    throw DioException(
      requestOptions: options,
      type: DioExceptionType.connectionError,
      error: 'Failed host lookup',
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  test('retries connection errors up to 3 times by default', () async {
    final Dio dio = Dio();
    final _FailingAdapter adapter = _FailingAdapter();
    dio.httpClientAdapter = adapter;
    dio.interceptors.add(RetryOnConnectionErrorInterceptor(dio));

    await expectLater(
      dio.get('https://example.com'),
      throwsA(isA<DioException>()),
    );
    // 1 initial attempt + 3 retries.
    expect(adapter.calls, 4);
  });

  test('blablax_max_retries extra caps retries for auth calls', () async {
    final Dio dio = Dio();
    final _FailingAdapter adapter = _FailingAdapter();
    dio.httpClientAdapter = adapter;
    dio.interceptors.add(RetryOnConnectionErrorInterceptor(dio));

    await expectLater(
      dio.get(
        'https://example.com',
        options: Options(
          extra: <String, dynamic>{
            RetryOnConnectionErrorInterceptor.maxRetriesExtraKey: 1,
          },
        ),
      ),
      throwsA(isA<DioException>()),
    );
    // 1 initial attempt + 1 retry: a failed login surfaces within ~60 s
    // instead of ~2 min on a dead connection.
    expect(adapter.calls, 2);
  });
}
