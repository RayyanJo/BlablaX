import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:blablax/core/errors/app_exceptions.dart';
import 'package:blablax/features/ai/data/models/ai_models.dart';
import 'package:blablax/features/ai/data/repositories/ai_repository.dart';

/// AiRepository SSE error classification (live report 2026-12-09 09:36).
///
/// The backend sends the real reason as `event: error` with
/// `data: {"message": "...", "status": <http status>}`. The repository
/// must turn that into a coded AppException (not the generic
/// 'ai_error') so the provider and the screen can show the real
/// reason in Arabic. A failed POST (network / timeout / HTTP error
/// before any SSE frame) must be classified the same way instead of
/// leaking a raw DioException.

class _SseAdapter implements HttpClientAdapter {
  _SseAdapter({required this.sseBody, this.throwError});

  final String sseBody;
  final DioException? throwError;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    if (throwError != null) throw throwError!;
    return ResponseBody.fromString(
      sseBody,
      200,
      headers: <String, List<String>>{
        Headers.contentTypeHeader: <String>['text/event-stream'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

AiRepository _repository(_SseAdapter adapter) {
  final Dio dio = Dio(BaseOptions(baseUrl: 'https://api.example.com'));
  dio.httpClientAdapter = adapter;
  return AiRepositoryImpl(dio);
}

final List<AiChatMessage> _history = <AiChatMessage>[
  AiChatMessage(
    id: 'u1',
    role: AiMessageRole.user,
    content: 'مرحبا',
    createdAt: DateTime(2026, 12, 3),
  ),
];

Future<AppException?> _thrownError(AiRepository repository) async {
  try {
    await repository
        .sendChatMessage(modelId: 'm1', history: _history)
        .drain<void>();
  } on AppException catch (e) {
    return e;
  }
  return null;
}

void main() {
  test('SSE 429 daily-limit error becomes code ai_daily_limit', () async {
    final AiRepository repository = _repository(_SseAdapter(
      sseBody: 'event: error\ndata: ${jsonEncode(<String, dynamic>{
            'message':
                'Free-tier daily AI request limit reached (50/50 requests today). '
                    'It resets at midnight UTC; the admin can raise AI_FREE_TIER_DAILY_REQUESTS.',
            'status': 429,
          })}\n\n',
    ));
    final AppException? error = await _thrownError(repository);
    expect(error, isNotNull);
    expect(error!.code, 'ai_daily_limit');
    expect(error.message, contains('daily AI request limit'));
  });

  test('SSE 429 rate-limit error becomes code ai_rate_limit', () async {
    final AiRepository repository = _repository(_SseAdapter(
      sseBody: 'event: error\ndata: ${jsonEncode(<String, dynamic>{
            'message': 'AI rate limit exceeded. Retry after 30s.',
            'status': 429,
          })}\n\n',
    ));
    final AppException? error = await _thrownError(repository);
    expect(error, isNotNull);
    expect(error!.code, 'ai_rate_limit');
  });

  test('SSE 429 daily token-quota error becomes code ai_token_quota_daily', () async {
    final AiRepository repository = _repository(_SseAdapter(
      sseBody: 'event: error\ndata: ${jsonEncode(<String, dynamic>{
            'message':
                'Daily token quota exceeded for plan "free" (50000 used, limit 50000).',
            'status': 429,
          })}\n\n',
    ));
    final AppException? error = await _thrownError(repository);
    expect(error, isNotNull);
    expect(error!.code, 'ai_token_quota_daily');
  });

  test('SSE 429 monthly token-quota error becomes code ai_token_quota_monthly', () async {
    // The monthly quota (free plan: 500,000/month) is enforced in
    // preFlight on every chat path including the free-tier stream.
    // Its server message must never read as the daily limit.
    final AiRepository repository = _repository(_SseAdapter(
      sseBody: 'event: error\ndata: ${jsonEncode(<String, dynamic>{
            'message': 'Monthly token quota exceeded for plan "free".',
            'status': 429,
          })}\n\n',
    ));
    final AppException? error = await _thrownError(repository);
    expect(error, isNotNull);
    expect(error!.code, 'ai_token_quota_monthly');
  });

  test('SSE 429 per-request limit error becomes code ai_token_quota_request', () async {
    final AiRepository repository = _repository(_SseAdapter(
      sseBody: 'event: error\ndata: ${jsonEncode(<String, dynamic>{
            'message':
                'Request exceeds the per-request limit of 4096 tokens for plan "free".',
            'status': 429,
          })}\n\n',
    ));
    final AppException? error = await _thrownError(repository);
    expect(error, isNotNull);
    expect(error!.code, 'ai_token_quota_request');
  });

  test('a stream that ends with no [DONE] and no content becomes code ai_network', () async {
    // The stream was cut before the first chunk (slow connection):
    // not an empty reply, an interrupted one.
    final AiRepository repository = _repository(_SseAdapter(sseBody: ''));
    final AppException? error = await _thrownError(repository);
    expect(error, isNotNull);
    expect(error!.code, 'ai_network');
  });

  test('a stream cut mid-reply becomes code ai_network', () async {
    final AiRepository repository = _repository(_SseAdapter(
      sseBody: 'data: ${jsonEncode(<String, dynamic>{
            'delta': 'مرح',
            'done': false,
          })}\n\n',
    ));
    final AppException? error = await _thrownError(repository);
    expect(error, isNotNull);
    expect(error!.code, 'ai_network');
  });

  test('SSE 502 chain-exhausted error becomes code ai_provider_down', () async {
    final AiRepository repository = _repository(_SseAdapter(
      sseBody: 'event: error\ndata: ${jsonEncode(<String, dynamic>{
            'message':
                'All free-tier AI providers failed, so no reply was generated. '
                    'groq (openai/gpt-oss-120b): 429 Too Many Requests.',
            'status': 502,
          })}\n\n',
    ));
    final AppException? error = await _thrownError(repository);
    expect(error, isNotNull);
    expect(error!.code, 'ai_provider_down');
  });

  test('SSE error without a message still classifies by status', () async {
    final AiRepository repository = _repository(_SseAdapter(
      sseBody: 'event: error\ndata: ${jsonEncode(<String, dynamic>{
            'status': 429,
          })}\n\n',
    ));
    final AppException? error = await _thrownError(repository);
    expect(error, isNotNull);
    expect(error!.code, 'ai_rate_limit');
  });

  test('a connection failure becomes code ai_network, not a raw DioException',
      () async {
    final AiRepository repository = _repository(_SseAdapter(
      sseBody: '',
      throwError: DioException(
        requestOptions: RequestOptions(path: '/ai/stream/free'),
        type: DioExceptionType.connectionError,
        error: 'Connection failed',
      ),
    ));
    final AppException? error = await _thrownError(repository);
    expect(error, isNotNull);
    expect(error!.code, 'ai_network');
  });

  test('a successful stream still yields deltas', () async {
    final AiRepository repository = _repository(_SseAdapter(
      sseBody: 'data: ${jsonEncode(<String, dynamic>{
            'delta': 'مرحبا',
            'done': false,
          })}\n\ndata: [DONE]\n\n',
    ));
    final List<String> chunks = await repository
        .sendChatMessage(modelId: 'm1', history: _history)
        .map((AiChatChunk chunk) => chunk.text)
        .toList();
    expect(chunks, <String>['مرحبا']);
  });

  test('classifyAiChatError maps status and message to a kind', () {
    expect(
      classifyAiChatError(status: 429, message: 'Free-tier daily AI request limit reached (50/50)'),
      AiChatErrorKind.dailyLimit,
    );
    expect(
      classifyAiChatError(status: 429, message: 'AI rate limit exceeded. Retry after 30s.'),
      AiChatErrorKind.rateLimit,
    );
    expect(
      classifyAiChatError(status: 429, message: 'Daily token quota exceeded for plan "free".'),
      AiChatErrorKind.tokenQuotaDaily,
    );
    expect(
      classifyAiChatError(status: 429, message: 'Monthly token quota exceeded for plan "free".'),
      AiChatErrorKind.tokenQuotaMonthly,
    );
    expect(
      classifyAiChatError(status: 429, message: 'Request exceeds the per-request limit of 4096 tokens for plan "free".'),
      AiChatErrorKind.tokenQuotaRequest,
    );
    expect(
      classifyAiChatError(status: 502, message: 'All free-tier AI providers failed.'),
      AiChatErrorKind.providerDown,
    );
    expect(
      classifyAiChatError(status: 502, message: 'AI gateway error.'),
      AiChatErrorKind.providerDown,
    );
    expect(
      classifyAiChatError(network: true),
      AiChatErrorKind.network,
    );
    expect(
      classifyAiChatError(status: 429, message: 'something else'),
      AiChatErrorKind.rateLimit,
    );
    expect(
      classifyAiChatError(),
      AiChatErrorKind.unknown,
    );
  });
}
