import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:blablax/core/errors/app_exceptions.dart';
import 'package:blablax/core/theme/design_tokens.dart';
import 'package:blablax/features/auth/presentation/providers/auth_provider.dart';
import 'package:blablax/features/media/presentation/providers/media_providers.dart';
import 'package:blablax/features/media/presentation/widgets/media_pick_sheet.dart';
import 'package:blablax/features/memory/presentation/providers/memory_providers.dart';
import 'package:blablax/features/memory/presentation/widgets/guest_link_sheet.dart';
import 'package:blablax/features/settings/data/block_repository.dart';
import 'package:blablax/l10n/gen/app_localizations.dart';
import 'package:blablax/shared/widgets/premium_widgets.dart';
import '../../../chat/data/models/message.dart';
import '../../../chat/presentation/providers/chat_provider.dart';

/// Group detail: members, add/remove member, roles, mute and leave.
///
/// Backend support (`backend/src/conversations/`):
/// - `POST /conversations/:id/participants { userId, role }` adds a
///   member (owner/admin only; only the owner may grant 'admin').
/// - `DELETE /conversations/:id/participants/:userId` removes a member
///   (owner only; the owner cannot be removed).
/// - `PATCH /conversations/:id/participants/:userId/role` changes a
///   role (owner only, 'member' | 'admin').
/// - `DELETE /conversations/:id/participants/me` leaves (any member;
///   ownership transfers to the earliest-joined admin, else member).
/// - `PATCH /conversations/:id/mute` persists the caller's mute flag
///   (migration 012); the list/get payloads carry it back as `muted`,
///   which [Conversation.fromJson] reads into [Conversation.isMuted].
///
/// The UI hides what the server would reject with 403 (remove / role
/// controls only for the owner), but the server is the authority —
/// every call still surfaces its 403 as an honest error.
class GroupDetailScreen extends ConsumerStatefulWidget {
  const GroupDetailScreen({required this.groupId, super.key});

  final String groupId;

  @override
  ConsumerState<GroupDetailScreen> createState() => _GroupDetailScreenState();
}

class _GroupDetailScreenState extends ConsumerState<GroupDetailScreen> {
  bool _uploadingPhoto = false;
  bool _memberActionBusy = false;

  String get _selfId => ref.read(authProvider).user?.id ?? '';

  void _snack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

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

