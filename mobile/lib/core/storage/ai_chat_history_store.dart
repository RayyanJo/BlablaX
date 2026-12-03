import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../features/ai/data/models/ai_models.dart';

/// The AI chat conversation, kept in [SharedPreferences] so it survives
/// leaving the app and restarting it (round 4, item 36 — the dialogue
/// used to live only in the Riverpod provider's memory and was gone on
/// the next launch).
///
/// One history for the single AI chat (`ai_chat_history:v1`); there is
/// no per-model/per-session split — the screen is one conversation and
/// the model can be switched mid-chat. The format is versioned JSON so
/// a future shape change can migrate instead of crashing:
///
/// ```json
/// {"version": 1, "messages": [<AiChatMessage JSON>, ...]}
/// ```
///
/// Loading is fail-soft by design: missing, corrupt, wrong-version or
/// partly-unparseable data yields an empty (or partial) history, never
/// a crash. Messages with no text (a streaming placeholder that never
/// produced a reply, or a failed turn) are never stored, and a
/// streaming flag left over from a kill mid-reply is cleared on load,
/// so a restored history never shows an empty bubble or a spinner.
///
/// Local persistence only: nothing here is sent to the server. The
/// history sent to the backend for a turn is the in-memory provider
/// state, as before.
///
/// Thin wrapper over [SharedPreferences] so the provider stays free of
/// key plumbing; tests drive it through
/// `SharedPreferences.setMockInitialValues`.
class AiChatHistoryStore {
  const AiChatHistoryStore();

  static const String storageKey = 'ai_chat_history:v1';

  static const int _currentVersion = 1;

  /// At most this many messages are kept; older turns are dropped so
  /// the stored blob stays bounded on a long conversation.
  static const int maxMessages = 200;

  /// The saved conversation, oldest first — or empty when nothing was
  /// saved yet, or the stored data cannot be read.
  Future<List<AiChatMessage>> load() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final String? raw = prefs.getString(storageKey);
    if (raw == null || raw.isEmpty) return const <AiChatMessage>[];
    try {
      final Object? decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return const <AiChatMessage>[];
      if (decoded['version'] != _currentVersion) {
        return const <AiChatMessage>[];
      }
      final Object? rawMessages = decoded['messages'];
      if (rawMessages is! List<dynamic>) return const <AiChatMessage>[];
      final List<AiChatMessage> messages = <AiChatMessage>[];
      for (final Object? entry in rawMessages) {
        try {
          if (entry is! Map<String, dynamic>) continue;
          final AiChatMessage message = AiChatMessage.fromJson(entry);
          if (message.content.trim().isEmpty) continue;
          // A kill mid-stream must not resurrect a spinner.
          messages.add(
            message.isStreaming
                ? message.copyWith(isStreaming: false)
                : message,
          );
        } catch (_) {
          // One bad entry must not lose the rest of the history.
          continue;
        }
      }
      return messages;
    } catch (_) {
      return const <AiChatMessage>[];
    }
  }

  /// Saves [messages] (oldest first). Text-less messages are dropped
  /// and only the newest [maxMessages] are kept.
  Future<void> save(List<AiChatMessage> messages) async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final List<AiChatMessage> kept = messages
        .where((AiChatMessage m) => m.content.trim().isNotEmpty)
        .toList();
    final List<AiChatMessage> bounded = kept.length > maxMessages
        ? kept.sublist(kept.length - maxMessages)
        : kept;
    if (bounded.isEmpty) {
      await prefs.remove(storageKey);
      return;
    }
    await prefs.setString(
      storageKey,
      jsonEncode(<String, dynamic>{
        'version': _currentVersion,
        'messages': bounded.map((m) => m.toJson()).toList(),
      }),
    );
  }

  /// Deletes the saved conversation (e.g. "New chat").
  Future<void> clear() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.remove(storageKey);
  }
}
