import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:blablax/core/errors/app_exceptions.dart';
import 'package:blablax/core/theme/design_tokens.dart';
import 'package:blablax/core/utils/arabic_normalize.dart';
import 'package:blablax/core/utils/text_direction.dart';
import 'package:blablax/core/utils/time_format.dart';
import 'package:blablax/features/memory/presentation/providers/memory_providers.dart';
import 'package:blablax/features/memory/presentation/widgets/guest_link_sheet.dart';
import 'package:blablax/l10n/gen/app_localizations.dart';
import 'package:blablax/shared/widgets/premium_widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../data/models/message.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../providers/chat_provider.dart';
import '../widgets/connection_status_banner.dart';
import '../widgets/conversation_picker.dart';
import '../widgets/dolphin_widgets.dart';

/// One cached backend search result (Council proposal 1: cache recent
/// results to reduce server calls). Entries expire after 60 seconds.
class _CachedSearch {
  _CachedSearch(this.results, this.at);

  final List<Message> results;
  final DateTime at;
}

const String _recentSearchesPrefsKey = 'blablax_recent_searches';

class ConversationListScreen extends ConsumerStatefulWidget {
  /// When true, only one-to-one chats are listed (the Chats tab of the
  /// 6-tab nav) and the Starred / Archived shortcut rows are hidden —
  /// those now live in the MyBlablaX tab. Defaults to false so the
  /// standalone list keeps its previous behaviour.
  const ConversationListScreen({super.key, this.dmOnly = false});

  final bool dmOnly;

  @override
  ConsumerState<ConversationListScreen> createState() =>
      _ConversationListScreenState();
}

