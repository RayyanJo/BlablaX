import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:blablax/core/errors/app_exceptions.dart';
import 'package:blablax/core/theme/design_tokens.dart';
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
        SnackBar(content: Text('Could not create group: ${e.message}')),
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
            tooltip: 'Create group',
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
              Text('Could not load groups.\n${error.toString()}'),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: () =>
                    ref.read(conversationsProvider.notifier).refresh(),
                child: const Text('Retry'),
              ),
            ],
          ),
        ),
        data: (List<Conversation> conversations) {
          final List<Conversation> groups = conversations
              .where((Conversation c) => c.isGroup)
              .toList();
          if (groups.isEmpty) {
            return const Center(
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: 32),
                child: Text(
                  'No groups yet.\nCreate a group to chat with several people at once.',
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
                    group.title.isEmpty ? 'Group' : group.title,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context)
                        .textTheme
                        .titleSmall
                        ?.copyWith(fontWeight: FontWeight.w600),
                  ),
                  subtitle: Text(
                    '${group.participantIds.length} members',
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

/// Create-group dialog: group name + member selection by user id.
/// TODO: member selection is a plain user-id text field for now — there is
/// no contact picker or user-search screen wired in this feature, and the
/// backend has no user-search endpoint in the Phase 1 controllers. Replace
/// it with a real member picker once user search exists. Admin controls
/// (roles, permissions) are not implemented in this flow; the backend
/// assigns the creator as `owner` and everyone else as `member`.
class _CreateGroupDialog extends StatefulWidget {
  const _CreateGroupDialog();

  @override
  State<_CreateGroupDialog> createState() => _CreateGroupDialogState();
}

class _CreateGroupDialogState extends State<_CreateGroupDialog> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _memberIdController = TextEditingController();
  final List<String> _memberIds = <String>[];

  @override
  void dispose() {
    _nameController.dispose();
    _memberIdController.dispose();
    super.dispose();
  }

  void _addMember() {
    final String id = _memberIdController.text.trim();
    if (id.isEmpty || _memberIds.contains(id)) return;
    setState(() {
      _memberIds.add(id);
      _memberIdController.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Create group'),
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
                decoration: const InputDecoration(labelText: 'Group name'),
                validator: (String? value) {
                  if ((value ?? '').trim().isEmpty) {
                    return 'Group name is required.';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 16),
              Row(
                children: <Widget>[
                  Expanded(
                    child: TextField(
                      controller: _memberIdController,
                      decoration: const InputDecoration(
                        labelText: 'Member user id',
                        hintText: 'Paste a user id',
                      ),
                      onSubmitted: (_) => _addMember(),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.add),
                    tooltip: 'Add member',
                    onPressed: _addMember,
                  ),
                ],
              ),
              if (_memberIds.isNotEmpty) ...<Widget>[
                const SizedBox(height: 8),
                ..._memberIds.map(
                  (String id) => Chip(
                    label: Text(id, overflow: TextOverflow.ellipsis),
                    onDeleted: () {
                      setState(() => _memberIds.remove(id));
                    },
                  ),
                ),
              ],
              const SizedBox(height: 8),
              const Text(
                'Admin controls are not available in this flow yet.',
                style: TextStyle(fontSize: 12),
              ),
            ],
          ),
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () {
            if (!_formKey.currentState!.validate()) return;
            if (_memberIds.isEmpty) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('Add at least one member.'),
                ),
              );
              return;
            }
            Navigator.of(context).pop(
              _CreateGroupResult(
                name: _nameController.text.trim(),
                memberIds: List<String>.of(_memberIds),
              ),
            );
          },
          child: const Text('Create'),
        ),
      ],
    );
  }
}
