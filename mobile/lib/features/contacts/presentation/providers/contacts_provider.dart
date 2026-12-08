import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:blablax/core/utils/arabic_normalize.dart';
import 'package:blablax/features/auth/presentation/providers/auth_provider.dart';
import 'package:blablax/features/chat/data/models/message.dart';
import 'package:blablax/features/chat/presentation/providers/chat_provider.dart';
import '../../data/added_contacts_store.dart';
import '../../data/models/public_profile.dart';
import '../../data/repositories/contacts_repository.dart';
import '../../../qr/presentation/qr_scan_handler.dart';

/// Dio-backed repository for the friend-adding endpoints
/// (`GET /users/:id/public`, `POST /conversations/dm`). Reuses the
/// shared live-backend Dio from [dioProvider] — the same plumbing the
/// auth and chat repositories use — not a new HTTP client.
final contactsRepositoryProvider = Provider<ContactsRepository>((ref) {
  return ContactsRepositoryImpl(ref.watch(dioProvider));
});

/// Pure scan-resolution logic, injectable for tests.
final qrScanHandlerProvider = Provider<QrScanHandler>((ref) {
  return QrScanHandler(ref.watch(contactsRepositoryProvider));
});

/// Local store for explicitly added contact ids (SharedPreferences).
final addedContactsStoreProvider = FutureProvider<AddedContactsStore>((
  ref,
) async {
  return AddedContactsStore(await SharedPreferences.getInstance());
});

/// One row of the Contacts screen: someone you can message.
class ContactEntry {
  const ContactEntry({
    required this.userId,
    required this.displayName,
    this.avatarUrl,
    this.conversationId,
    this.isAdded = false,
  });

  /// The other user's BlablaX id.
  final String userId;

  /// Display name (DM title, or the public profile's name for an
  /// explicitly added contact with no conversation yet).
  final String displayName;
  final String? avatarUrl;

  /// Set when a DM already exists — tapping opens it directly. Null
  /// when the contact was added but has no conversation yet (tapping
  /// creates the DM via `POST /conversations/dm`).
  final String? conversationId;

  /// True when this row comes from [AddedContactsStore] (added by QR
  /// scan or by BlablaX ID) rather than from a DM. Only added contacts
  /// can be removed — a DM-derived row would reappear from the
  /// conversation list, so it offers no remove action.
  final bool isAdded;
}

/// The Contacts list: 1:1 chats merged with explicitly added contacts.
///
/// - DM-derived: every non-group conversation, minus the signed-in
///   user themself. The other participant is the first participant id
///   that is not the current user; the display name is the DM title,
///   falling back to a public-profile lookup when the title is empty.
/// - Explicitly added: ids from [AddedContactsStore] with no DM yet,
///   resolved via `GET /users/:id/public`. An id that 404s is dropped
///   from the list (and pruned from the store) — the person may have
///   deleted their account.
/// - Deduplicated by user id (a DM wins over an added entry), sorted
///   alphabetically by display name.
final contactsProvider = FutureProvider<List<ContactEntry>>((ref) async {
  final List<Conversation> conversations =
      await ref.watch(conversationsProvider.future);
  final AddedContactsStore store =
      await ref.watch(addedContactsStoreProvider.future);
  final ContactsRepository repository =
      ref.watch(contactsRepositoryProvider);
  final String? selfId = ref.watch(authProvider).user?.id;

  final Map<String, ContactEntry> byUserId = <String, ContactEntry>{};

  for (final Conversation conversation in conversations) {
    if (conversation.isGroup) continue;
    final String otherId = conversation.participantIds.firstWhere(
      (String id) => id != selfId,
      orElse: () => conversation.participantIds.isNotEmpty
          ? conversation.participantIds.first
          : '',
    );
    if (otherId.isEmpty || otherId == selfId) continue;
    String displayName = conversation.title;
    String? avatarUrl = conversation.avatarUrl;
    if (displayName.isEmpty) {
      // A DM with no title: resolve the other side's public profile
      // rather than showing a blank row.
      try {
        final PublicProfile profile =
            await repository.getPublicProfile(otherId);
        displayName = profile.displayName;
        avatarUrl = profile.avatarUrl;
      } catch (_) {
        displayName = 'BlablaX';
      }
    }
    byUserId[otherId] = ContactEntry(
      userId: otherId,
      displayName: displayName,
      avatarUrl: avatarUrl,
      conversationId: conversation.id,
    );
  }

  for (final String addedId in store.ids) {
    if (addedId == selfId || byUserId.containsKey(addedId)) continue;
    try {
      final PublicProfile profile =
          await repository.getPublicProfile(addedId);
      byUserId[addedId] = ContactEntry(
        userId: addedId,
        displayName:
            profile.displayName.isEmpty ? 'BlablaX' : profile.displayName,
        avatarUrl: profile.avatarUrl,
        isAdded: true,
      );
    } on ContactNotFoundException {
      // The user is gone — prune the stale id so it stops reappearing.
      await store.remove(addedId);
    } catch (_) {
      // A network failure for one added contact must not wipe the
      // whole list: keep a placeholder row so the contact stays
      // visible; tapping it creates the DM, which reports its own
      // error if the server is still unreachable.
      byUserId[addedId] = ContactEntry(
        userId: addedId,
        displayName: 'BlablaX',
        isAdded: true,
      );
    }
  }

  final List<ContactEntry> entries = byUserId.values.toList();
  entries.sort(
    (ContactEntry a, ContactEntry b) => normalizeArabicText(
      a.displayName.toLowerCase(),
    ).compareTo(normalizeArabicText(b.displayName.toLowerCase())),
  );
  return entries;
});
