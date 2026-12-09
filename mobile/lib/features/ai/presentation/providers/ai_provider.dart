// BlablaX — AI Riverpod providers (flutter_riverpod 2.5.1).
//
// NOTE: The Dio instance / repository wiring lives in core/ (owned by
// another agent). This file assumes a `dioProvider` / `aiRepositoryProvider`
// exists there; if it does not yet, wire it there — do not duplicate it
// here. The placeholder below is deliberately minimal and must be replaced
// with the real core-provided repository.

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:blablax/core/errors/app_exceptions.dart';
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

/// The AppException.code the repository attaches to a failed AI chat
/// turn (see [AiChatErrorKind]) back to the kind. Unknown codes —
/// including the old generic 'ai_error' — are [AiChatErrorKind.unknown].
AiChatErrorKind aiChatErrorKindForCode(String? code) => switch (code) {
      'ai_daily_limit' => AiChatErrorKind.dailyLimit,
      'ai_rate_limit' => AiChatErrorKind.rateLimit,
      'ai_token_quota_daily' => AiChatErrorKind.tokenQuotaDaily,
      'ai_token_quota_monthly' => AiChatErrorKind.tokenQuotaMonthly,
      'ai_token_quota_request' => AiChatErrorKind.tokenQuotaRequest,
      'ai_provider_down' => AiChatErrorKind.providerDown,
      'ai_network' => AiChatErrorKind.network,
      _ => AiChatErrorKind.unknown,
    };

