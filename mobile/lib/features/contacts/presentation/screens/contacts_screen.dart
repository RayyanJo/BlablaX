import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:share_plus/share_plus.dart';
import 'package:blablax/core/errors/app_exceptions.dart';
import 'package:blablax/core/qr/qr_payload.dart';
import 'package:blablax/core/theme/design_tokens.dart';
import 'package:blablax/core/utils/arabic_normalize.dart';
import 'package:blablax/features/auth/presentation/providers/auth_provider.dart';
import 'package:blablax/features/chat/presentation/providers/chat_provider.dart';
import 'package:blablax/features/contacts/data/added_contacts_store.dart';
import 'package:blablax/features/contacts/data/models/public_profile.dart';
import 'package:blablax/l10n/gen/app_localizations.dart';
import 'package:blablax/shared/widgets/premium_widgets.dart';
import '../../../qr/presentation/qr_scan_handler.dart';
import '../../../qr/presentation/screens/qr_scanner_screen.dart';
import '../../../qr/presentation/widgets/scanned_user_sheet.dart';
import '../providers/contacts_provider.dart';

/// Contacts — the people you can message on BlablaX.
///
/// The list is real only: 1:1 chats (from the conversation list) merged
/// with people you explicitly added (by QR scan or by BlablaX ID, kept
/// as ids in SharedPreferences). No fake entries, no seeded contacts.
///
/// What is deliberately NOT here: phone-number matching. BlablaX
/// accounts are email-based and store no phone numbers, so matching
/// the phone's address book against BlablaX users is impossible — this
/// screen never requests READ_CONTACTS and says so at the bottom
/// ([AppLocalizations.contactsNote]). Inviting is share-only: the
/// invite text (with your `blablax://` code) goes out through the
/// system share sheet, and the friend installs BlablaX and adds you.
class ContactsScreen extends ConsumerStatefulWidget {
  const ContactsScreen({super.key});

  @override
  ConsumerState<ContactsScreen> createState() => _ContactsScreenState();
}

