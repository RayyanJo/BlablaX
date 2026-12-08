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

abstract class AiRepository {
  Future<List<AiModel>> listModels();
  Future<List<AiAgent>> listAgents();
  Future<AiAgent> getAgent(String agentId);
  Future<AiAgent> createAgent(AiAgent agent);
  Future<AiAgent> updateAgent(AiAgent agent);
  Future<void> deleteAgent(String agentId);

  /// Streams assistant reply chunks for a chat turn.
  ///
  /// Each emitted string is one incremental chunk of the assistant's
  /// content. The final chunk is followed by stream close.
  Stream<String> sendChatMessage({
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
  Stream<String> sendChatMessage({
    required String modelId,
    required List<AiChatMessage> history,
    String? agentId,
  }) async* {
    // Free-tier SSE stream: POST /ai/stream/free. The backend writes
    // `data: {"delta": "...", "done": false}` frames and ends with
    // `data: [DONE]`; errors arrive as `event: error` frames. Only the
    // role/content pairs are sent — the backend gateway maps them to the
    // provider format. agentId is not part of the gateway contract and is
    // intentionally not sent.
    final response = await _dio.post<ResponseBody>(
      '/ai/stream/free',
      data: <String, dynamic>{
        'model': modelId,
        'messages': history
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
    if (stream == null) return;

    // Dio's ResponseBody stream yields List<int> chunks; SSE frames are
    // separated by blank lines and may split across chunks, so buffer
    // until each frame is complete before parsing it.
    //
    // Decode with a streaming Utf8Decoder (NOT String.fromCharCodes):
    // Arabic is multi-byte UTF-8, and fromCharCodes maps each byte to
    // its own Latin-1 character, so streamed Arabic replies rendered
    // as garbled symbols. Utf8Decoder also repairs characters split
    // across chunk boundaries.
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
            if (data == '[DONE]') return;
            try {
              final json = jsonDecode(data) as Map<String, dynamic>;
              if (isError) {
                throw AppException(
                  json['message'] as String? ?? 'AI request failed.',
                  code: 'ai_error',
                );
              }
              if (json['done'] == true) return;
              final delta = json['delta'] as String?;
              if (delta != null && delta.isNotEmpty) yield delta;
            } catch (e) {
              if (e is AppException) rethrow;
              // Ignore malformed frames; the stream ends with [DONE].
            }
          }
        }
      }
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
