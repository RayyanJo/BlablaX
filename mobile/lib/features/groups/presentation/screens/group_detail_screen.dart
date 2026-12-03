import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:blablax/core/errors/app_exceptions.dart';
import '../../../chat/data/models/message.dart';
import '../../../chat/presentation/providers/chat_provider.dart';

/// Group detail: members, add/remove member, mute and leave.
///
/// Backend support today (`backend/src/conversations/`):
/// - `POST /conversations/:id/participants { userId, role }` adds a member.
/// - There is **no** remove-participant, mute, or leave endpoint in the
///   Phase 1 controllers, and no role/RBAC enforcement beyond the creator
///   being `owner`. Add-member is wired; remove, mute and leave are honest
///   stubs (SnackBar "Not implemented yet") with TODOs below — they must
///   not be presented as working until the backend ships them.
class GroupDetailScreen extends ConsumerStatefulWidget {
  const GroupDetailScreen({required this.groupId, super.key});

  final String groupId;

  @override
  ConsumerState<GroupDetailScreen> createState() => _GroupDetailScreenState();
}

class _GroupDetailScreenState extends ConsumerState<GroupDetailScreen> {
  bool _isMuted = false;

  Future<void> _addMember() async {
    final TextEditingController controller = TextEditingController();
    final String? userId = await showDialog<String>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        title: const Text('Add member'),
        content: TextField(
          controller: controller,
          decoration: const InputDecoration(
            labelText: 'User id',
            hintText: 'Paste a user id',
          ),
          autofocus: true,
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.of(context).pop(controller.text.trim()),
            child: const Text('Add'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (userId == null || userId.isEmpty || !mounted) return;
    try {
      // TODO: the backend add-participant endpoint exists, but there is no
      // RBAC check on it yet — any participant can currently add members.
      // Confirm the intended admin-only rule with the backend spec.
      await ref.read(chatRepositoryProvider).addParticipant(
            conversationId: widget.groupId,
            userId: userId,
          );
      await ref.read(conversationsProvider.notifier).refresh();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Member added.')),
      );
    } on AppException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not add member: ${e.message}')),
      );
    }
  }

  void _removeMember(String userId) {
    // TODO: no backend endpoint removes a participant yet
    // (`DELETE /conversations/:id/participants/:userId` is planned, not
    // implemented) and there is no RBAC rule for who may remove whom.
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Not implemented yet')),
    );
  }

  void _toggleMute() {
    // TODO: mute is local-only UI state until the backend (or a local
    // settings store) provides a mute flag — the backend conversation has
    // no `isMuted` field. Do not present this as a persisted setting.
    setState(() => _isMuted = !_isMuted);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          _isMuted
              ? 'Muted (local only — not saved yet).'
              : 'Unmuted.',
        ),
      ),
    );
  }

  void _leaveGroup() {
    // TODO: no backend leave-group endpoint exists yet. Leaving must also
    // be RBAC-aware (e.g. owner transfer) — confirm with the backend spec.
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Not implemented yet')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final AsyncValue<List<Conversation>> conversationsAsync =
        ref.watch(conversationsProvider);
    final Conversation? group = conversationsAsync.valueOrNull
        ?.where((Conversation c) => c.id == widget.groupId)
        .firstOrNull;

    return Scaffold(
      appBar: AppBar(
        title: Text(group?.title.isEmpty ?? true ? 'Group' : group!.title),
        actions: <Widget>[
          IconButton(
            icon: Icon(
              _isMuted ? Icons.volume_off_outlined : Icons.volume_up_outlined,
            ),
            tooltip: _isMuted ? 'Unmute' : 'Mute',
            onPressed: _toggleMute,
          ),
        ],
      ),
      body: conversationsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (Object error, StackTrace stackTrace) => Center(
          child: Text('Could not load group.\n${error.toString()}'),
        ),
        data: (List<Conversation> conversations) {
          if (group == null) {
            return const Center(child: Text('Group not found.'));
          }
          final List<String> members = group.participantIds;
          return ListView(
            children: <Widget>[
              ListTile(
                leading: CircleAvatar(
                  child: Text(
                    (group.title.isEmpty ? 'G' : group.title[0])
                        .toUpperCase(),
                  ),
                ),
                title: Text(group.title.isEmpty ? 'Group' : group.title),
                subtitle: Text('${members.length} members'),
              ),
              const Divider(),
              ListTile(
                leading: const Icon(Icons.chat_outlined),
                title: const Text('Open chat'),
                onTap: () => context.push('/chat/${group.id}'),
              ),
              ListTile(
                leading: const Icon(Icons.person_add_outlined),
                title: const Text('Add member'),
                onTap: _addMember,
              ),
              const Divider(),
              const Padding(
                padding: EdgeInsets.fromLTRB(16, 8, 16, 4),
                child: Text(
                  'Members',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
              if (members.isEmpty)
                const ListTile(
                  title: Text('No members listed.'),
                ),
              ...members.map(
                (String userId) => ListTile(
                  leading: CircleAvatar(
                    child: Text(
                      userId.isEmpty ? '?' : userId[0].toUpperCase(),
                    ),
                  ),
                  title: Text(userId),
                  trailing: IconButton(
                    icon: const Icon(Icons.person_remove_outlined),
                    tooltip: 'Remove member',
                    onPressed: () => _removeMember(userId),
                  ),
                ),
              ),
              const Divider(),
              ListTile(
                leading: const Icon(Icons.exit_to_app),
                title: const Text('Leave group'),
                onTap: _leaveGroup,
              ),
            ],
          );
        },
      ),
    );
  }
}
