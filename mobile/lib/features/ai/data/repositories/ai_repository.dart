// BlablaX — AI repository.
//
// IMPORTANT: No provider API keys in the app. Credentials stay on the
// backend AI Gateway; the app only calls the backend with the user's
// authenticated session (via Dio, configured elsewhere in core/).
//
// Endpoints match the live backend AI Gateway
// (`POST /ai/stream/free` SSE, `GET /ai/models`): the free-tier stream
// sends `data: {"delta": "...", "done": false}` frames and ends with
// `data: [DONE]`; errors arrive as `event: error` frames.

import 'dart:convert';

import 'package:dio/dio.dart';

import 'package:blablax/core/errors/app_exceptions.dart';
import '../models/ai_models.dart';

/// Why an AI chat turn failed, as classified from the backend's SSE
/// `event: error` frame (`{message, status}`) or from the Dio failure
/// of the POST itself.
///
/// The server already sends the real reason (live report 2026-12-09
/// 09:36: "مرحبا" failed 4 times while the backend was returning the
/// reason) — but the app used to swallow it into one generic bubble.
/// The kind travels with the error (AppException.code) through the
/// provider to the screen, which renders the matching Arabic text.
enum AiChatErrorKind {
  /// Free-tier daily request cap (50/day): "Free-tier daily AI
  /// request limit reached (50/50 requests today)…", HTTP 429.
  dailyLimit,

  /// Burst rate limit: "AI rate limit exceeded. Retry after Xs.",
  /// HTTP 429.
  rateLimit,

  /// Token quota: "Daily token quota exceeded…" / "Monthly token
  /// quota exceeded…" / "Request exceeds the per-request limit…",
  /// HTTP 429. Daily, monthly and per-request are DIFFERENT reasons
  /// with different fixes (wait until midnight / wait until next
  /// month / shorten the message), so they are separate kinds — the
  /// monthly one especially must never read as the daily one.
  tokenQuotaDaily,

  /// Monthly token quota (free plan: 500,000/month): "Monthly token
  /// quota exceeded for plan …". Enforced in preFlight on every chat
  /// path including the free-tier stream.
  tokenQuotaMonthly,

  /// One request too big: "Request exceeds the per-request limit of
  /// 4096 tokens…". Retrying the same message cannot help; the
  /// message (or the history behind it) must get shorter.
  tokenQuotaRequest,

  /// Every provider failed or the gateway is down: "All free-tier AI
  /// providers failed…", HTTP 502/503.
  providerDown,

  /// The request never reached the server (timeout / no connection).
  network,

  /// Anything else, including an error frame with no usable reason.
  unknown,
}

/// AppException.code for each [AiChatErrorKind].
String aiChatErrorCode(AiChatErrorKind kind) => switch (kind) {
      AiChatErrorKind.dailyLimit => 'ai_daily_limit',
      AiChatErrorKind.rateLimit => 'ai_rate_limit',
      AiChatErrorKind.tokenQuotaDaily => 'ai_token_quota_daily',
      AiChatErrorKind.tokenQuotaMonthly => 'ai_token_quota_monthly',
      AiChatErrorKind.tokenQuotaRequest => 'ai_token_quota_request',
      AiChatErrorKind.providerDown => 'ai_provider_down',
      AiChatErrorKind.network => 'ai_network',
      AiChatErrorKind.unknown => 'ai_error',
    };

