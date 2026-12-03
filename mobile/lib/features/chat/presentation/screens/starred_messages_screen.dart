import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:blablax/core/storage/ai_starred_store.dart';
import 'package:blablax/core/theme/design_tokens.dart';
import 'package:blablax/core/utils/text_direction.dart';
import 'package:blablax/core/utils/time_format.dart';
import 'package:blablax/l10n/gen/app_localizations.dart';
import 'package:blablax/shared/widgets/empty_state.dart';
import '../../data/models/starred_message.dart';
import '../providers/chat_provider.dart';

/// One row in the hub: either a server-starred message or a locally
/// starred AI message. Sorted newest first by [createdAt] regardless of
/// source; AI rows carry no conversation id and open the AI chat.
class _HubRow {
  const _HubRow({
    required this.id,
    this.conversationId,
    required this.conversationTitle,
    this.senderName,
    required this.content,
    required this.createdAt,
    required this.isAi,
    this.modelId,
    this.isUser = false,
  });

  factory _HubRow.fromServer(StarredMessage message) => _HubRow(
        id: message.id,
        conversationId: message.conversationId,
        conversationTitle:
            (message.conversationTitle == null ||
                    message.conversationTitle!.isEmpty)
                ? null
                : message.conversationTitle,
        senderName: message.senderDisplayName,
        content: message.content ?? '',
        createdAt: message.createdAt,
        isAi: false,
      );

  factory _HubRow.fromAi(AiStarredMessage message) => _HubRow(
        id: message.id,
        conversationId: null,
        conversationTitle: null,
        senderName: null,
        content: message.content,
        createdAt: message.createdAt,
        isAi: true,
        modelId: message.modelId,
        isUser: message.isUser,
      );

  final String id;
  final String? conversationId;
  final String? conversationTitle;
  final String? senderName;
  final String content;
  final DateTime createdAt;
  final bool isAi;

  /// AI rows only: needed to unstar from the hub (the local store
  /// toggles by id, but the stored copy is rebuilt from the row).
  final String? modelId;
  final bool isUser;
}

/// Cross-chat starred messages (`/starred`): server-starred messages
/// merged with locally starred AI messages, newest first.
///
/// Search filters server-side (`q`) for server items and client-side
/// for local AI items. Pagination loads the next server page on scroll
/// (offset); the local AI list is bounded (200) and never paged. Tap a
/// server row to open its chat scrolled to the message; tap an AI row
/// to open the AI chat (no per-message jump there yet).
class StarredMessagesScreen extends ConsumerStatefulWidget {
  const StarredMessagesScreen({super.key});

  @override
  ConsumerState<StarredMessagesScreen> createState() =>
      _StarredMessagesScreenState();
}