/// The error text for a failed AI bubble (live report 2026-12-09
/// 09:36: the generic bubble hid the real reason). The reason is the
/// server's own SSE `event: error`, translated — never the raw English
/// server message, which names quotas and endpoints the user cannot act
/// on. [isArabic] follows the device locale, like the rest of the
/// screen.
String aiChatErrorText(AiChatErrorKind kind, {required bool isArabic}) {
  return switch (kind) {
    AiChatErrorKind.dailyLimit => isArabic
        ? 'وصلت إلى الحد اليومي للرسائل المجانية (50 رسالة). يُعاد ضبط الحد عند منتصف الليل بتوقيت UTC — جرّب مجدداً غداً.'
        : 'Daily free-message limit reached (50 messages). It resets at midnight UTC — try again tomorrow.',
    AiChatErrorKind.rateLimit => isArabic
        ? 'طلبات كثيرة في وقت قصير — انتظر قليلاً ثم جرّب مجدداً.'
        : 'Too many requests — wait a moment, then try again.',
    AiChatErrorKind.tokenQuotaDaily => isArabic
        ? 'وصلت إلى حصة التوكنات اليومية (50 ألف توكن يومياً) — جرّب مجدداً بعد منتصف الليل بتوقيت UTC.'
        : 'Daily token quota reached (50,000 tokens/day) — try again after midnight UTC.',
    // Monthly is a DIFFERENT reason from daily (escalation 2026-12-09:
    // all models fail for one account while probe accounts work —
    // the 500K/month free-plan quota is a prime suspect). It must
    // never read as the daily limit: the fix is waiting for next
    // month, not for tomorrow.
    AiChatErrorKind.tokenQuotaMonthly => isArabic
        ? 'وصلت إلى الحد الشهري للتوكنات (500 ألف توكن شهرياً للخطة المجانية) — تُعاد الحصة بداية الشهر القادم.'
        : 'Monthly token quota reached (500,000 tokens/month on the free plan) — it resets at the start of next month.',
    AiChatErrorKind.tokenQuotaRequest => isArabic
        ? 'الرسالة طويلة جداً — تجاوزت حد التوكنات للرسالة الواحدة (4096). جرّب رسالة أقصر أو ابدأ محادثة جديدة.'
        : 'Message too long — it exceeds the per-message token limit (4096). Try a shorter message or a new chat.',
    AiChatErrorKind.providerDown => isArabic
        ? 'مزود الذكاء الاصطناعي غير متاح حالياً — جرّب مجدداً بعد قليل.'
        : 'The AI provider is unavailable right now — try again in a little while.',
    AiChatErrorKind.network => isArabic
        ? 'مشكلة في الاتصال — تحقق من الشبكة وحاول مجدداً.'
        : 'Connection problem — check your network and try again.',
    AiChatErrorKind.unknown => isArabic
        ? 'تعذّر تحميل رد الذكاء الاصطناعي — تحقق من الاتصال وحاول مجدداً.'
        : 'Something went wrong. The AI reply could not be loaded — please try again.',
  };
}
///
/// GET /ai/models lists `gemini-2.5-flash` first, but Gemini generation
/// is dead (402, prepay, $0 credit) and the OpenRouter fallback key is
/// dead too — so defaulting to `models.first` silently sent every new
/// chat to a model that never replies. Prefer the verified-working
/// Qwen model when the backend lists it; otherwise fall back to
/// whatever the backend lists first. Never a hardcoded id that is not
/// in the list, and never a null crash on an empty list.
///
/// Fix round 2, item 8b: disabled models (`enabled: false` — the dead
/// Gemini models) are never the default either: they are skipped
/// entirely, so a list where only the dead models are enabled-first
/// still defaults to a live one. Null when no enabled model exists.
String? defaultModelId(List<AiModel> models) {
  final List<AiModel> enabled =
      models.where((AiModel m) => m.enabled).toList();
  if (enabled.isEmpty) return null;
  for (final AiModel model in enabled) {
    if (model.id == 'qwen/qwen3.8-27b') return model.id;
  }
  return enabled.first.id;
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

  /// Why each failed assistant message failed, by message id (live
  /// report 2026-12-09 09:36: the reason used to die in the catch
  /// below). The reason is NOT part of AiChatMessage — it is
  /// per-attempt metadata, not conversation content — so it lives
  /// here, in memory only: a failed bubble reloaded from disk after
  /// a restart falls back to the generic text. Entries are pruned
  /// whenever their message leaves the conversation.
  final Map<String, AiChatErrorKind> _errorKinds = <String, AiChatErrorKind>{};

  /// The failure reason for a failed assistant message, if known.
  AiChatErrorKind? errorKindFor(String messageId) => _errorKinds[messageId];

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
    // It must also NOT include any earlier failed or text-less turn:
    // a failed turn leaves its placeholder (empty, or partial text
    // when the stream died mid-reply) in the conversation, and the
    // next send used to re-send it verbatim — four failures in a row
    // in one chat, fixed only by a new chat (live report 2026-12-09).
    // sanitizeAiChatHistory keeps only sound, complete turns.
    final requestHistory =
        sanitizeAiChatHistory(<AiChatMessage>[...state, userMessage]);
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
      // The model that actually served this turn, as reported by the
      // backend in its SSE frames (fix round 2, item 8c): after a
      // failover this differs from the requested [modelId], and the
      // screen shows it under the reply. Stays null when the backend
      // never reports one — the label is then hidden, never guessed.
      String? servingModelId;
      await for (final chunk in stream) {
        if (chunk.model != null && chunk.model!.isNotEmpty) {
          servingModelId = chunk.model;
        }
        if (chunk.text.isEmpty) continue;
        buffer.write(chunk.text);
        _updateMessage(
          assistantId,
          (m) => m.copyWith(content: buffer.toString()),
        );
      }
      // A stream that ends without any content is a failure, not a
      // reply: never leave an empty AI bubble on screen.
      final hasContent = buffer.toString().trim().isNotEmpty;
      if (!hasContent) _errorKinds[assistantId] = AiChatErrorKind.unknown;
      _updateMessage(
        assistantId,
        (m) => m.copyWith(
          isStreaming: false,
          hasError: !hasContent,
          servingModelId: servingModelId,
        ),
      );
      // The turn is complete: persist now, not on the debounce — a
      // kill right after the reply must not lose it.
      await saveHistoryNow();
    } catch (e) {
      // Never insert a fake reply. Mark the placeholder failed so the UI
      // can show an error state and offer retry — and keep the reason
      // the repository classified, so the bubble shows WHY it failed
      // instead of the generic text.
      _errorKinds[assistantId] = e is AppException
          ? aiChatErrorKindForCode(e.code)
          : AiChatErrorKind.unknown;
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
    _pruneErrorKinds();
    await sendMessage(content: content, modelId: modelId, agentId: agentId);
  }

  /// Drops failure reasons whose message left the conversation (edit /
  /// delete / new chat). A stale reason must never surface on a
  /// different message that reuses nothing but an id.
  void _pruneErrorKinds() {
    _errorKinds.removeWhere((id, _) => state.every((m) => m.id != id));
  }

  /// Deletes one message from the conversation — user message or AI
  /// reply alike (round 4, item 38b) — and from the persisted history
  /// with it, so a deleted message never comes back after a restart.
  /// Only that message is removed; a reply to it keeps its own quote.
  Future<void> deleteMessage(String messageId) async {
    if (state.every((m) => m.id != messageId)) return;
    state = state.where((m) => m.id != messageId).toList();
    _pruneErrorKinds();
    await saveHistoryNow();
  }

  void newChat() {
    _persistTimer?.cancel();
    _errorKinds.clear();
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