class _ConversationListScreenState
    extends ConsumerState<ConversationListScreen> {
  final _searchController = TextEditingController();
  String _query = '';
  Timer? _debounce;
  List<String> _suggestions = <String>[];
  List<String> _recentSearches = <String>[];
  List<Message>? _serverResults;
  bool _serverSearching = false;
  final Map<String, _CachedSearch> _searchCache = <String, _CachedSearch>{};

  @override
  void initState() {
    super.initState();
    _loadRecentSearches();
  }

  Future<void> _loadRecentSearches() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _recentSearches =
          prefs.getStringList(_recentSearchesPrefsKey) ?? <String>[];
    });
  }

  Future<void> _saveRecentSearch(String term) async {
    final String normalized = normalizeArabicText(term);
    if (normalized.isEmpty) return;
    final List<String> updated = <String>[
      normalized,
      ..._recentSearches.where((String s) => s != normalized),
    ].take(5).toList();
    setState(() => _recentSearches = updated);
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_recentSearchesPrefsKey, updated);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  /// Instant suggestions as the user types (Council proposal 1): matching
  /// conversation titles + recent searches, all matched on normalised
  /// text so "احمد" suggests "أحمد". The backend search runs debounced
  /// (300 ms) and is cached for 60 s per normalised query.
  void _onQueryChanged(String value) {
    final String raw = value.trim();
    setState(() {
      _query = raw.toLowerCase();
      _serverResults = null;
    });
    _debounce?.cancel();
    final String normalized = normalizeArabicText(raw);
    if (normalized.length < 2) {
      setState(() => _suggestions = <String>[]);
      return;
    }
    final List<Conversation> conversations =
        ref.read(conversationsProvider).valueOrNull ?? <Conversation>[];
    final List<String> suggestions = <String>[];
    for (final Conversation c in conversations) {
      if (normalizeArabicText(c.title).contains(normalized) &&
          !suggestions.contains(c.title)) {
        suggestions.add(c.title);
      }
    }
    for (final String recent in _recentSearches) {
      if (recent.contains(normalized) && !suggestions.contains(recent)) {
        suggestions.add(recent);
      }
    }
    setState(() => _suggestions = suggestions.take(5).toList());
    _debounce = Timer(const Duration(milliseconds: 300), () {
      _runServerSearch(normalized);
    });
  }

  Future<void> _runServerSearch(String normalizedQuery) async {
    final _CachedSearch? cached = _searchCache[normalizedQuery];
    if (cached != null && DateTime.now().difference(cached.at).inSeconds < 60) {
      if (!mounted) return;
      setState(() => _serverResults = cached.results);
      return;
    }
    setState(() => _serverSearching = true);
    try {
      final List<Message> results = await ref
          .read(chatRepositoryProvider)
          .searchMessages(normalizedQuery);
      _searchCache[normalizedQuery] = _CachedSearch(results, DateTime.now());
      if (!mounted) return;
      setState(() {
        _serverResults = results;
        _serverSearching = false;
      });
    } catch (_) {
      // Search is best-effort: a failed server search must not break the
      // conversation list — local filtering below still works.
      if (!mounted) return;
      setState(() => _serverSearching = false);
    }
  }

  void _applySuggestion(String suggestion) {
    _searchController.text = suggestion;
    _saveRecentSearch(suggestion);
    _onQueryChanged(suggestion);
  }

  /// New chat (item 25): the pen icon used to be a dead stub ("Not
  /// implemented yet"). It now opens the shared conversation picker —
  /// pick a chat to open it. Starting a brand-new DM with a person who
  /// has no conversation yet still needs a user-search endpoint (the
  /// backend has none), so that part stays honestly out of reach.
  Future<void> _newChat() async {
    final Conversation? picked = await ConversationPickerSheet.show(
      context,
      mode: ConversationPickerMode.open,
    );
    if (picked == null || !mounted) return;
    context.push('/chat/${picked.id}');
  }

  /// Long-press actions for one conversation tile (fix round,
  /// item 19 — WhatsApp-style DM menu): KEEPS the existing options
  /// (Ask the conversation, Share guest link, Archive) and ADDS
  /// Pin/Unpin, Mute/Unmute (server-persisted via `PATCH
  /// /conversations/:id/mute`, fix round 3), Block (DM only) and
  /// Delete conversation / Leave group. Every row below does
  /// something real.
  Future<void> _showConversationActions(Conversation conversation) async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final String currentUserId = ref.read(authProvider).user?.id ?? '';
    final String? otherUserId =
        conversation.otherParticipantId(currentUserId);
    final bool pinned =
        ref.read(pinnedConversationIdsProvider).contains(conversation.id);
    await showModalBottomSheet<void>(
      context: context,
      builder: (BuildContext sheetContext) {
        // Scrollable: the sheet now holds seven rows (pin, mute, ask,
        // guest link, archive, block, delete) and must not overflow on
        // short screens — a fixed Column overflowed by ~55px.
        return SafeArea(
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
              ListTile(
                leading: Icon(
                  pinned ? Icons.push_pin : Icons.push_pin_outlined,
                ),
                title: Text(pinned ? l10n.chat_unpin : l10n.chat_pin),
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  unawaited(_togglePin(conversation));
                },
              ),
              ListTile(
                leading: Icon(
                  conversation.isMuted
                      ? Icons.volume_off_outlined
                      : Icons.volume_up_outlined,
                ),
                title: Text(
                  conversation.isMuted ? l10n.chat_unmute : l10n.chat_mute,
                ),
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  unawaited(_toggleMute(conversation));
                },
              ),
              ListTile(
                leading: const Icon(Icons.question_answer_outlined),
                title: Text(l10n.askConversation),
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  context.push(
                    '/memory/ask/${conversation.id}?source=conversation',
                  );
                },
              ),
              ListTile(
                leading: const Icon(Icons.link_outlined),
                title: Text(l10n.shareGuestLink),
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  unawaited(
                    GuestLinkSheet.show(
                      context,
                      conversationId: conversation.id,
                      repository: ref.read(memoryRepositoryProvider),
                    ),
                  );
                },
              ),
              ListTile(
                leading: const Icon(Icons.archive_outlined),
                title: Text(l10n.archive),
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  unawaited(_archive(conversation));
                },
              ),
              if (otherUserId != null)
                ListTile(
                  leading: const Icon(Icons.block_outlined),
                  title: Text(l10n.block_blockUser),
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    unawaited(_blockUser(conversation, otherUserId));
                  },
                ),
              ListTile(
                leading: Icon(
                  Icons.delete_outline,
                  color: Theme.of(context).colorScheme.error,
                ),
                title: Text(
                  conversation.isGroup
                      ? l10n.chat_leaveGroup
                      : l10n.chat_deleteConversation,
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.error,
                  ),
                ),
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  unawaited(_deleteConversation(conversation));
                },
              ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _togglePin(Conversation conversation) async {
    try {
      await ref
          .read(conversationsProvider.notifier)
          .togglePin(conversation.id);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString())),
      );
    }
  }

  /// Mute / unmute for one conversation (groups + DMs): persisted
  /// server-side (`PATCH /conversations/:id/mute`) and restored from
  /// the `muted` field on every list fetch.
  Future<void> _toggleMute(Conversation conversation) async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    try {
      await ref.read(conversationsProvider.notifier).setMuted(
            conversation.id,
            !conversation.isMuted,
          );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            conversation.isMuted ? l10n.group_unmuted : l10n.group_muted,
          ),
        ),
      );
    } on AppException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.group_couldNotMute(e.message))),
      );
    }
  }

  /// Delete (DM) / Leave (group): confirms first, then leaves the
  /// conversation via the notifier (there is no backend
  /// delete-conversation endpoint — leaving removes it from my list;
  /// the other side keeps it). The list drops the row at once.
  Future<void> _deleteConversation(Conversation conversation) async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) {
        return AlertDialog(
          content: Text(
            conversation.isGroup
                ? l10n.chat_leaveGroupConfirm
                : l10n.chat_deleteConversationConfirm,
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(l10n.cancel),
            ),
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: Text(
                conversation.isGroup
                    ? l10n.chat_leaveGroup
                    : l10n.chat_deleteConversation,
                style: TextStyle(
                  color: Theme.of(context).colorScheme.error,
                ),
              ),
            ),
          ],
        );
      },
    );
    if (confirmed != true) return;
    try {
      await ref
          .read(conversationsProvider.notifier)
          .leaveConversation(conversation.id);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            conversation.isGroup
                ? l10n.chat_leftGroup
                : l10n.chat_conversationDeleted,
          ),
        ),
      );
    } on AppException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.message)),
      );
    }
  }

  /// Blocks the DM's other user (`POST /users/block`): confirms first
  /// (the existing `block_confirm` string), then the notifier blocks
  /// and records the id for the Blocked users screen. The conversation
  /// stays in the list — a blocked chat remains visible, its messages
  /// just cannot be sent (the backend enforces the block on send).
  Future<void> _blockUser(
    Conversation conversation,
    String otherUserId,
  ) async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) {
        return AlertDialog(
          content: Text(l10n.block_confirm),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(l10n.cancel),
            ),
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: Text(
                l10n.block_blockUser,
                style: TextStyle(
                  color: Theme.of(context).colorScheme.error,
                ),
              ),
            ),
          ],
        );
      },
    );
    if (confirmed != true) return;
    try {
      await ref
          .read(conversationsProvider.notifier)
          .blockUser(otherUserId);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.block_userBlocked)),
      );
    } on AppException {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.block_blockFailed)),
      );
    }
  }

  Future<void> _archive(Conversation conversation) async {
    try {
      await ref
          .read(conversationsProvider.notifier)
          .setArchived(conversation.id, true);
    } on AppException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.message)),
      );
    }
  }

  /// Display title (fix round, item 6): the notifier resolves a DM's
  /// empty title to the other participant's display name
  /// (`GET /users/:id/public`) before the list renders, so a title
  /// is only still empty when the name could not be resolved (offline
  /// / unknown user). The fallback is then a generic label — never a
  /// wrong name, and never the old bare "Conversation" for a DM whose
  /// partner's name was simply never looked up.
  String _displayTitle(Conversation conversation, AppLocalizations l10n) {
    if (conversation.title.isNotEmpty) return conversation.title;
    return conversation.isGroup
        ? l10n.chat_groupFallbackTitle
        : l10n.chat_fallbackTitle;
  }

  Widget _avatar(Conversation conversation, AppLocalizations l10n) {
    final String title = _displayTitle(conversation, l10n);
    // Gradient ring marks unread conversations; no online dot is shown
    // because presence is not part of the Conversation model yet.
    return PremiumAvatar(
      label: title,
      imageUrl: conversation.avatarUrl,
      showRing: conversation.unreadCount > 0,
    );
  }

  String _timeLabel(DateTime updatedAt) {
    final DateTime now = DateTime.now();
    final Duration diff = now.difference(updatedAt);
    if (diff.inDays == 0) {
      // Local time, not server (UTC) time.
      return formatTimeOfDay(updatedAt);
    }
    if (diff.inDays < 7) {
      const List<String> days = <String>[
        'Mon',
        'Tue',
        'Wed',
        'Thu',
        'Fri',
        'Sat',
        'Sun',
      ];
      return days[updatedAt.weekday - 1];
    }
    return '${updatedAt.day}/${updatedAt.month}/${updatedAt.year}';
  }

  @override
  Widget build(BuildContext context) {
    final AsyncValue<List<Conversation>> conversationsAsync =
        ref.watch(conversationsProvider);
    // Archived count for the Archived shortcut row (loads once, on
    // first watch — the Archived screen shares this provider).
    final AsyncValue<List<Conversation>> archivedAsync =
        ref.watch(archivedConversationsProvider);
    final int? archivedCount = archivedAsync.valueOrNull?.length;
    final AppLocalizations l10n = AppLocalizations.of(context);
    // Deleted messages (local delete or realtime `message:deleted`) are
    // dropped from search results too — silently, with no placeholder.
    // The cache may still hold them, so filtering happens at render time.
    final Set<String> deletedIds = ref.watch(deletedMessageIdsProvider);
    final List<Message>? visibleServerResults = _serverResults
        ?.where((Message m) => !deletedIds.contains(m.id))
        .toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('BlablaX'),
        actions: <Widget>[
          IconButton(
            key: const Key('openContactsButton'),
            icon: const Icon(Icons.people_outline),
            tooltip: l10n.contacts,
            onPressed: () => context.push('/contacts'),
          ),
          IconButton(
            icon: const Icon(Icons.edit_square),
            tooltip: 'New chat',
            onPressed: _newChat,
          ),
        ],
      ),
      floatingActionButton: GradientActionButton(
        icon: Icons.add_comment_rounded,
        tooltip: 'New chat',
        onPressed: _newChat,
      ),
      body: Column(
        children: <Widget>[
          const ConnectionStatusBanner(),
          Padding(
            padding: const EdgeInsets.fromLTRB(
              BlablaXSpace.screenPadding,
              BlablaXSpace.sm,
              BlablaXSpace.screenPadding,
              BlablaXSpace.sm,
            ),
            child: TextField(
              controller: _searchController,
              onChanged: _onQueryChanged,
              onSubmitted: (String value) {
                _saveRecentSearch(value);
                _runServerSearch(normalizeArabicText(value));
              },
              decoration: const InputDecoration(
                hintText: 'Search conversations',
                prefixIcon: Icon(Icons.search),
              ),
            ),
          ),
          if (_query.isNotEmpty)
            _SearchSuggestions(
              suggestions: _suggestions,
              recentSearches: _recentSearches,
              serverResults: visibleServerResults,
              serverSearching: _serverSearching,
              onSuggestionTap: _applySuggestion,
              onResultTap: (Message message) {
                _saveRecentSearch(_query);
                context.push('/chat/${message.conversationId}');
              },
            ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: () =>
                  ref.read(conversationsProvider.notifier).refresh(),
              child: conversationsAsync.when(
                loading: () => ListView.builder(
                  itemCount: 6,
                  itemBuilder: (BuildContext context, int index) {
                    return const ListTile(
                      leading: CircleAvatar(),
                      title: _SkeletonBar(width: 140),
                      subtitle: _SkeletonBar(width: 200),
                    );
                  },
                ),
                error: (Object error, StackTrace stackTrace) => ListView(
                  children: <Widget>[
                    const SizedBox(height: 64),
                    Icon(
                      Icons.error_outline,
                      size: 48,
                      color: Theme.of(context).colorScheme.error,
                    ),
                    const SizedBox(height: 16),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 32),
                      child: Text(
                        'Could not load conversations.\n${error.toString()}',
                        textAlign: TextAlign.center,
                      ),
                    ),
                    const SizedBox(height: 16),
                    Center(
                      child: FilledButton(
                        onPressed: () =>
                            ref.read(conversationsProvider.notifier).refresh(),
                        child: const Text('Retry'),
                      ),
                    ),
                  ],
                ),
                data: (List<Conversation> conversations) {
                  final String normalizedQuery = normalizeArabicText(_query);
                  // Chats tab: one-to-one chats only — groups live in
                  // the Groups tab.
                  final List<Conversation> inScope = widget.dmOnly
                      ? conversations
                          .where((Conversation c) => !c.isGroup)
                          .toList()
                      : conversations;
                  final List<Conversation> filtered = _query.isEmpty
                      ? inScope
                      : inScope
                          .where(
                            (Conversation c) => normalizeArabicText(c.title)
                                .contains(normalizedQuery),
                          )
                          .toList();
                  // Shortcut rows (Starred / Archived) only on the
                  // standalone list: the Chats tab hides them because
                  // they now live in MyBlablaX.
                  final bool showShortcuts = _query.isEmpty && !widget.dmOnly;
                  final int shortcutCount = showShortcuts ? 2 : 0;
                  // Empty only while searching: with no conversations
                  // at all the list still shows the Starred / Archived
                  // shortcut rows below (itemCount = 0 + 2).
                  if (filtered.isEmpty && _query.isNotEmpty) {
                    return ListView(
                      children: const <Widget>[
                        SizedBox(height: 64),
                        Icon(Icons.chat_bubble_outline, size: 48),
                        SizedBox(height: 16),
                        Padding(
                          padding: EdgeInsets.symmetric(horizontal: 32),
                          child: Text(
                            'No conversations yet.\nStart a new chat to send your first message.',
                            textAlign: TextAlign.center,
                          ),
                        ),
                      ],
                    );
                  }
                  return ListView.builder(
                    // Two shortcut rows on top of the list (only when
                    // not searching, and only on the standalone list):
                    // Starred messages and Archived. With no
                    // conversations at all, a dolphin empty state rides
                    // at the end of the list.
                    itemCount: filtered.length +
                        shortcutCount +
                        (inScope.isEmpty && _query.isEmpty ? 1 : 0),
                    itemBuilder: (BuildContext context, int index) {
                      if (_query.isEmpty &&
                          inScope.isEmpty &&
                          index == filtered.length + shortcutCount) {
                        return DolphinEmptyState(
                          title: l10n.emptyChats,
                          subtitle: l10n.emptyChatsHint,
                        );
                      }
                      if (showShortcuts && index == 0) {
                        return ListTile(
                          leading: CircleAvatar(
                            backgroundColor:
                                BlablaXColors.blue.withOpacity(0.15),
                            child: const Icon(
                              Icons.star,
                              color: BlablaXColors.starGold,
                            ),
                          ),
                          title: Text(l10n.starredMessages),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () => context.push('/starred'),
                        );
                      }
                      if (showShortcuts && index == 1) {
                        return ListTile(
                          leading: CircleAvatar(
                            backgroundColor:
                                BlablaXColors.blue.withOpacity(0.15),
                            child: const Icon(
                              Icons.archive_outlined,
                              color: BlablaXColors.blue,
                            ),
                          ),
                          title: Text(l10n.archived),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              if (archivedCount != null && archivedCount > 0)
                                Text(
                                  '$archivedCount',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: Theme.of(context)
                                        .colorScheme
                                        .onSurfaceVariant,
                                  ),
                                ),
                              const SizedBox(width: 4),
                              const Icon(Icons.chevron_right),
                            ],
                          ),
                          onTap: () => context.push('/archived'),
                        );
                      }
                      final Conversation conversation =
                          filtered[showShortcuts ? index - 2 : index];
                      final Message? last = conversation.lastMessage;
                      return ListTile(
                        leading: _avatar(conversation, l10n),
                        title: Text(
                          _displayTitle(conversation, l10n),
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontWeight: conversation.unreadCount > 0
                                ? FontWeight.w700
                                : FontWeight.w600,
                          ),
                        ),
                        // Last-message preview in its own direction
                        // (first strong character), so an English preview
                        // in an Arabic-locale app reads left-to-right.
                        // A dolphin last message has no text: its
                        // preview is the localised "🐬 Dolphin" label.
                        subtitle: Directionality(
                          textDirection:
                              detectTextDirection(last?.previewText(l10n)) ??
                                  Directionality.of(context),
                          child: Text(
                            last?.previewText(l10n) ?? 'No messages yet',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontWeight: conversation.unreadCount > 0
                                  ? FontWeight.w600
                                  : FontWeight.w400,
                              color: conversation.unreadCount > 0
                                  ? Theme.of(context).colorScheme.onSurface
                                  : null,
                            ),
                          ),
                        ),
                        trailing: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: <Widget>[
                            Text(
                              _timeLabel(conversation.updatedAt),
                              style: TextStyle(
                                fontSize: 12,
                                color: conversation.unreadCount > 0
                                    ? BlablaXColors.teal
                                    : Theme.of(context)
                                        .colorScheme
                                        .onSurfaceVariant,
                                fontWeight: conversation.unreadCount > 0
                                    ? FontWeight.w700
                                    : FontWeight.w400,
                              ),
                            ),
                            const SizedBox(height: 6),
                            UnreadBadge(count: conversation.unreadCount),
                          ],
                        ),
                        onTap: () => context.push('/chat/${conversation.id}'),
                        onLongPress: () =>
                            _showConversationActions(conversation),
                      );
                    },
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Instant search suggestions + server results (Council proposal 1).
///
/// Shows matching conversation titles and recent searches as tappable
/// chips, then ranked message results from `GET /messages/search` when
/// they arrive. Empty while the query is too short or nothing matches.
class _SearchSuggestions extends StatelessWidget {
  const _SearchSuggestions({
    required this.suggestions,
    required this.recentSearches,
    required this.serverResults,
    required this.serverSearching,
    required this.onSuggestionTap,
    required this.onResultTap,
  });

