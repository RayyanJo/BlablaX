import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// Ids of messages this device forwarded (item 58).
///
/// The backend stores no forwarded flag, so a forwarded message
/// reloaded from the server would lose its "Forwarded" label. The ids
/// are kept here in [SharedPreferences] under
/// `blablax_forwarded_message_ids:v1` (ids only, newest first, capped)
/// so the label survives a reload on this device. Fail-soft like
/// [AiChatHistoryStore]: corrupt data yields an empty set, never a
/// crash. The label is device-local by design — the other side's
/// devices do not know a message was forwarded until the backend
/// carries a forwarded flag.
class ForwardedMessageStore {
  const ForwardedMessageStore();

  static const String storageKey = 'blablax_forwarded_message_ids:v1';

  /// At most this many forwarded ids are kept; oldest are dropped.
  static const int maxIds = 500;

  Future<Set<String>> load() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final String? raw = prefs.getString(storageKey);
    if (raw == null || raw.isEmpty) return <String>{};
    try {
      final Object? decoded = jsonDecode(raw);
      if (decoded is! List<dynamic>) return <String>{};
      return decoded.whereType<String>().toSet();
    } catch (_) {
      return <String>{};
    }
  }

  /// Records [messageId] as forwarded (newest first, capped).
  Future<void> record(String messageId) async {
    if (messageId.isEmpty) return;
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final List<String> current = <String>[
      messageId,
      ...(await load()).where((String id) => id != messageId),
    ].take(maxIds).toList();
    await prefs.setString(storageKey, jsonEncode(current));
  }
}
