import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:blablax/core/errors/app_exceptions.dart';
import 'package:blablax/core/theme/design_tokens.dart';
import 'package:blablax/features/settings/data/block_repository.dart';
import 'package:blablax/l10n/gen/app_localizations.dart';
import 'package:blablax/shared/widgets/premium_widgets.dart';
import '../../../chat/data/models/message.dart';
import '../../../chat/presentation/providers/chat_provider.dart';

/// Groups list: reuses [conversationsProvider] filtered to group
/// conversations (`Conversation.isGroup`). Group creation calls
/// `POST /conversations` with `type: 'group'` via the chat repository.
class GroupsScreen extends ConsumerStatefulWidget {
  const GroupsScreen({super.key});

  @override
  ConsumerState<GroupsScreen> createState() => _GroupsScreenState();
}

class _GroupsScreenState extends ConsumerState<GroupsScreen> {
  Future<void> _showCreateGroupDialog() async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final _CreateGroupResult? result = await showDialog<_CreateGroupResult>(
      context: context,
      builder: (BuildContext context) => const _CreateGroupDialog(),
    );
    if (result == null || !mounted) return;
    try {
      final Conversation created =
          await ref.read(chatRepositoryProvider).createConversation(
                participantIds: result.memberIds,
                title: result.name,
                isGroup: true,
              );
      await ref.read(conversationsProvider.notifier).refresh();
      if (!mounted) return;
      context.push('/chat/${created.id}');
    } on AppException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.group_createFailed(e.message))),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final AsyncValue<List<Conversation>> conversationsAsync =
        ref.watch(conversationsProvider);
    final AppLocalizations l10n = AppLocalizations.of(context);

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.groups),
        actions: <Widget>[
          IconButton(
            icon: const Icon(Icons.group_add_outlined),
            tooltip: l10n.createGroup,
            onPressed: _showCreateGroupDialog,
          ),
        ],
      ),
      body: Column(
        children: <Widget>[
          // Not built yet (plan §2/§7): polls, communities and the
          // group-migration kit are shown ONLY as clearly-marked
          // "coming soon" rows — tapping one says so honestly, never
          // a fake feature or a dead button.
          Padding(
            padding: const EdgeInsets.fromLTRB(
              BlablaXSpace.screenPadding,
              BlablaXSpace.sm,
              BlablaXSpace.screenPadding,
              BlablaXSpace.sm,
            ),
            child: GlassCard(
              padding: EdgeInsets.zero,
              child: Column(
                children: <Widget>[
                  for (final String title in <String>[
                    l10n.polls,
                    l10n.communities,
                    l10n.groupMigrationKit,
                  ])
                    ListTile(
                      dense: true,
                      visualDensity: VisualDensity.compact,
                      leading: const Icon(
                        Icons.schedule_outlined,
                        color: BlablaXColors.blue,
                      ),
                      title: Text(title),
                      trailing: Chip(
                        label: Text(
                          l10n.comingSoon,
                          style: const TextStyle(fontSize: 11),
                        ),
                        visualDensity: VisualDensity.compact,
                        padding: EdgeInsets.zero,
                      ),
                      onTap: () {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text(l10n.comingSoonMessage)),
                        );
                      },
                    ),
                ],
              ),
            ),
          ),
          Expanded(
            child: conversationsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (Object error, StackTrace stackTrace) => Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Text('${l10n.group_couldNotLoadGroups}\n${error.toString()}'),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: () =>
                    ref.read(conversationsProvider.notifier).refresh(),
                child: Text(l10n.retry),
              ),
            ],
          ),
        ),
        data: (List<Conversation> conversations) {
          final List<Conversation> groups = conversations
              .where((Conversation c) => c.isGroup)
              .toList();
          if (groups.isEmpty) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 32),
                child: Text(
                  l10n.group_noGroupsYet,
                  textAlign: TextAlign.center,
                ),
              ),
            );
          }
          return RefreshIndicator(
            onRefresh: () =>
                ref.read(conversationsProvider.notifier).refresh(),
            child: ListView.builder(
              itemCount: groups.length,
              itemBuilder: (BuildContext context, int index) {
                final Conversation group = groups[index];
                // Same tile as the chats list (item 59: compact density
                // + theme text tokens, so rows sit closer together and
                // read smaller than the old default ListTile sizing).
                return ListTile(
                  dense: true,
                  visualDensity: VisualDensity.compact,
                  leading: PremiumAvatar(
                    label: group.title,
                    imageUrl: group.avatarUrl,
                    radius: 24,
                  ),
                  title: Text(
                    group.title.isEmpty
                        ? l10n.chat_groupFallbackTitle
                        : group.title,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context)
                        .textTheme
                        .titleSmall
                        ?.copyWith(fontWeight: FontWeight.w600),
                  ),
                  subtitle: Text(
                    l10n.group_membersCount(
                      group.participantIds.length.toString(),
                    ),
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  trailing: group.isMuted
                      ? const Icon(Icons.volume_off_outlined)
                      : null,
                  onTap: () => context.push('/groups/${group.id}'),
                );
              },
            ),
          );
        },
            ),
          ),
        ],
      ),
    );
  }
}

