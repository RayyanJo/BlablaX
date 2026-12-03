import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// Locally starred AI-chat messages.
///
/// AI messages are local-only (no server message id), so their stars
/// cannot live on the backend — they are kept here in [SharedPreferences]
/// under `ai_starred:v1` as full copies (id, content, model, role,
/// createdAt), so the Starred hub can list them next to the server's
/// starred messages even after the AI conversation is cleared or the
/// app restarts. Deleting an AI message removes its star too (the
/// caller is responsible for calling [remove]); clearing the AI chat
/// ("New chat") deliberately keeps stars — they are saved items, like
/// WhatsApp starred messages surviving a cleared chat.
///
/// Fail-soft like [AiChatHistoryStore]: corrupt data yields an empty
/// list, never a crash.
class AiStarredStore {
  const AiStarredStore();

  static const String storageKey = 'ai_starred:v1';

  /// At most this many AI stars are kept; oldest are dropped first.
  static const int maxStarred = 200;

  Future<List<AiStarredMessage>> load() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final String? raw = prefs.getString(storageKey);
    if (raw == null || raw.isEmpty) return const <AiStarredMessage>[];
    try {
      final Object? decoded = jsonDecode(raw);
      if (decoded is! List<dynamic>) return const <AiStarredMessage>[];
      final List<AiStarredMessage> items = <AiStarredMessage>[];
      for (final Object? entry in decoded) {
        try {
          if (entry is! Map<String, dynamic>) continue;
          final AiStarredMessage item = AiStarredMessage.fromJson(entry);
          if (item.content.trim().isEmpty) continue;
          items.add(item);
        } catch (_) {
          continue;
        }
      }
      return items;
    } catch (_) {
      return const <AiStarredMessage>[];
    }
  }

  /// Stars [message] (or unstars it when already starred) and returns
  /// whether it is starred afterwards.
  Future<bool> toggle(AiStarredMessage message) async {
    final List<AiStarredMessage> current = await load();
    final bool already =
        current.any((AiStarredMessage m) => m.id == message.id);
    final List<AiStarredMessage> updated;
    if (already) {
      updated =
          current.where((AiStarredMessage m) => m.id != message.id).toList();
    } else {
      updated = <AiStarredMessage>[...current, message];
      if (updated.length > maxStarred) {
        updated.removeRange(0, updated.length - maxStarred);
      }
    }
    await _saveAll(updated);
    return !already;
  }

  /// Whether the AI message with [messageId] is starred.
  Future<bool> isStarred(String messageId) async {
    final List<AiStarredMessage> current = await load();
    return current.any((AiStarredMessage m) => m.id == messageId);
  }

  /// Removes the star for [messageId], if any. No-op when not starred.
  Future<void> remove(String messageId) async {
    final List<AiStarredMessage> current = await load();
    if (current.every((AiStarredMessage m) => m.id != messageId)) return;
    await _saveAll(
      current.where((AiStarredMessage m) => m.id != messageId).toList(),
    );
  }

  Future<void> _saveAll(List<AiStarredMessage> items) async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    if (items.isEmpty) {
      await prefs.remove(storageKey);
      return;
    }
    await prefs.setString(
      storageKey,
      jsonEncode(items.map((AiStarredMessage m) => m.toJson()).toList()),
    );
  }
}

/// One starred AI message: a copy of the message as it was when starred.
class AiStarredMessage {
  const AiStarredMessage({
    required this.id,
    required this.content,
    this.modelId,
    required this.isUser,
    required this.createdAt,
  });

  factory AiStarredMessage.fromJson(Map<String, dynamic> json) {
    return AiStarredMessage(
      id: json['id'] as String,
      content: json['content'] as String? ?? '',
      modelId: json['modelId'] as String?,
      isUser: json['isUser'] as bool? ?? false,
      createdAt: DateTime.tryParse(json['createdAt'] as String? ?? '') ??
          DateTime.fromMillisecondsSinceEpoch(0),
    );
  }

  final String id;
  final String content;
  final String? modelId;

  /// True for the user's own prompt, false for an assistant reply.
  final bool isUser;
  final DateTime createdAt;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'content': content,
        if (modelId != null) 'modelId': modelId,
        'isUser': isUser,
        'createdAt': createdAt.toIso8601String(),
      };
}
