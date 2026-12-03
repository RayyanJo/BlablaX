import 'package:shared_preferences/shared_preferences.dart';

/// Unsent composer text, kept in [SharedPreferences] so it survives
/// leaving a screen by mistake (and an app restart).
///
/// One draft per conversation (`composer_draft:<conversationId>`); the
/// AI chat — a single input with no conversation — uses [aiChatKey].
/// A draft is saved (debounced) while typing and on leaving the screen,
/// restored when the screen opens again, and cleared when the message
/// is sent. Stored text is the user's own unsent typing on this device
/// only; it is never sent anywhere.
///
/// Thin wrapper over [SharedPreferences] so screens stay free of key
/// plumbing; tests drive it through `SharedPreferences.setMockInitialValues`.
class ComposerDraftStore {
  const ComposerDraftStore();

  static const String _keyPrefix = 'composer_draft:';

  /// Storage key for a chat conversation's draft.
  static String keyForConversation(String conversationId) =>
      '$_keyPrefix$conversationId';

  /// Storage key for the AI chat input's draft.
  static const String aiChatKey = '${_keyPrefix}ai-chat';

  /// The saved draft for [key], or null when nothing was typed yet.
  /// Blank drafts are treated as absent.
  Future<String?> load(String key) async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final String? value = prefs.getString(key);
    if (value == null || value.trim().isEmpty) return null;
    return value;
  }

  /// Saves [text] as the draft for [key]. Blank text removes the draft
  /// instead of storing an empty string.
  Future<void> save(String key, String text) async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    if (text.trim().isEmpty) {
      await prefs.remove(key);
      return;
    }
    await prefs.setString(key, text);
  }

  /// Deletes the draft for [key] (e.g. after the message is sent).
  Future<void> clear(String key) async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.remove(key);
  }
}