class _StarredMessagesScreenState
    extends ConsumerState<StarredMessagesScreen> {
  static const int _pageSize = 50;

  final TextEditingController _searchController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final AiStarredStore _aiStore = const AiStarredStore();

  List<StarredMessage> _serverItems = <StarredMessage>[];
  List<AiStarredMessage> _aiItems = <AiStarredMessage>[];
  int _serverTotal = 0;
  bool _loading = true;
  bool _loadingMore = false;
  String? _error;
  String _query = '';
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    unawaited(_load(reset: true));
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  /// Loads a page of server stars plus the local AI stars. [reset]
  /// restarts from offset 0 (initial load, refresh, new search).
  /// [silent] reloads in the background without flashing the
  /// full-screen spinner — used for live updates (item 46), where the
  /// current rows stay visible while the fresh list loads.
  Future<void> _load({required bool reset, bool silent = false}) async {
    if (reset && !silent) {
      setState(() {
        _loading = true;
        _error = null;
      });
    } else if (!reset) {
      setState(() => _loadingMore = true);
    }
    final int offset = reset ? 0 : _serverItems.length;
    try {
      final StarredPage page = await ref.read(chatRepositoryProvider).listStarred(
            limit: _pageSize,
            offset: offset,
            query: _query.isEmpty ? null : _query,
          );
      final List<AiStarredMessage> ai = await _aiStore.load();
      if (!mounted) return;
      setState(() {
        _serverItems =
            reset ? page.items : <StarredMessage>[..._serverItems, ...page.items];
        _serverTotal = page.total;
        _aiItems = ai;
        _loading = false;
        _loadingMore = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
        _loadingMore = false;
      });
    }
  }

  void _onSearchChanged(String value) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), () {
      if (!mounted) return;
      setState(() => _query = value.trim());
      unawaited(_load(reset: true));
    });
  }

  void _onScroll() {
    if (!_scrollController.hasClients || _loadingMore || _loading) return;
    // Near the end and more server pages exist: load the next one.
    if (_scrollController.position.extentAfter > 200) return;
    if (_serverItems.length >= _serverTotal) return;
    unawaited(_load(reset: false));
  }

  /// Merged rows for display: server items plus AI items matching the
  /// current query (client-side filter — the server `q` cannot see
  /// local stars), newest first.
  List<_HubRow> get _rows {
    final String query = _query.toLowerCase();
    final List<_HubRow> rows = <_HubRow>[
      ..._serverItems.map(_HubRow.fromServer),
      ..._aiItems
          .where(
            (AiStarredMessage m) =>
                query.isEmpty ||
                m.content.toLowerCase().contains(query),
          )
          .map(_HubRow.fromAi),
    ];
    rows.sort((_HubRow a, _HubRow b) => b.createdAt.compareTo(a.createdAt));
    return rows;
  }

  void _openRow(_HubRow row) {
    if (row.isAi || row.conversationId == null || row.conversationId!.isEmpty) {
      context.push('/ai-chat');
      return;
    }
    context.push('/chat/${row.conversationId}?messageId=${row.id}');
  }

  /// Unstars a row from the hub (item 46). Optimistic: the row
  /// disappears at once; the server / local store confirms
  /// afterwards. On failure the row comes back and the error is
  /// reported — the star is never shown as removed when it is not.
  Future<void> _unstar(_HubRow row) async {
    final List<StarredMessage> removedServer = List<StarredMessage>.of(
      _serverItems,
    );
    final List<AiStarredMessage> removedAi = List<AiStarredMessage>.of(
      _aiItems,
    );
    setState(() {
      if (row.isAi) {
        _aiItems = _aiItems.where((AiStarredMessage m) => m.id != row.id).toList();
      } else {
        _serverItems =
            _serverItems.where((StarredMessage m) => m.id != row.id).toList();
      }
    });
    try {
      if (row.isAi) {
        await _aiStore.toggle(
          AiStarredMessage(
            id: row.id,
            content: row.content,
            modelId: row.modelId,
            isUser: row.isUser,
            createdAt: row.createdAt,
          ),
        );
      } else {
        await ref.read(chatRepositoryProvider).toggleStar(
              conversationId: row.conversationId!,
              messageId: row.id,
            );
      }
      // Let any other star listener (e.g. a chat holding the same
      // message) refresh too.
      ref.read(starredVersionProvider.notifier).state++;
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _serverItems = removedServer;
        _aiItems = removedAi;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not unstar: ${e.toString()}')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final bool isArabic =
        Localizations.localeOf(context).languageCode == 'ar';
    final List<_HubRow> rows = _rows;
    // Live update (item 46): a star toggled in a chat or the AI chat
    // bumps [starredVersionProvider]; the hub reloads silently so the
    // row appears / disappears without a manual refresh.
    ref.listen<int>(starredVersionProvider, (_, __) {
      if (mounted) unawaited(_load(reset: true, silent: true));
    });

    return Scaffold(
      appBar: AppBar(title: Text(l10n.starredMessages)),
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
              controller: _searchController,
              onChanged: _onSearchChanged,
              decoration: InputDecoration(
                hintText: l10n.searchStarred,
                prefixIcon: const Icon(Icons.search),
              ),
            ),
          ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _error != null
                    ? ListView(
                        children: <Widget>[
                          const SizedBox(height: 64),
                          Icon(
                            Icons.error_outline,
                            size: 48,
                            color: Theme.of(context).colorScheme.error,
                          ),
                          const SizedBox(height: 16),
                          Padding(
                            padding:
                                const EdgeInsets.symmetric(horizontal: 32),
                            child: Text(
                              _error!,
                              textAlign: TextAlign.center,
                            ),
                          ),
                          const SizedBox(height: 16),
                          Center(
                            child: FilledButton(
                              onPressed: () => _load(reset: true),
                              child: Text(l10n.retry),
                            ),
                          ),
                        ],
                      )
                    : rows.isEmpty
                        ? RefreshIndicator(
                            onRefresh: () => _load(reset: true),
                            child: ListView(
                              children: <Widget>[
                                const SizedBox(height: 64),
                                EmptyState(
                                  icon: Icons.star_border_outlined,
                                  title: l10n.starredEmpty,
                                  subtitle: l10n.starredEmptyHint,
                                ),
                              ],
                            ),
                          )
                        : RefreshIndicator(
                            onRefresh: () => _load(reset: true),
                            child: ListView.builder(
                              controller: _scrollController,
                              itemCount:
                                  rows.length + (_loadingMore ? 1 : 0),
                              itemBuilder:
                                  (BuildContext context, int index) {
                                if (index >= rows.length) {
                                  return const Padding(
                                    padding: EdgeInsets.all(16),
                                    child: Center(
                                      child: CircularProgressIndicator(),
                                    ),
                                  );
                                }
                                final _HubRow row = rows[index];
                                final String title = row.isAi
                                    ? l10n.aiChatLabel
                                    : (row.conversationTitle ??
                                        (isArabic ? 'محادثة' : 'Chat'));
                                // Compact density + theme text tokens
                                // (item 59): rows sit closer together
                                // and read smaller than the old defaults.
                                return ListTile(
                                  dense: true,
                                  visualDensity: VisualDensity.compact,
                                  leading: CircleAvatar(
                                    backgroundColor: BlablaXColors.blue
                                        .withOpacity(0.15),
                                    child: Icon(
                                      row.isAi
                                          ? Icons.auto_awesome_outlined
                                          : Icons.star,
                                      color: row.isAi
                                          ? BlablaXColors.blue
                                          : BlablaXColors.starGold,
                                    ),
                                  ),
                                  title: Text(
                                    title,
                                    overflow: TextOverflow.ellipsis,
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleSmall
                                        ?.copyWith(
                                          fontWeight: FontWeight.w600,
                                        ),
                                  ),
                                  subtitle: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    mainAxisSize: MainAxisSize.min,
                                    children: <Widget>[
                                      if (row.senderName != null &&
                                          row.senderName!.isNotEmpty)
                                        Text(
                                          row.senderName!,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: Theme.of(context)
                                              .textTheme
                                              .bodySmall
                                              ?.copyWith(
                                                fontWeight: FontWeight.w600,
                                                color: BlablaXColors.blue,
                                              ),
                                        ),
                                      Directionality(
                                        textDirection:
                                            detectTextDirection(row.content) ??
                                                Directionality.of(context),
                                        child: Text(
                                          row.content.isEmpty
                                              ? (isArabic
                                                  ? 'رسالة مميزة'
                                                  : 'Starred message')
                                              : row.content,
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: Theme.of(context)
                                              .textTheme
                                              .bodySmall,
                                        ),
                                      ),
                                    ],
                                  ),
                                  trailing: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: <Widget>[
                                      Text(
                                        formatTimeOfDay(row.createdAt),
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodySmall
                                            ?.copyWith(
                                              color: Theme.of(context)
                                                  .colorScheme
                                                  .onSurfaceVariant,
                                            ),
                                      ),
                                      IconButton(
                                        icon: const Icon(
                                          Icons.star,
                                          color: BlablaXColors.starGold,
                                        ),
                                        tooltip: l10n.unstar,
                                        onPressed: () =>
                                            unawaited(_unstar(row)),
                                      ),
                                    ],
                                  ),
                                  onTap: () => _openRow(row),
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
