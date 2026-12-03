import 'package:shared_preferences/shared_preferences.dart';

/// Local persistence for contacts the user explicitly added (by QR scan
/// or by BlablaX ID) who have no conversation yet.
///
/// Only user ids are stored — no names, no phone numbers, nothing from
/// the phone's address book. There is no backend contacts table; this
/// list is merged with the 1:1-chat-derived contacts by
/// [contactsProvider]. Ids are pruned lazily by the provider when a
/// lookup 404s; the store itself just holds the set.
class AddedContactsStore {
  AddedContactsStore(this._prefs);

  final SharedPreferences _prefs;

  static const String prefsKey = 'blablax_added_contact_ids';

  static Future<AddedContactsStore> load() async {
    return AddedContactsStore(await SharedPreferences.getInstance());
  }

  List<String> get ids =>
      List<String>.unmodifiable(_prefs.getStringList(prefsKey) ?? const <String>[]);

  bool contains(String userId) => ids.contains(userId);

  Future<void> add(String userId) async {
    if (userId.isEmpty || contains(userId)) return;
    await _prefs.setStringList(prefsKey, <String>[...ids, userId]);
  }

  Future<void> remove(String userId) async {
    if (!contains(userId)) return;
    await _prefs.setStringList(
      prefsKey,
      ids.where((String id) => id != userId).toList(),
    );
  }
}
