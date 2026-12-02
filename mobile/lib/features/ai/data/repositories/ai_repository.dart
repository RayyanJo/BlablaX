// BlablaX — AI repository.
//
// IMPORTANT: No provider API keys in the app. Credentials stay on the
// backend AI Gateway; the app only calls the backend with the user's
// authenticated session (via Dio, configured elsewhere in core/).
//
// Endpoints below are PLANNED — they must match the backend AI Gateway
// spec when it lands. Do not treat these paths as confirmed.

import 'package:dio/dio.dart';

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
}

class AiRepositoryImpl implements AiRepository {
  AiRepositoryImpl(this._dio);

  final Dio _dio;

  @override
  Future<List<AiModel>> listModels() async {
    // TODO(backend): confirm GET /ai/models with the AI Gateway spec.
    final response = await _dio.get<List<dynamic>>('/ai/models');
    final data = response.data ?? const <dynamic>[];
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
    // TODO(backend): SSE/streaming must match the backend AI Gateway spec.
    // The stream below assumes the backend returns a chunked text/SSE
    // body. Once the final SSE format is known (event names, `data:` lines,
    // done marker, error events), replace this naive line-splitting with a
    // real SSE parser. Do not invent provider-specific parsing here.
    final response = await _dio.post<ResponseBody>(
      '/ai/chat',
      data: <String, dynamic>{
        'modelId': modelId,
        'agentId': agentId,
        'messages': history.map((m) => m.toJson()).toList(),
        'stream': true,
      },
      options: Options(responseType: ResponseType.stream),
    );

    final stream = response.data?.stream;
    if (stream == null) return;

    // Dio's ResponseBody stream yields List<int> chunks.
    await for (final chunk in stream) {
      // TODO(backend): parse SSE frames here once the format is final.
      // For now each raw chunk is yielded as text; the provider must
      // normalise it before display.
      yield String.fromCharCodes(chunk);
    }
  }

  @override
  Future<AiUsage> getUsage() async {
    // TODO(backend): confirm GET /ai/usage with the AI Gateway spec.
    final response = await _dio.get<Map<String, dynamic>>('/ai/usage');
    return AiUsage.fromJson(response.data ?? <String, dynamic>{});
  }
}
