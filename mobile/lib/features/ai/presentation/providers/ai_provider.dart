// BlablaX — AI Riverpod providers (flutter_riverpod 2.5.1).
//
// NOTE: The Dio instance / repository wiring lives in core/ (owned by
// another agent). This file assumes a `dioProvider` / `aiRepositoryProvider`
// exists there; if it does not yet, wire it there — do not duplicate it
// here. The placeholder below is deliberately minimal and must be replaced
// with the real core-provided repository.

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/models/ai_models.dart';
import '../../data/repositories/ai_repository.dart';
import 'package:blablax/core/network/live_dio.dart';

// Wired to the live backend through the shared live Dio (base URL from
// --dart-define BLABLAX_API_URL, stored access token attached). The
// repository talks to the backend AI Gateway; no provider keys in the app.
final aiRepositoryProvider = Provider<AiRepository>((ref) {
  return AiRepositoryImpl(buildLiveDio());
});

final modelsProvider = FutureProvider<List<AiModel>>((ref) async {
  final repository = ref.watch(aiRepositoryProvider);
  return repository.listModels();
});

final agentsProvider = FutureProvider<List<AiAgent>>((ref) async {
  final repository = ref.watch(aiRepositoryProvider);
  return repository.listAgents();
});

final selectedModelIdProvider = StateProvider<String?>((ref) => null);

final usageProvider = FutureProvider<AiUsage>((ref) async {
  final repository = ref.watch(aiRepositoryProvider);
  return repository.getUsage();
});

/// Holds the current AI chat conversation.
///
/// Sends a user message, appends an assistant placeholder with
/// [AiChatMessage.isStreaming] true, then consumes the repository stream
/// and updates the placeholder incrementally. On error the placeholder is
/// marked failed ([AiChatMessage.hasError]) — no canned/fake reply is ever
/// inserted.
class AiChatNotifier extends StateNotifier<List<AiChatMessage>> {
  AiChatNotifier(this._repository) : super(const <AiChatMessage>[]);

  final AiRepository _repository;

  int _messageCounter = 0;

  String _nextId() => 'local-${DateTime.now().millisecondsSinceEpoch}-${_messageCounter++}';

  Future<void> sendMessage({
    required String content,
    required String modelId,
    String? agentId,
  }) async {
    final trimmed = content.trim();
    if (trimmed.isEmpty) return;

    final userMessage = AiChatMessage(
      id: _nextId(),
      role: AiMessageRole.user,
      content: trimmed,
      modelId: modelId,
      createdAt: DateTime.now(),
    );
    final assistantMessage = AiChatMessage(
      id: _nextId(),
      role: AiMessageRole.assistant,
      content: '',
      modelId: modelId,
      createdAt: DateTime.now(),
      isStreaming: true,
    );

    // The history sent to the backend must NOT include the empty
    // assistant placeholder appended below: a trailing empty assistant
    // turn confuses providers and used to yield empty replies.
    final requestHistory = [...state, userMessage];
    state = [...state, userMessage, assistantMessage];
    final assistantId = assistantMessage.id;

    try {
      final stream = _repository.sendChatMessage(
        modelId: modelId,
        history: requestHistory,
        agentId: agentId,
      );
      final buffer = StringBuffer();
      await for (final chunk in stream) {
        buffer.write(chunk);
        _updateMessage(
          assistantId,
          (m) => m.copyWith(content: buffer.toString()),
        );
      }
      // A stream that ends without any content is a failure, not a
      // reply: never leave an empty AI bubble on screen.
      final hasContent = buffer.toString().trim().isNotEmpty;
      _updateMessage(
        assistantId,
        (m) => m.copyWith(isStreaming: false, hasError: !hasContent),
      );
    } catch (_) {
      // Never insert a fake reply. Mark the placeholder failed so the UI
      // can show an error state and offer retry.
      _updateMessage(
        assistantId,
        (m) => m.copyWith(isStreaming: false, hasError: true),
      );
    }
  }

  void newChat() {
    state = const <AiChatMessage>[];
  }

  void _updateMessage(
    String id,
    AiChatMessage Function(AiChatMessage message) update,
  ) {
    state = state.map((m) => m.id == id ? update(m) : m).toList();
  }
}

final aiChatProvider =
    StateNotifierProvider<AiChatNotifier, List<AiChatMessage>>((ref) {
  final repository = ref.watch(aiRepositoryProvider);
  return AiChatNotifier(repository);
});