class _ContactsScreenState extends ConsumerState<ContactsScreen> {
  final TextEditingController _searchController = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  /// Opens the DM for [entry], creating it first when none exists.
  Future<void> _openContact(ContactEntry entry) async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final String? existingId = entry.conversationId;
    if (existingId != null) {
      context.push('/chat/$existingId');
      return;
    }
    try {
      final String conversationId =
          (await ref.read(contactsRepositoryProvider).createDm(entry.userId))
              .id;
      ref.invalidate(conversationsProvider);
      if (!mounted) return;
      context.push('/chat/$conversationId');
    } on AppException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.message)),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.error)),
      );
    }
  }

  /// Shows a resolved profile and, on "Start chat", opens the DM.
  /// Returns the conversation id when a chat was started.
  Future<void> _showFoundProfile(PublicProfile profile) async {
    try {
      final AddedContactsStore store =
          await ref.read(addedContactsStoreProvider.future);
      await store.add(profile.id);
      ref.invalidate(contactsProvider);
    } catch (_) {
      // Local persistence failing must not block the chat.
    }
    if (!mounted) return;
    final String? conversationId = await ScannedUserSheet.show(
      context,
      profile: profile,
      onStartChat: () async {
        final String id = (await ref
                .read(contactsRepositoryProvider)
                .createDm(profile.id))
            .id;
        ref.invalidate(conversationsProvider);
        return id;
      },
    );
    if (conversationId != null && mounted) {
      context.push('/chat/$conversationId');
    }
  }

  Future<void> _addById() async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final TextEditingController controller = TextEditingController();
    final String? input = await showDialog<String>(
      context: context,
      builder: (BuildContext dialogContext) {
        String? error;
        return StatefulBuilder(
          builder: (BuildContext context, StateSetter setState) {
            return AlertDialog(
              title: Text(l10n.addById),
              content: TextField(
                key: const Key('addContactIdField'),
                controller: controller,
                autofocus: true,
                decoration: InputDecoration(
                  hintText: l10n.addByIdHint,
                  errorText: error,
                ),
              ),
              actions: <Widget>[
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(),
                  child: Text(l10n.cancel),
                ),
                FilledButton(
                  key: const Key('addContactIdConfirmButton'),
                  onPressed: () {
                    final String? userId = QrPayload.tryParseUserIdOrId(
                      controller.text,
                    );
                    if (userId == null) {
                      setState(() => error = l10n.userIdInvalid);
                      return;
                    }
                    Navigator.of(dialogContext).pop(userId);
                  },
                  child: Text(l10n.addContact),
                ),
              ],
            );
          },
        );
      },
    );
    if (input == null || !mounted) return;
    final QrScanResult result =
        await ref.read(qrScanHandlerProvider).resolveUserId(input);
    if (!mounted) return;
    switch (result) {
      case QrScanFound(:final PublicProfile profile):
        await _showFoundProfile(profile);
      case QrScanUserNotFound():
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l10n.qrUserNotFound)),
        );
      case QrScanNotBlablaX():
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l10n.userIdInvalid)),
        );
    }
  }

  /// Removes an explicitly added contact (QR scan / by BlablaX ID)
  /// from [AddedContactsStore] after confirmation, then refreshes the
  /// list. DM-derived rows are not removable — they would reappear
  /// from the conversation list — so this is only offered for them.
  Future<void> _removeContact(ContactEntry entry) async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) {
        return AlertDialog(
          content: Text(l10n.removeContactConfirm(entry.displayName)),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(l10n.cancel),
            ),
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: Text(
                l10n.removeContact,
                style: TextStyle(
                  color: Theme.of(context).colorScheme.error,
                ),
              ),
            ),
          ],
        );
      },
    );
    if (confirmed != true || !mounted) return;
    try {
      final AddedContactsStore store =
          await ref.read(addedContactsStoreProvider.future);
      await store.remove(entry.userId);
      ref.invalidate(contactsProvider);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.contactRemoved)),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.error)),
      );
    }
  }

  Future<void> _shareInvite() async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final String? selfId = ref.read(authProvider).user?.id;
    if (selfId == null || selfId.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.error)),
      );
      return;
    }
    // Share-only invite: no "invited" state is recorded anywhere and
    // no contact is picked from the phone — the text carries your
    // BlablaX code, and the friend adds you after installing the app.
    await Share.share(l10n.inviteText(QrPayload.encode(selfId)));
  }

  Future<void> _showAddSheet() async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    await showModalBottomSheet<void>(
      context: context,
      builder: (BuildContext sheetContext) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              ListTile(
                key: const Key('addContactScanRow'),
                leading: const Icon(
                  Icons.qr_code_scanner,
                  color: BlablaXColors.blue,
                ),
                title: Text(l10n.scanQrCode),
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  QrScannerScreen.open(context);
                },
              ),
              ListTile(
                key: const Key('addContactByIdRow'),
                leading: const Icon(
                  Icons.badge_outlined,
                  color: BlablaXColors.blue,
                ),
                title: Text(l10n.addById),
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  _addById();
                },
              ),
              ListTile(
                key: const Key('addContactShareRow'),
                leading: const Icon(
                  Icons.share,
                  color: BlablaXColors.blue,
                ),
                title: Text(l10n.shareInvite),
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  _shareInvite();
                },
              ),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final AsyncValue<List<ContactEntry>> contactsAsync =
        ref.watch(contactsProvider);
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.contacts),
        actions: <Widget>[
          IconButton(
            key: const Key('addContactButton'),
            icon: const Icon(Icons.person_add_alt_1),
            tooltip: l10n.addContact,
            onPressed: _showAddSheet,
          ),
        ],
      ),
      body: Column(
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(
              BlablaXSpace.screenPadding,
              BlablaXSpace.sm,
              BlablaXSpace.screenPadding,
              BlablaXSpace.sm,
            ),
            child: TextField(
              key: const Key('contactsSearchField'),
              controller: _searchController,
              onChanged: (String value) => setState(
                () => _query = value.trim().toLowerCase(),
              ),
              decoration: InputDecoration(
                hintText: l10n.searchContacts,
                prefixIcon: const Icon(Icons.search),
              ),
            ),
          ),
          Expanded(
            child: contactsAsync.when(
              loading: () =>
                  const Center(child: CircularProgressIndicator()),
              error: (Object error, StackTrace stackTrace) => Center(
                child: Padding(
                  padding: const EdgeInsets.all(BlablaXSpace.screenPadding),
                  child: Text(
                    l10n.error,
                    textAlign: TextAlign.center,
                  ),
                ),
              ),
              data: (List<ContactEntry> contacts) {
                final String normalizedQuery = normalizeArabicText(_query);
                final List<ContactEntry> filtered = _query.isEmpty
                    ? contacts
                    : contacts
                        .where(
                          (ContactEntry c) => normalizeArabicText(
                            c.displayName.toLowerCase(),
                          ).contains(normalizedQuery),
                        )
                        .toList();
                if (contacts.isEmpty) {
                  return ListView(
                    padding: const EdgeInsets.all(BlablaXSpace.screenPadding),
                    children: <Widget>[
                      const SizedBox(height: 48),
                      const Icon(
                        Icons.people_outline,
                        size: 48,
                        color: BlablaXColors.blue,
                      ),
                      const SizedBox(height: BlablaXSpace.md),
                      Text(
                        l10n.contactsEmpty,
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: BlablaXSpace.sm),
                      Text(
                        l10n.contactsEmptyHint,
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: BlablaXSpace.xxl),
                      Text(
                        l10n.contactsNote,
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  );
                }
                if (filtered.isEmpty) {
                  return Center(child: Text(l10n.contactsNoResults));
                }
                return ListView.builder(
                  itemCount: filtered.length + 1,
                  itemBuilder: (BuildContext context, int index) {
                    if (index == filtered.length) {
                      return Padding(
                        padding: const EdgeInsets.all(
                          BlablaXSpace.screenPadding,
                        ),
                        child: Text(
                          l10n.contactsNote,
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      );
                    }
                    final ContactEntry entry = filtered[index];
                    return ListTile(
                      leading: PremiumAvatar(
                        label: entry.displayName,
                        imageUrl: entry.avatarUrl,
                      ),
                      title: Text(
                        entry.displayName,
                        overflow: TextOverflow.ellipsis,
                      ),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => _openContact(entry),
                      // Long-press removes an explicitly added contact
                      // (with confirmation). DM-derived rows ignore it:
                      // they come from the conversation list and would
                      // reappear, so there is nothing honest to remove.
                      onLongPress: entry.isAdded
                          ? () => _removeContact(entry)
                          : null,
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
