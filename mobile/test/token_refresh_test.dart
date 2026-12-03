import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:blablax/core/network/live_dio.dart';
import 'package:blablax/core/network/token_refresh.dart';
import 'package:blablax/core/router/auth_state.dart';
import 'package:blablax/core/storage/secure_storage_service.dart';

/// In-memory stand-in for the flutter_secure_storage method channel, so
/// token storage can be observed without a device.
class _MemorySecureStorage {
  static const MethodChannel channel =
      MethodChannel('plugins.it_nomads.com/flutter_secure_storage');

  final Map<String, String> store = <String, String>{};

  void install() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (MethodCall call) async {
      final Map<dynamic, dynamic> args =
          (call.arguments as Map?) ?? <dynamic, dynamic>{};
      final String? key = args['key'] as String?;
      switch (call.method) {
        case 'read':
          return store[key];
        case 'write':
          store[key!] = args['value'] as String;
          return null;
        case 'delete':
          store.remove(key);
          return null;
        case 'deleteAll':
          store.clear();
          return null;
        case 'readAll':
          return Map<String, String>.from(store);
        default:
          return null;
      }
    });
  }

  void uninstall() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  }
}

/// Stub adapter: answers from a handler so no network is touched.
class _StubAdapter implements HttpClientAdapter {
  _StubAdapter(this.handler);

  final Future<ResponseBody> Function(RequestOptions options) handler;
  int calls = 0;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    calls++;
    return handler(options);
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody _json(Object? body, int status) {
  return ResponseBody.fromString(
    jsonEncode(body),
    status,
    headers: <String, List<String>>{
      Headers.contentTypeHeader: <String>['application/json'],
    },
  );
}

void main() {
  final _MemorySecureStorage memory = _MemorySecureStorage();
  late SecureStorageService storage;

  setUpAll(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    memory.install();
  });

  tearDownAll(() {
    memory.uninstall();
  });

  setUp(() {
    memory.store.clear();
    authState.value = true;
    storage = SecureStorageService();
  });

  tearDown(() {
    authState.value = true;
  });

  Dio dioWithStub(
    Future<ResponseBody> Function(RequestOptions options) handler,
  ) {
    final Dio dio = buildLiveDio(secureStorage: storage);
    dio.httpClientAdapter = _StubAdapter(handler);
    return dio;
  }

  test('retries once after a successful refresh and stores the rotated tokens',
      () async {
    await storage.saveAccessToken('expired-access');
    await storage.saveRefreshToken('valid-refresh');
    int refreshCalls = 0;
    final Dio dio = dioWithStub((RequestOptions options) async {
      if (options.path.endsWith('/auth/refresh')) {
        refreshCalls++;
        // The backend returns a bare TokenPair (no `tokens` envelope).
        return _json(<String, dynamic>{
          'accessToken': 'new-access',
          'refreshToken': 'new-refresh',
          'userId': 'user-1',
        }, 200);
      }
      final String auth =
          options.headers['Authorization'] as String? ?? '';
      if (auth == 'Bearer new-access') {
        return _json(<dynamic>[
          <String, dynamic>{'id': 'c1'},
        ], 200);
      }
      return _json(<String, dynamic>{'message': 'Unauthorized'}, 401);
    });

    final Response<dynamic> res = await dio.get('/conversations');
    expect(res.statusCode, 200);
    expect(refreshCalls, 1);
    expect(await storage.readAccessToken(), 'new-access');
    // Rotation: the new refresh token replaces the single-use old one.
    expect(await storage.readRefreshToken(), 'new-refresh');
  });

  test('clears auth and flips authState when the refresh is rejected',
      () async {
    await storage.saveAccessToken('expired-access');
    await storage.saveRefreshToken('revoked-refresh');
    final Dio dio = dioWithStub((RequestOptions options) async {
      if (options.path.endsWith('/auth/refresh')) {
        return _json(<String, dynamic>{'message': 'Invalid refresh token'},
            401);
      }
      return _json(<String, dynamic>{'message': 'Unauthorized'}, 401);
    });

    await expectLater(
      dio.get('/conversations'),
      throwsA(isA<DioException>()),
    );
    expect(await storage.readAccessToken(), isNull);
    expect(await storage.readRefreshToken(), isNull);
    expect(authState.value, isFalse);
  });

  test('does not loop on the refresh call itself', () async {
    await storage.saveAccessToken('expired-access');
    await storage.saveRefreshToken('revoked-refresh');
    int calls = 0;
    final Dio dio = dioWithStub((RequestOptions options) async {
      calls++;
      return _json(<String, dynamic>{'message': 'Invalid refresh token'},
          401);
    });

    await expectLater(
      dio.post('/auth/refresh',
          data: <String, dynamic>{'refreshToken': 'revoked-refresh'}),
      throwsA(isA<DioException>()),
    );
    // Exactly one attempt: no refresh-of-the-refresh.
    expect(calls, 1);
    // The guard passes the error through without clearing the session;
    // the caller (AuthRepository) owns that decision.
    expect(await storage.readAccessToken(), 'expired-access');
  });

  test('coalesces concurrent 401s into a single refresh', () async {
    await storage.saveAccessToken('expired-access');
    await storage.saveRefreshToken('valid-refresh');
    int refreshCalls = 0;
    final Dio dio = dioWithStub((RequestOptions options) async {
      if (options.path.endsWith('/auth/refresh')) {
        refreshCalls++;
        return _json(<String, dynamic>{
          'accessToken': 'new-access',
          'refreshToken': 'new-refresh',
          'userId': 'user-1',
        }, 200);
      }
      final String auth =
          options.headers['Authorization'] as String? ?? '';
      if (auth == 'Bearer new-access') {
        return _json(<dynamic>[], 200);
      }
      return _json(<String, dynamic>{'message': 'Unauthorized'}, 401);
    });

    final List<Response<dynamic>> results = await Future.wait(<Future<Response<dynamic>>>[
      dio.get('/conversations'),
      dio.get('/conversations'),
    ]);
    expect(results.map((Response<dynamic> r) => r.statusCode), <int>[200, 200]);
    expect(refreshCalls, 1);
  });

  test('TokenRefresh returns null with no stored refresh token', () async {
    final _StubAdapter adapter = _StubAdapter((RequestOptions options) async {
      return _json(<String, dynamic>{'message': 'should not be called'},
          500);
    });
    final Dio dio = buildLiveDio(secureStorage: storage);
    dio.httpClientAdapter = adapter;
    final String? token =
        await TokenRefresh.refresh(storage: storage, dio: dio);
    expect(token, isNull);
    expect(adapter.calls, 0);
  });
}