/// Classifies a failure from the backend's HTTP status and message.
/// The status decides first (429 is always a cap/limit, 5xx is always
/// the provider side); the message only refines which 429 it is.
/// With neither, the kind is [AiChatErrorKind.unknown] — never a guess.
AiChatErrorKind classifyAiChatError({
  int? status,
  String? message,
  bool network = false,
}) {
  if (network) return AiChatErrorKind.network;
  final String lower = (message ?? '').toLowerCase();
  // Quota first, monthly before daily: "Monthly token quota exceeded
  // for plan …" and "Daily token quota exceeded … (50000 used, limit
  // 50000)" both contain 'quota', and the daily one also contains
  // 'daily' AND 'limit' — checking the daily request cap first would
  // misread the daily quota as the request cap and the monthly quota
  // as nothing distinct at all.
  if (lower.contains('monthly')) return AiChatErrorKind.tokenQuotaMonthly;
  if (lower.contains('per-request')) return AiChatErrorKind.tokenQuotaRequest;
  if (lower.contains('quota') || lower.contains('token')) {
    return AiChatErrorKind.tokenQuotaDaily;
  }
  if (lower.contains('daily') && lower.contains('limit')) {
    return AiChatErrorKind.dailyLimit;
  }
  if (lower.contains('rate limit')) return AiChatErrorKind.rateLimit;
  if (lower.contains('all free-tier ai providers failed')) {
    return AiChatErrorKind.providerDown;
  }
  if (status == 429) {
    // A bare 429 is a rate/cap rejection even without keywords.
    return AiChatErrorKind.rateLimit;
  }
  if (status == 500 || status == 502 || status == 503) {
    return AiChatErrorKind.providerDown;
  }
  return AiChatErrorKind.unknown;
}

abstract class AiRepository {
  Future<List<AiModel>> listModels();
  Future<List<AiAgent>> listAgents();
  Future<AiAgent> getAgent(String agentId);
  Future<AiAgent> createAgent(AiAgent agent);
  Future<AiAgent> updateAgent(AiAgent agent);
  Future<void> deleteAgent(String agentId);

  /// Streams assistant reply chunks for a chat turn.
  ///
  /// Each emitted chunk is one incremental piece of the assistant's
  /// content. The final chunk is followed by stream close. A chunk
  /// also carries the serving model id ([AiChatChunk.model]) when the
  /// backend reported it in its SSE frame — after a failover that id
  /// differs from the requested [modelId], and the UI shows it under
  /// the reply instead of pretending the requested model answered.
  Stream<AiChatChunk> sendChatMessage({
    required String modelId,
    required List<AiChatMessage> history,
    String? agentId,
  });

  Future<AiUsage> getUsage();

  /// Generates one image from a text prompt (`POST /ai/image/generate`).
  ///
  /// Returns the B2 media reference + presigned preview URL. Throws
  /// [AppException] with the server's honest message on failure
  /// (quota hit, provider down, bad prompt) — never a fake image.
  Future<GeneratedImage> generateImage({
    required String prompt,
    required AiImageSize size,
  });
}

class AiRepositoryImpl implements AiRepository {
  AiRepositoryImpl(this._dio);

  final Dio _dio;

