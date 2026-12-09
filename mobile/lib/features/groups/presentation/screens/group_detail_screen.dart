import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:blablax/core/errors/app_exceptions.dart';
import 'package:blablax/core/theme/design_tokens.dart';
import 'package:blablax/features/media/presentation/providers/media_providers.dart';
import 'package:blablax/features/media/presentation/widgets/media_pick_sheet.dart';
import 'package:blablax/features/memory/presentation/providers/memory_providers.dart';
import 'package:blablax/features/memory/presentation/widgets/guest_link_sheet.dart';
import 'package:blablax/l10n/gen/app_localizations.dart';
import 'package:blablax/shared/widgets/premium_widgets.dart';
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
  bool _uploadingPhoto = false;

  /// Changes the group picture (batch B): gallery or camera pick,
  /// upload via the shared uploader, `POST /conversations/:id/avatar`,
  /// then a conversation-list refresh so the new picture shows
  /// everywhere. NOTE: the avatar endpoint path is the batch-B
  /// contract assumption (see ChatRepository.setGroupAvatar) — if the
  /// backend ships a different path this 404s and must be corrected
  /// at integration.
  Future<void> _changeGroupPhoto() async {
    if (_uploadingPhoto) return;
    final AppLocalizations l10n = AppLocalizations.of(context);
    final PhotoChoice? choice = await showPhotoSheet(context);
    if (choice == null || !mounted) return;
    XFile? picked;
    try {
      picked = await ImagePicker().pickImage(
        source: choice == PhotoChoice.camera
            ? ImageSource.camera
            : ImageSource.gallery,
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.pickFailed)),
      );
      return;
    }
    if (picked == null || !mounted) return;
    setState(() => _uploadingPhoto = true);
    try {
      final String mediaId = (await ref
              .read(mediaUploaderProvider)
              .uploadFile(File(picked.path)))
          .mediaId;
      await ref.read(chatRepositoryProvider).setGroupAvatar(
            conversationId: widget.groupId,
            mediaId: mediaId,
          );
      await ref.read(conversationsProvider.notifier).refresh();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.groupPhotoUpdated)),
      );
    } on AppException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.message)),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.photoUpdateFailed)),
      );
    } finally {
      if (mounted) setState(() => _uploadingPhoto = false);
    }
  }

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
        // Explicit theme colour (fix round 2026-12-09, item 5):
        // the group name must stay readable in light mode — it
        // must never inherit a light colour from an ancestor.
        // (Size/weight still come from the AppBar theme.)
        title: Text(
          group?.title.isEmpty ?? true ? 'Group' : group!.title,
          style: TextStyle(
            color: Theme.of(context).colorScheme.onSurface,
          ),
        ),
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
                leading: Stack(
                  clipBehavior: Clip.none,
                  children: <Widget>[
                    PremiumAvatar(
                      label: group.title,
                      imageUrl: group.avatarUrl,
                      radius: 24,
                    ),
                    PositionedDirectional(
                      end: -4,
                      bottom: -4,
                      child: Material(
                        color: BlablaXColors.blue,
                        shape: const CircleBorder(),
                        elevation: 2,
                        child: InkWell(
                          key: const Key('groupPhotoButton'),
                          customBorder: const CircleBorder(),
                          onTap:
                              _uploadingPhoto ? null : _changeGroupPhoto,
                          child: Padding(
                            padding: const EdgeInsets.all(5),
                            child: _uploadingPhoto
                                ? const SizedBox(
                                    width: 12,
                                    height: 12,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : const Icon(
                                    Icons.camera_alt,
                                    size: 12,
                                    color: Colors.white,
                                  ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                // Explicit theme colour (fix round 2026-12-09,
                // item 5): the group name must stay readable in
                // light mode, like the AppBar title above.
                title: Text(
                  group.title.isEmpty ? 'Group' : group.title,
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurface,
                  ),
                ),
                subtitle: Text('${members.length} members'),
              ),
              const Divider(),
              ListTile(
                leading: const Icon(Icons.chat_outlined),
                title: const Text('Open chat'),
                onTap: () => context.push('/chat/${group.id}'),
              ),
              ListTile(
                leading: const Icon(
                  Icons.question_answer_outlined,
                  color: BlablaXColors.blue,
                ),
                title: Text(AppLocalizations.of(context).askConversation),
                onTap: () => context.push(
                  '/memory/ask/${group.id}?source=conversation',
                ),
              ),
              ListTile(
                leading: const Icon(
                  Icons.checklist_outlined,
                  color: BlablaXColors.blue,
                ),
                title: Text(AppLocalizations.of(context).openDecisions),
                onTap: () =>
                    context.push('/memory/decisions/${group.id}'),
              ),
              ListTile(
                leading: const Icon(
                  Icons.link_outlined,
                  color: BlablaXColors.blue,
                ),
                title: Text(AppLocalizations.of(context).shareGuestLink),
                onTap: () => GuestLinkSheet.show(
                  context,
                  conversationId: group.id,
                  repository: ref.read(memoryRepositoryProvider),
                ),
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