class _CreateGroupResult {
  const _CreateGroupResult({required this.name, required this.memberIds});

  final String name;
  final List<String> memberIds;
}

/// Create-group dialog: group name + member selection by searching
/// public users (`GET /users/search`) — no pasted user ids. The
/// backend assigns the creator as `owner` and everyone else as
/// `member`; role changes happen afterwards from the group detail
/// screen (owner only).
class _CreateGroupDialog extends ConsumerStatefulWidget {
  const _CreateGroupDialog();

  @override
  ConsumerState<_CreateGroupDialog> createState() =>
      _CreateGroupDialogState();
}

class _CreateGroupDialogState extends ConsumerState<_CreateGroupDialog> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _searchController = TextEditingController();
  Timer? _debounce;
  List<BlockableUser> _results = <BlockableUser>[];
  bool _searching = false;
  bool _searched = false;
  final List<BlockableUser> _selected = <BlockableUser>[];

  @override
  void dispose() {
    _debounce?.cancel();
    _nameController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _search(String query) async {
    _debounce?.cancel();
    if (query.trim().isEmpty) {
      setState(() {
        _results = <BlockableUser>[];
        _searched = false;
        _searching = false;
      });
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 300), () async {
      setState(() => _searching = true);
      try {
        final List<BlockableUser> found =
            await ref.read(blockRepositoryProvider).searchUsers(query);
        if (!mounted) return;
        final Set<String> selectedIds =
            _selected.map((BlockableUser u) => u.id).toSet();
        setState(() {
          _results = found
              .where((BlockableUser u) => !selectedIds.contains(u.id))
              .toList();
          _searched = true;
        });
      } catch (_) {
        if (!mounted) return;
        setState(() => _results = <BlockableUser>[]);
      } finally {
        if (mounted) setState(() => _searching = false);
      }
    });
  }

  void _select(BlockableUser user) {
    setState(() {
      _selected.add(user);
      _results.removeWhere((BlockableUser u) => u.id == user.id);
      _searchController.clear();
      _searched = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    return AlertDialog(
      title: Text(l10n.createGroup),
      content: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              TextFormField(
                controller: _nameController,
                textInputAction: TextInputAction.next,
                decoration: InputDecoration(
                  labelText: l10n.group_nameLabel,
                ),
                validator: (String? value) {
                  if ((value ?? '').trim().isEmpty) {
                    return l10n.group_nameRequired;
                  }
                  return null;
                },
              ),
              const SizedBox(height: 16),
              TextField(
                key: const Key('createGroupSearchField'),
                controller: _searchController,
                decoration: InputDecoration(
                  labelText: l10n.group_searchUsers,
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: _searching
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : null,
                ),
                onChanged: _search,
              ),
              const SizedBox(height: 8),
              if (!_searched)
                Text(
                  l10n.group_searchToAdd,
                  style: Theme.of(context).textTheme.bodySmall,
                )
              else if (_results.isEmpty && !_searching)
                Text(
                  l10n.group_noUsersFound,
                  style: Theme.of(context).textTheme.bodySmall,
                )
              else
                ..._results.map(
                  (BlockableUser user) => ListTile(
                    dense: true,
                    leading: CircleAvatar(
                      child: Text(
                        user.displayName.isEmpty
                            ? '?'
                            : user.displayName[0].toUpperCase(),
                      ),
                    ),
                    title: Text(
                      user.displayName.isEmpty ? user.id : user.displayName,
                    ),
                    subtitle: user.bio == null || user.bio!.isEmpty
                        ? null
                        : Text(user.bio!),
                    trailing: const Icon(Icons.add),
                    onTap: () => _select(user),
                  ),
                ),
              if (_selected.isNotEmpty) ...<Widget>[
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children: _selected
                      .map(
                        (BlockableUser user) => Chip(
                          label: Text(
                            user.displayName.isEmpty
                                ? user.id
                                : user.displayName,
                            overflow: TextOverflow.ellipsis,
                          ),
                          onDeleted: () {
                            setState(() => _selected.remove(user));
                          },
                        ),
                      )
                      .toList(),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.cancel),
        ),
        FilledButton(
          onPressed: () {
            if (!_formKey.currentState!.validate()) return;
            if (_selected.isEmpty) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(l10n.group_addAtLeastOne),
                ),
              );
              return;
            }
            Navigator.of(context).pop(
              _CreateGroupResult(
                name: _nameController.text.trim(),
                memberIds:
                    _selected.map((BlockableUser u) => u.id).toList(),
              ),
            );
          },
          child: Text(l10n.createGroup),
        ),
      ],
    );
  }
}
