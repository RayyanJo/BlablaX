import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:blablax/core/theme/design_tokens.dart';
import 'package:blablax/core/utils/arabic_normalize.dart';
import 'package:blablax/core/utils/text_direction.dart';
import 'package:blablax/core/utils/time_format.dart';
import 'package:blablax/features/qr/presentation/screens/qr_scanner_screen.dart';
import 'package:blablax/l10n/gen/app_localizations.dart';
import 'package:blablax/shared/widgets/premium_widgets.dart';
import '../../data/models/message.dart';
import '../providers/chat_provider.dart';

/// Which job the picker is doing. One picker, two uses (item 58):
/// forwarding a message into another conversation, and opening a chat
/// from the home screen's new-chat button (item 25 — there is no
/// contact/user-search endpoint yet, so "new chat" opens an existing
/// conversation from this list; picking a person to start a brand-new
/// DM still needs that backend endpoint).
enum ConversationPickerMode { forward, open }

/// Bottom-sheet conversation picker (item 58). Lists the conversations
/// from the existing [conversationsProvider] — no second fetch path —
/// with a search field filtering by normalised title. Returns the
/// picked conversation, or null when dismissed.
class ConversationPickerSheet extends ConsumerStatefulWidget {
  const ConversationPickerSheet({required this.mode, super.key});

  final ConversationPickerMode mode;

  /// Opens the picker and returns the picked conversation (null when
  /// the sheet is dismissed without picking).
  static Future<Conversation?> show(
    BuildContext context, {
    required ConversationPickerMode mode,
  }) {
    return showModalBottomSheet<Conversation>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (BuildContext sheetContext) => ConversationPickerSheet(
        mode: mode,
      ),
    );
  }

  @override
  ConsumerState<ConversationPickerSheet> createState() =>
      _ConversationPickerSheetState();
}

class _ConversationPickerSheetState
    extends ConsumerState<ConversationPickerSheet> {
  final TextEditingController _searchController = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bool isArabic = Localizations.localeOf(context).languageCode == 'ar';
    final AppLocalizations l10n = AppLocalizations.of(context);
    final AsyncValue<List<Conversation>> conversationsAsync =
        ref.watch(conversationsProvider);
    final String title = widget.mode == ConversationPickerMode.forward
        ? (isArabic ? 'إعادة توجيه إلى…' : 'Forward to…')
        : (isArabic ? 'اختر محادثة' : 'Choose a chat');

    return SizedBox(
      height: MediaQuery.of(context).size.height * 0.72,
      child: Column(
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(
              BlablaXSpace.screenPadding,
              BlablaXSpace.md,
              BlablaXSpace.screenPadding,
              BlablaXSpace.sm,
            ),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    title,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close),
                  tooltip: l10n.cancel,
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(
              BlablaXSpace.screenPadding,
              0,
              BlablaXSpace.screenPadding,
              BlablaXSpace.sm,
            ),
            child: TextField(
              controller: _searchController,
              onChanged: (String value) =>
                  setState(() => _query = value.trim().toLowerCase()),
              decoration: InputDecoration(
                hintText: isArabic ? 'بحث' : 'Search',
                prefixIcon: const Icon(Icons.search),
              ),
            ),
          ),
          // New-chat flow only: scan a friend's QR code to start a
          // DM with them. Not shown for forwarding — a scanned person
          // has no conversation to forward into until the DM exists.
          if (widget.mode == ConversationPickerMode.open)
            ListTile(
              key: const Key('pickerScanQrRow'),
              leading: const Icon(
                Icons.qr_code_scanner,
                color: BlablaXColors.blue,
              ),
              title: Text(l10n.scanQrCode),
              onTap: () {
                // Capture the root navigator before dismissing: the
                // sheet's own context is deactivated by the pop, so
                // the scanner is pushed from the navigator directly.
                final NavigatorState navigator =
                    Navigator.of(context, rootNavigator: true);
                navigator.pop();
                navigator.push(
                  MaterialPageRoute<void>(
                    builder: (BuildContext context) =>
                        const QrScannerScreen(),
                  ),
                );
              },
            ),
          Expanded(
            child: conversationsAsync.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (Object error, StackTrace stackTrace) => Center(
                child: Padding(
                  padding: const EdgeInsets.all(BlablaXSpace.screenPadding),
                  child: Text(
                    isArabic
                        ? 'تعذّر تحميل المحادثات'
                        : 'Could not load conversations.',
                    textAlign: TextAlign.center,
                  ),
                ),
              ),
              data: (List<Conversation> conversations) {
                final String normalizedQuery = normalizeArabicText(_query);
                final List<Conversation> filtered = _query.isEmpty
                    ? conversations
                    : conversations
                        .where(
                          (Conversation c) => normalizeArabicText(c.title)
                              .contains(normalizedQuery),
                        )
                        .toList();
                if (filtered.isEmpty) {
                  return Center(
                    child: Text(
                      isArabic ? 'لا توجد محادثات' : 'No conversations',
                    ),
                  );
                }
                return ListView.builder(
                  itemCount: filtered.length,
                  itemBuilder: (BuildContext context, int index) {
                    final Conversation conversation = filtered[index];
                    final Message? last = conversation.lastMessage;
                    return ListTile(
                      leading: PremiumAvatar(
                        label: conversation.title.isEmpty
                            ? 'BlablaX'
                            : conversation.title,
                        imageUrl: conversation.avatarUrl,
                      ),
                      title: Text(
                        conversation.title.isEmpty
                            ? 'Conversation'
                            : conversation.title,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: Directionality(
                        textDirection:
                            detectTextDirection(last?.previewText(l10n)) ??
                                Directionality.of(context),
                        child: Text(
                          last?.previewText(l10n) ?? 'No messages yet',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      trailing: Text(
                        formatTimeOfDay(conversation.updatedAt),
                        style: TextStyle(
                          fontSize: 12,
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                      onTap: () => Navigator.of(context).pop(conversation),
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