  @override
  Future<List<AiModel>> listModels() async {
    // Backend returns an envelope: {"models": [...]}.
    final response = await _dio.get<Map<String, dynamic>>('/ai/models');
    final data =
        (response.data?['models'] as List<dynamic>?) ?? const <dynamic>[];
    return data
        .map((e) => AiModel.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  @override
  Future<List<AiAgent>> listAgents() async {
    // TODO(backend): confirm GET /ai/agents with the AI Gateway spec.
    final response = await _dio.get<List<dynamic>>('/ai/agents');
    final data = response.data ?? const <dynamic>[];
    return data
        .map((e) => AiAgent.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  @override
  Future<AiAgent> getAgent(String agentId) async {
    // TODO(backend): confirm GET /ai/agents/:id with the AI Gateway spec.
    final response = await _dio.get<Map<String, dynamic>>('/ai/agents/$agentId');
    return AiAgent.fromJson(response.data ?? <String, dynamic>{});
  }

  @override
  Future<AiAgent> createAgent(AiAgent agent) async {
    // TODO(backend): confirm POST /ai/agents with the AI Gateway spec.
    final response =
        await _dio.post<Map<String, dynamic>>('/ai/agents', data: agent.toJson());
    return AiAgent.fromJson(response.data ?? <String, dynamic>{});
  }

  @override
  Future<AiAgent> updateAgent(AiAgent agent) async {
    // TODO(backend): confirm PATCH /ai/agents/:id with the AI Gateway spec.
    final response = await _dio.patch<Map<String, dynamic>>(
      '/ai/agents/${agent.id}',
      data: agent.toJson(),
    );
    return AiAgent.fromJson(response.data ?? <String, dynamic>{});
  }

  @override
  Future<void> deleteAgent(String agentId) async {
    // TODO(backend): confirm DELETE /ai/agents/:id with the AI Gateway spec.
    await _dio.delete<void>('/ai/agents/$agentId');
  }

  @override
  Stream<AiChatChunk> sendChatMessage({
    required String modelId,
    required List<AiChatMessage> history,
    String? agentId,
  }) async* {
    // Free-tier SSE stream: POST /ai/stream/free. The backend writes
    // `data: {"delta": "...", "done": false}` frames and ends with
    // `data: [DONE]`; errors arrive as `event: error` frames carrying
    // `{"message": "...", "status": <http status>}` — the real reason
    // (daily cap, rate limit, token quota, provider down). Only the
    // role/content pairs are sent — the backend gateway maps them to the
    // provider format. agentId is not part of the gateway contract and is
    // intentionally not sent.
    //
    // Failures are classified (see classifyAiChatError) and thrown as a
    // coded AppException — never a raw DioException, never the generic
    // 'ai_error' when the server named the reason.
    // Only sound, complete turns go on the wire (see
    // sanitizeAiChatHistory): a failed or text-less assistant turn
    // left behind by an earlier failure must never be re-sent as
    // {"role": "assistant", "content": ""} — the provider already
    // sanitizes, but the repository is the last gate before the
    // server, so no caller can send a poisoned history.
    final List<AiChatMessage> sanitized = sanitizeAiChatHistory(history);
    try {
      final response = await _dio.post<ResponseBody>(
        '/ai/stream/free',
        data: <String, dynamic>{
          'model': modelId,
          'messages': sanitized
              .map((m) => <String, dynamic>{
                    'role': m.role.name,
                    'content': m.content,
                  })
              .toList(),
          'arabicHeavy': true,
        },
        options: Options(responseType: ResponseType.stream),
      );

      final stream = response.data?.stream;
      // No body at all is not an empty reply — the stream never
      // started, so this is a network failure, not a provider one.
      if (stream == null) {
        throw const AppException(
          'The AI stream ended before any reply arrived. Check your connection and try again.',
          code: 'ai_network',
        );
      }

      // Dio's ResponseBody stream yields List<int> chunks; SSE frames are
      // separated by blank lines and may split across chunks, so buffer
      // until each frame is complete before parsing it.
      //
      // Decode with a streaming Utf8Decoder (NOT String.fromCharCodes):
      // Arabic is multi-byte UTF-8, and fromCharCodes maps each byte to
      // its own Latin-1 character, so streamed Arabic replies rendered
      // as garbled symbols. Utf8Decoder also repairs characters split
      // across chunk boundaries.
      //
      // A clean end is `data: [DONE]` or a frame with `"done": true`.
      // If the stream just stops — server or network cut, before the
      // first chunk or mid-reply — that is an INTERRUPTED stream, not
      // an empty reply: without this check it used to surface as the
      // generic bubble (or as a silently truncated reply).
      var sawCleanEnd = false;
      var buffer = '';
      await for (final chunk in stream.cast<List<int>>().transform(utf8.decoder)) {
        buffer += chunk;
        while (true) {
          final end = buffer.indexOf('\n\n');
          if (end == -1) break;
          final frame = buffer.substring(0, end);
          buffer = buffer.substring(end + 2);
          var isError = false;
          for (final line in frame.split('\n')) {
            final trimmed = line.trim();
            if (trimmed.startsWith('event:')) {
              isError = trimmed.substring(6).trim() == 'error';
            } else if (trimmed.startsWith('data:')) {
              final data = trimmed.substring(5).trim();
              if (data == '[DONE]') {
                sawCleanEnd = true;
                return;
              }
              Map<String, dynamic>? json;
              try {
                json = jsonDecode(data) as Map<String, dynamic>;
              } catch (_) {
                json = null;
              }
              if (json == null) {
                // An error frame that is not JSON still carries its
                // reason as plain text — never swallow it into an
                // empty reply. A malformed data frame is ignored;
                // the stream ends with [DONE].
                if (isError) {
                  final kind = classifyAiChatError(message: data);
                  throw AppException(
                    data.isEmpty ? 'AI request failed.' : data,
                    code: aiChatErrorCode(kind),
                  );
                }
                continue;
              }
              if (isError) {
                final kind = classifyAiChatError(
                  status: json['status'] as int?,
                  message: json['message'] as String?,
                );
                throw AppException(
                  json['message'] as String? ?? 'AI request failed.',
                  code: aiChatErrorCode(kind),
                );
              }
              // The model that actually served this turn (fix round 2,
              // item 8c): the backend reports it in a `model` field on
              // its frames — usually the final `done` frame, sometimes
              // an early one. A frame can carry a model with no delta
              // (the closing frame): yield it as an empty-text chunk
              // so the provider still learns who answered.
              final String? servingModel = json['model'] as String?;
              if (json['done'] == true) {
                if (servingModel != null && servingModel.isNotEmpty) {
                  yield AiChatChunk(text: '', model: servingModel);
                }
                sawCleanEnd = true;
                return;
              }
              final delta = json['delta'] as String?;
              if ((delta != null && delta.isNotEmpty) ||
                  (servingModel != null && servingModel.isNotEmpty)) {
                yield AiChatChunk(text: delta ?? '', model: servingModel);
              }
            }
          }
        }
      }
      if (!sawCleanEnd) {
        throw const AppException(
          'The AI stream was interrupted before the reply finished. Check your connection and try again.',
          code: 'ai_network',
        );
      }
    } on DioException catch (e) {
      throw _dioErrorToAppException(e);
    }
  }

  /// Converts a failed POST (or a mid-stream transport failure) to a
  /// coded AppException. Timeouts and connection failures are the
  /// user's network; an HTTP error is classified by status + the
  /// server's message, exactly like an SSE error frame.
  AppException _dioErrorToAppException(DioException e) {
    switch (e.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
      case DioExceptionType.connectionError:
        return const AppException(
          'Could not reach the AI service. Check your connection and try again.',
          code: 'ai_network',
        );
      default:
        final int? status = e.response?.statusCode;
        final String? serverMessage = _serverMessage(e);
        final kind = classifyAiChatError(status: status, message: serverMessage);
        return AppException(
          serverMessage ?? 'AI request failed.',
          code: aiChatErrorCode(kind),
        );
    }
  }

  @override
  Future<AiUsage> getUsage() async {
    // TODO(backend): confirm GET /ai/usage with the AI Gateway spec.
    final response = await _dio.get<Map<String, dynamic>>('/ai/usage');
    return AiUsage.fromJson(response.data ?? <String, dynamic>{});
  }

  @override
  Future<GeneratedImage> generateImage({
    required String prompt,
    required AiImageSize size,
  }) async {
    // POST /ai/image/generate {prompt, size} -> {mediaId, mediaUrl}.
    // The server validates, quota-checks (10/day/user), fetches from
    // Pollinations and stores the bytes in B2; the app never talks to
    // the provider directly. Errors carry the server's message
    // (quota / provider down / bad prompt) so the UI can show it
    // honestly instead of a fake image.
    try {
      final response = await _dio.post<Map<String, dynamic>>(
        '/ai/image/generate',
        data: <String, dynamic>{
          'prompt': prompt,
          'size': size.apiValue,
        },
        options: Options(
          // Generation takes tens of seconds (model inference) and
          // the server allows 60 s — Dio's default connect timeout
          // would cut it off first.
          sendTimeout: const Duration(seconds: 70),
          receiveTimeout: const Duration(seconds: 70),
        ),
      );
      return GeneratedImage.fromJson(response.data ?? <String, dynamic>{})
          .copyWithPrompt(prompt);
    } on DioException catch (e) {
      final String message = _serverMessage(e) ?? 'Image generation failed.';
      throw AppException(message, code: 'ai_image_error');
    }
  }

  /// The `message` string from a failed backend response, if any.
  static String? _serverMessage(DioException e) {
    final data = e.response?.data;
    if (data is Map<String, dynamic>) {
      final message = data['message'];
      if (message is String && message.isNotEmpty) return message;
      final first = (data['errors'] as List?)?.firstOrNull;
      if (first is String && first.isNotEmpty) return first;
    }
    return null;
  }
}