  final List<String> suggestions;
  final List<String> recentSearches;
  final List<Message>? serverResults;
  final bool serverSearching;
  final ValueChanged<String> onSuggestionTap;
  final ValueChanged<Message> onResultTap;

  @override
  Widget build(BuildContext context) {
    final List<String> chips = <String>[
      ...suggestions,
      ...recentSearches.where((String r) => !suggestions.contains(r)).take(3),
    ];
    if (chips.isEmpty && serverResults == null && !serverSearching) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        BlablaXSpace.screenPadding,
        0,
        BlablaXSpace.screenPadding,
        BlablaXSpace.sm,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (chips.isNotEmpty)
            Wrap(
              spacing: BlablaXSpace.sm,
              runSpacing: BlablaXSpace.sm,
              children: chips
                  .map(
                    (String chip) => ActionChip(
                      label: Text(chip),
                      avatar: recentSearches.contains(chip)
                          ? const Icon(Icons.history, size: 16)
                          : const Icon(Icons.search, size: 16),
                      onPressed: () => onSuggestionTap(chip),
                    ),
                  )
                  .toList(),
            ),
          if (serverSearching)
            const Padding(
              padding: EdgeInsets.only(top: BlablaXSpace.sm),
              child: LinearProgressIndicator(),
            ),
          if (serverResults != null && serverResults!.isNotEmpty) ...<Widget>[
            const SizedBox(height: BlablaXSpace.sm),
            Text(
              'Messages (${serverResults!.length})',
              style: Theme.of(context).textTheme.labelLarge,
            ),
            ...serverResults!.take(5).map(
                  (Message m) => ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.chat_bubble_outline),
                    title: Directionality(
                      textDirection: detectTextDirection(m.text) ??
                          Directionality.of(context),
                      child: Text(
                        m.text ?? '',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    onTap: () => onResultTap(m),
                  ),
                ),
          ],
        ],
      ),
    );
  }
}

class _SkeletonBar extends StatelessWidget {
  const _SkeletonBar({required this.width});

  final double width;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: 12,
      margin: const EdgeInsets.symmetric(vertical: 4),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(6),
      ),
    );
  }
}