  /// Adds a member by searching users (`GET /users/search`) instead of
  /// pasting a raw user id. The server enforces owner/admin-only; a
  /// 403 surfaces as an honest error instead of a fake success.
  Future<void> _addMember(Conversation group) async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final BlockableUser? picked = await showDialog<BlockableUser>(
      context: context,
      builder: (BuildContext context) => _AddMemberDialog(
        excludeIds: <String>{...group.participantIds, _selfId},
      ),
    );
    if (picked == null || !mounted) return;
    try {
      await ref.read(chatRepositoryProvider).addParticipant(
            conversationId: widget.groupId,
            userId: picked.id,
          );
      await ref.read(conversationsProvider.notifier).refresh();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.group_memberAdded)),
      );
    } on AppException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.group_addMemberFailed(e.message))),
      );
    }
  }

  /// Removes a member (owner only, confirmed first). The owner and
  /// the caller themselves are never offered this action — the owner
  /// cannot be removed, and leaving is the way out for oneself.
  Future<void> _removeMember(Conversation group, String userId) async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    if (group.roleOf(_selfId) != 'owner') {
      _snack(l10n.group_onlyOwnerCanManage);
      return;
    }
    if (group.roleOf(userId) == 'owner' || userId == _selfId) return;
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        content: Text(l10n.group_removeMemberConfirm),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(l10n.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(
              l10n.group_removeMember,
              style: TextStyle(
                color: Theme.of(context).colorScheme.error,
              ),
            ),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _memberActionBusy = true);
    try {
      await ref.read(chatRepositoryProvider).removeParticipant(
            conversationId: widget.groupId,
            userId: userId,
          );
      await ref.read(conversationsProvider.notifier).refresh();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.group_memberRemoved)),
      );
    } on AppException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.group_couldNotRemove(e.message))),
      );
    } finally {
      if (mounted) setState(() => _memberActionBusy = false);
    }
  }

  /// Changes a member's role between 'member' and 'admin' (owner
  /// only). 'owner' is not grantable — ownership moves only when the
  /// owner leaves (server rule).
  Future<void> _changeRole(
    Conversation group,
    String userId,
    String newRole,
  ) async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    if (group.roleOf(_selfId) != 'owner') {
      _snack(l10n.group_onlyOwnerCanManage);
      return;
    }
    if (group.roleOf(userId) == 'owner' || userId == _selfId) return;
    setState(() => _memberActionBusy = true);
    try {
      await ref.read(chatRepositoryProvider).setParticipantRole(
            conversationId: widget.groupId,
            userId: userId,
            role: newRole,
          );
      await ref.read(conversationsProvider.notifier).refresh();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.group_roleUpdated)),
      );
    } on AppException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.group_couldNotChangeRole(e.message))),
      );
    } finally {
      if (mounted) setState(() => _memberActionBusy = false);
    }
  }

  /// Toggles mute through the server (`PATCH /conversations/:id/mute`
  /// via the notifier, which updates the list from the
  /// server-confirmed flag). The state comes from
  /// [Conversation.isMuted] — restored from the server on every list
  /// fetch — never from a local-only toggle.
  Future<void> _toggleMute(Conversation group) async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final bool next = !group.isMuted;
    try {
      await ref
          .read(conversationsProvider.notifier)
          .setMuted(group.id, next);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(next ? l10n.group_muted : l10n.group_unmuted),
        ),
      );
    } on AppException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.group_couldNotMute(e.message))),
      );
    }
  }

  /// Leaves the group (any member may leave; the owner leaving
  /// transfers ownership server-side). Confirmed first; after leaving
  /// the screen pops back to the groups list.
  Future<void> _leaveGroup() async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        content: Text(l10n.chat_leaveGroupConfirm),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(l10n.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(
              l10n.chat_leaveGroup,
              style: TextStyle(
                color: Theme.of(context).colorScheme.error,
              ),
            ),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await ref
          .read(conversationsProvider.notifier)
          .leaveConversation(widget.groupId);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.chat_leftGroup)),
      );
      context.pop();
    } on AppException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.group_couldNotLeave(e.message))),
      );
    }
  }

  String _roleLabel(AppLocalizations l10n, String role) {
    return switch (role) {
      'owner' => l10n.group_roleOwner,
      'admin' => l10n.group_roleAdmin,
      _ => l10n.group_roleMember,
    };
  }

  @override
  Widget build(BuildContext context) {
    final AsyncValue<List<Conversation>> conversationsAsync =
        ref.watch(conversationsProvider);
    final Conversation? group = conversationsAsync.valueOrNull
        ?.where((Conversation c) => c.id == widget.groupId)
        .firstOrNull;
    final AppLocalizations l10n = AppLocalizations.of(context);
    final bool isMuted = group?.isMuted ?? false;
    final bool iAmOwner =
        group != null && group.roleOf(_selfId) == 'owner';

    return Scaffold(
      appBar: AppBar(
        // Explicit theme colour (fix round 2026-12-09, item 5):
        // the group name must stay readable in light mode — it
        // must never inherit a light colour from an ancestor.
        // (Size/weight still come from the AppBar theme.)
        title: Text(
          group?.title.isEmpty ?? true ? l10n.chat_groupFallbackTitle : group!.title,
          style: TextStyle(
            color: Theme.of(context).colorScheme.onSurface,
          ),
        ),
        actions: <Widget>[
          IconButton(
            key: const Key('groupMuteButton'),
            icon: Icon(
              isMuted ? Icons.volume_off_outlined : Icons.volume_up_outlined,
            ),
            tooltip: isMuted ? l10n.group_unmute : l10n.group_mute,
            onPressed: group == null ? null : () => _toggleMute(group),
          ),
        ],
      ),
      body: conversationsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (Object error, StackTrace stackTrace) => Center(
          child: Text('${l10n.group_couldNotLoad}\n${error.toString()}'),
        ),
        data: (List<Conversation> conversations) {
          if (group == null) {
            return Center(child: Text(l10n.group_notFound));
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
                  group.title.isEmpty
                      ? l10n.chat_groupFallbackTitle
                      : group.title,
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurface,
                  ),
                ),
                subtitle: Text(
                  l10n.group_membersCount(members.length.toString()),
                ),
              ),
              const Divider(),
              ListTile(
                leading: const Icon(Icons.chat_outlined),
                title: Text(l10n.group_openChat),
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
                title: Text(l10n.group_addMember),
                onTap: () => _addMember(group),
              ),
              const Divider(),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                child: Text(
                  l10n.members,
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
              if (!iAmOwner)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
                  child: Text(
                    l10n.group_onlyOwnerCanManage,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
              if (members.isEmpty)
                ListTile(
                  title: Text(l10n.group_noMembers),
                ),
              ...members.map(
                (String userId) {
                  final String role = group.roleOf(userId);
                  final bool isSelf = userId == _selfId;
                  final bool canManage =
                      iAmOwner && !isSelf && role != 'owner';
                  return ListTile(
                    leading: CircleAvatar(
                      child: Text(
                        userId.isEmpty ? '?' : userId[0].toUpperCase(),
                      ),
                    ),
                    title: Text(
                      isSelf ? l10n.group_you : userId,
                    ),
                    subtitle: Text(_roleLabel(l10n, role)),
                    trailing: canManage
                        ? PopupMenuButton<String>(
                            key: Key('memberActions-$userId'),
                            icon: const Icon(Icons.more_vert),
                            enabled: !_memberActionBusy,
                            onSelected: (String action) {
                              if (action == 'remove') {
                                unawaited(_removeMember(group, userId));
                              } else if (action == 'makeAdmin') {
                                unawaited(
                                  _changeRole(group, userId, 'admin'),
                                );
                              } else if (action == 'removeAdmin') {
                                unawaited(
                                  _changeRole(group, userId, 'member'),
                                );
                              }
                            },
                            itemBuilder: (BuildContext context) =>
                                <PopupMenuEntry<String>>[
                              if (role == 'admin')
                                PopupMenuItem<String>(
                                  value: 'removeAdmin',
                                  child: Text(l10n.group_removeAdmin),
                                )
                              else
                                PopupMenuItem<String>(
                                  value: 'makeAdmin',
                                  child: Text(l10n.group_makeAdmin),
                                ),
                              PopupMenuItem<String>(
                                value: 'remove',
                                child: Text(
                                  l10n.group_removeMember,
                                  style: TextStyle(
                                    color: Theme.of(context)
                                        .colorScheme
                                        .error,
                                  ),
                                ),
                              ),
                            ],
                          )
                        : null,
                  );
                },
              ),
              const Divider(),
              ListTile(
                leading: const Icon(Icons.exit_to_app),
                title: Text(l10n.chat_leaveGroup),
                onTap: _leaveGroup,
              ),
            ],
          );
        },
      ),
    );
  }
}

