// BlablaX — AI Riverpod providers (flutter_riverpod 2.5.1).
//
// NOTE: The Dio instance / repository wiring lives in core/ (owned by
// another agent). This file assumes a `dioProvider` / `aiRepositoryProvider`
// exists there; if it does not yet, wire it there — do not duplicate it
// here. The placeholder below is deliberately minimal and must be replaced
// with the real core-provided repository.

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/models/ai_models.dart';
import '../../data/repositories/ai_repository.dart';
import 'package:blablax/core/network/live_dio.dart';
import 'package:blablax/core/storage/ai_chat_history_store.dart';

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

/// The model id a new AI chat defaults to when the user has not picked
/// one yet ([selectedModelIdProvider] is still null).
///
/// GET /ai/models lists `gemini-2.5-flash` first, but Gemini generation
/// is dead (402, prepay, $0 credit) and the OpenRouter fallback key is
/// dead too — so defaulting to `models.first` silently sent every new
/// chat to a model that never replies. Prefer the verified-working
/// Qwen model when the backend lists it; otherwise fall back to
/// whatever the backend lists first. Never a hardcoded id that is not
/// in the list, and never a null crash on an empty list.
String? defaultModelId(List<AiModel> models) {
  if (models.isEmpty) return null;
  for (final AiModel model in models) {
    if (model.id == 'qwen/qwen3.8-27b') return model.id;
  }
  return models.first.id;
}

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
///
/// The conversation is also persisted locally ([AiChatHistoryStore],
/// round 4 item 36) so leaving the app — or restarting it — no longer
/// deletes the dialogue: the screen restores it on open. Persistence is
/// local only; nothing extra is sent to the server.
class AiChatNotifier extends StateNotifier<List<AiChatMessage>> {
  AiChatNotifier(
    this._repository, {
    AiChatHistoryStore historyStore = const AiChatHistoryStore(),
  })  : _historyStore = historyStore,
        super(const <AiChatMessage>[]);

  final AiRepository _repository;
  final AiChatHistoryStore _historyStore;

  int _messageCounter = 0;

  /// Whether the saved history has been restored once. Guards against
  /// a late restore overwriting a conversation that is already in
  /// memory (e.g. seeded by a test, or built while the load was in
  /// flight).
  bool _historyRestored = false;

  /// Debounce for history saves: streaming updates the placeholder on
  /// every chunk, and writing to disk on every chunk is wasteful.
  Timer? _persistTimer;

  String _nextId() => 'local-${DateTime.now().millisecondsSinceEpoch}-${_messageCounter++}';

  /// Short single-line quote of [text] for a reply (round 4, item 38).
  static String excerptOf(String text, {int maxLength = 120}) {
    final String singleLine = text.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (singleLine.length <= maxLength) return singleLine;
    return '${singleLine.substring(0, maxLength)}…';
  }

  /// Loads the saved conversation into [state] — once, and only when
  /// the in-memory conversation is still empty, so a conversation
  /// built while the load was in flight is never wiped by it. Called
  /// by the AI chat screen on open. A missing or corrupt save restores
  /// an empty conversation (the store fails soft).
  Future<void> restoreHistory() async {
    if (_historyRestored) return;
    _historyRestored = true;
    final List<AiChatMessage> saved = await _historyStore.load();
    if (state.isNotEmpty || saved.isEmpty) return;
    state = saved;
  }

  /// Writes the current conversation to local storage now. Called by
  /// the screen on dispose so a fast exit still keeps the dialogue.
  Future<void> saveHistoryNow() async {
    _persistTimer?.cancel();
    await _historyStore.save(state);
  }

  void _persistDebounced() {
    _persistTimer?.cancel();
    _persistTimer = Timer(const Duration(milliseconds: 500), () {
      unawaited(_historyStore.save(state));
    });
  }

  Future<void> sendMessage({
    required String content,
    required String modelId,
    String? agentId,
    AiChatMessage? replyTo,
  }) async {
    final trimmed = content.trim();
    if (trimmed.isEmpty) return;

    final userMessage = AiChatMessage(
      id: _nextId(),
      role: AiMessageRole.user,
      content: trimmed,
      modelId: modelId,
      createdAt: DateTime.now(),
      replyToId: replyTo?.id,
      replyToExcerpt:
          replyTo == null ? null : excerptOf(replyTo.content),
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
    _persistDebounced();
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
      // The turn is complete: persist now, not on the debounce — a
      // kill right after the reply must not lose it.
      await saveHistoryNow();
    } catch (_) {
      // Never insert a fake reply. Mark the placeholder failed so the UI
      // can show an error state and offer retry.
      _updateMessage(
        assistantId,
        (m) => m.copyWith(isStreaming: false, hasError: true),
      );
      await saveHistoryNow();
    }
  }

  /// Edits the user's own prompt and resends it (round 4, item 38 —
  /// Edit). The conversation is truncated to just before the edited
  /// message first, so the old prompt and its reply are replaced by
  /// the new exchange instead of piling up behind it. A no-op when
  /// the message is not the user's own.
  Future<void> editAndResend({
    required String messageId,
    required String content,
    required String modelId,
    String? agentId,
  }) async {
    final int index = state.indexWhere((m) => m.id == messageId);
    if (index < 0 || state[index].role != AiMessageRole.user) return;
    if (content.trim().isEmpty) return;
    state = state.sublist(0, index);
    await sendMessage(content: content, modelId: modelId, agentId: agentId);
  }

  /// Deletes one message from the conversation — user message or AI
  /// reply alike (round 4, item 38b) — and from the persisted history
  /// with it, so a deleted message never comes back after a restart.
  /// Only that message is removed; a reply to it keeps its own quote.
  Future<void> deleteMessage(String messageId) async {
    if (state.every((m) => m.id != messageId)) return;
    state = state.where((m) => m.id != messageId).toList();
    await saveHistoryNow();
  }

  void newChat() {
    _persistTimer?.cancel();
    state = const <AiChatMessage>[];
    // "New chat" also wipes the saved history: without this the old
    // dialogue would be restored on the next launch.
    unawaited(_historyStore.clear());
  }

  void _updateMessage(
    String id,
    AiChatMessage Function(AiChatMessage message) update,
  ) {
    state = state.map((m) => m.id == id ? update(m) : m).toList();
    _persistDebounced();
  }

  @override
  void dispose() {
    _persistTimer?.cancel();
    super.dispose();
  }
}

final aiChatProvider =
    StateNotifierProvider<AiChatNotifier, List<AiChatMessage>>((ref) {
  final repository = ref.watch(aiRepositoryProvider);
  return AiChatNotifier(repository);
});
