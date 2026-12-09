import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'models/message.dart';

/// Private @AI Q&A, persisted LOCALLY on the asker's device (fix round
/// 2, item 4): the question + answer bubbles of a private group @AI ask
/// (`POST /conversations/:id/ask-ai`) live only in chat-screen state
/// (`_privateAiQa`) and vanished when the screen was left. The server
/// persists nothing for them — by design, so nobody else in the group
/// can ever see them — so this store keeps them in SharedPreferences
/// as JSON, keyed per conversation.
///
/// One entry per conversation (`private_ai_qa:<conversationId>`); the
/// value is the list of Q&A messages ([Message.toJson]) in display
/// order. History is capped at the last 50 Q&A pairs (100 messages)
/// so the stored value stays bounded. A corrupt value loads as empty
/// rather than crashing the chat.
///
/// `localOnly` is deliberately NOT serialised by [Message.toJson] (a
/// local-only message must never be sent to the server), so [load]
/// re-applies it: everything in this store is local-only by
/// definition. `isAiReply` and `citations` DO round-trip through the
/// message JSON, so a reloaded answer renders exactly like a fresh
/// one. Nothing here ever leaves the device.
class PrivateAiQaStore {
  const PrivateAiQaStore();

  /// Maximum Q&A pairs kept per conversation (a pair is one question
  /// + one answer message).
  static const int maxPairs = 50;

  /// Maximum stored messages per conversation (2 per pair).
  static const int maxMessages = maxPairs * 2;

  /// Storage key for a conversation's private Q&A.
  static String keyForConversation(String conversationId) =>
      'private_ai_qa:$conversationId';

  /// The saved Q&A messages for [conversationId], oldest first, or
  /// empty when nothing was saved yet (or the stored value is corrupt).
  Future<List<Message>> load(String conversationId) async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final String? raw = prefs.getString(keyForConversation(conversationId));
    if (raw == null || raw.isEmpty) return <Message>[];
    try {
      final Object? decoded = jsonDecode(raw);
      if (decoded is! List<dynamic>) return <Message>[];
      return decoded
          .whereType<Map<String, dynamic>>()
          .map((Map<String, dynamic> json) {
            try {
              // Every entry in this store is local-only by definition;
              // re-apply the flag that toJson deliberately drops.
              return Message.fromJson(json).copyWith(localOnly: true);
            } catch (_) {
              return null;
            }
          })
          .whereType<Message>()
          .toList();
    } catch (_) {
      return <Message>[];
    }
  }

  /// Saves [messages] for [conversationId], keeping only the last
  /// [maxMessages] entries (the last 50 Q&A pairs). Saving an empty
  /// list removes the key.
  Future<void> save(String conversationId, List<Message> messages) async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final String key = keyForConversation(conversationId);
    if (messages.isEmpty) {
      await prefs.remove(key);
      return;
    }
    final List<Message> capped = messages.length <= maxMessages
        ? messages
        : messages.sublist(messages.length - maxMessages);
    await prefs.setString(
      key,
      jsonEncode(capped.map((Message m) => m.toJson()).toList()),
    );
  }

  /// Deletes the saved Q&A for [conversationId].
  Future<void> clear(String conversationId) async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.remove(keyForConversation(conversationId));
  }
}