/// Add-member dialog: searches public users (`GET /users/search`)
/// instead of asking for a pasted user id. Typing searches by name or
/// email; tapping a result picks that user. Users already in the group
/// (and the caller) are excluded up front.
class _AddMemberDialog extends ConsumerStatefulWidget {
  const _AddMemberDialog({required this.excludeIds});

  final Set<String> excludeIds;

  @override
  ConsumerState<_AddMemberDialog> createState() => _AddMemberDialogState();
}

class _AddMemberDialogState extends ConsumerState<_AddMemberDialog> {
  final TextEditingController _searchController = TextEditingController();
  Timer? _debounce;
  List<BlockableUser> _results = <BlockableUser>[];
  bool _searching = false;
  bool _searched = false;

  @override
  void dispose() {
    _debounce?.cancel();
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
        final List<BlockableUser> found = await ref
            .read(blockRepositoryProvider)
            .searchUsers(query);
        if (!mounted) return;
        setState(() {
          _results = found
              .where((BlockableUser u) => !widget.excludeIds.contains(u.id))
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

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    return AlertDialog(
      title: Text(l10n.group_addMember),
      content: SizedBox(
        width: double.maxFinite,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            TextField(
              key: const Key('addMemberSearchField'),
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
              autofocus: true,
            ),
            const SizedBox(height: 8),
            Flexible(
              child: _buildResults(l10n),
            ),
          ],
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.cancel),
        ),
      ],
    );
  }

  Widget _buildResults(AppLocalizations l10n) {
    if (!_searched) {
      return Text(
        l10n.group_searchToAdd,
        style: Theme.of(context).textTheme.bodySmall,
      );
    }
    if (_results.isEmpty && !_searching) {
      return Text(
        l10n.group_noUsersFound,
        style: Theme.of(context).textTheme.bodySmall,
      );
    }
    return ListView.builder(
      shrinkWrap: true,
      itemCount: _results.length,
      itemBuilder: (BuildContext context, int index) {
        final BlockableUser user = _results[index];
        return ListTile(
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
          subtitle:
              user.bio == null || user.bio!.isEmpty ? null : Text(user.bio!),
          onTap: () => Navigator.of(context).pop(user),
        );
      },
    );
  }
}
