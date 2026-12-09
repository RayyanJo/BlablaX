import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:blablax/core/errors/app_exceptions.dart';
import 'package:blablax/core/theme/design_tokens.dart';
import 'package:blablax/features/settings/data/block_repository.dart';
import 'package:blablax/l10n/gen/app_localizations.dart';
import 'package:blablax/shared/widgets/premium_widgets.dart';

/// Blocked users (fix round, item 10): the Privacy row in Settings
/// used to show a dead "not available yet" snackbar — the app never
/// called the backend block endpoint. Now it does:
///
/// - Search a user by name/email (`GET /users/search`) and block them
///   (`POST /users/block`); the id is recorded locally only after the
///   server confirms, and the list below reloads.
/// - The list shows the users blocked from this device, resolved via
///   `GET /users/:id/public`.
///
/// Honest limit (no fake button): the backend has NO list-blocked and
/// NO unblock endpoint, so there is no Unblock action here — a local
/// "unblock" would lie while the server-side block stays in force.
/// The note at the bottom says so plainly.
class BlockedUsersScreen extends ConsumerStatefulWidget {
  const BlockedUsersScreen({super.key});

  @override
  ConsumerState<BlockedUsersScreen> createState() =>
      _BlockedUsersScreenState();
}

class _BlockedUsersScreenState extends ConsumerState<BlockedUsersScreen> {
  final TextEditingController _searchController = TextEditingController();

  List<BlockableUser> _blocked = <BlockableUser>[];
  bool _loadingBlocked = true;
  List<BlockableUser> _results = <BlockableUser>[];
  bool _searching = false;
  bool _searched = false;
  bool _blocking = false;

  @override
  void initState() {
    super.initState();
    _loadBlocked();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadBlocked() async {
    setState(() => _loadingBlocked = true);
    final List<String> ids = await BlockedIdsStore.load();
    final List<BlockableUser> users = <BlockableUser>[];
    final BlockRepository repo = ref.read(blockRepositoryProvider);
    for (final String id in ids) {
      try {
        final BlockableUser user = await repo.getPublicProfile(id);
        if (user.id.isNotEmpty) users.add(user);
      } catch (_) {
        // One unresolvable id (deleted user, network blip) must not
        // hide the rest of the list.
      }
    }
    if (!mounted) return;
    setState(() {
      _blocked = users;
      _loadingBlocked = false;
    });
  }

  Future<void> _search() async {
    final String query = _searchController.text;
    if (query.trim().isEmpty) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _searching = true;
      _searched = false;
    });
    try {
      final List<BlockableUser> results =
          await ref.read(blockRepositoryProvider).searchUsers(query);
      if (!mounted) return;
      setState(() {
        _results = results
            .where((BlockableUser u) =>
                !_blocked.any((BlockableUser b) => b.id == u.id))
            .toList();
        _searched = true;
      });
    } on AppException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.message)),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AppLocalizations.of(context).error)),
      );
    } finally {
      if (mounted) setState(() => _searching = false);
    }
  }

  Future<void> _confirmAndBlock(BlockableUser user) async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          title: Text(user.displayName),
          content: Text(l10n.block_confirm),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: Text(l10n.cancel),
            ),
            FilledButton(
              key: const Key('blockConfirmButton'),
              onPressed: () => Navigator.of(context).pop(true),
              child: Text(l10n.block_blockUser),
            ),
          ],
        );
      },
    );
    if (confirmed != true || !mounted) return;
    setState(() => _blocking = true);
    try {
      await ref.read(blockRepositoryProvider).blockUser(user.id);
      // Record locally ONLY after the server confirmed the block.
      await BlockedIdsStore.recordBlocked(user.id);
      if (!mounted) return;
      setState(() {
        _results.removeWhere((BlockableUser u) => u.id == user.id);
        _blocked = <BlockableUser>[..._blocked, user];
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.block_userBlocked)),
      );
    } on AppException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.message)),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.block_blockFailed)),
      );
    } finally {
      if (mounted) setState(() => _blocking = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.block_blockedUsers)),
      body: ListView(
        padding: const EdgeInsets.only(bottom: BlablaXSpace.xxxl),
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(
              BlablaXSpace.screenPadding,
              BlablaXSpace.md,
              BlablaXSpace.screenPadding,
              BlablaXSpace.sm,
            ),
            child: TextField(
              key: const Key('blockSearchField'),
              controller: _searchController,
              textInputAction: TextInputAction.search,
              onSubmitted: (_) => _search(),
              decoration: InputDecoration(
                hintText: l10n.block_searchHint,
                prefixIcon: const Icon(Icons.search),
                suffixIcon: IconButton(
                  key: const Key('blockSearchButton'),
                  icon: const Icon(Icons.arrow_forward),
                  onPressed: _searching ? null : _search,
                ),
                border: const OutlineInputBorder(),
              ),
            ),
          ),
          if (_searching)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 24),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (_searched && _results.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 24),
              child: Center(child: Text(l10n.block_searchEmpty)),
            )
          else
            for (final BlockableUser user in _results)
              ListTile(
                leading: PremiumAvatar(
                  label: user.displayName,
                  imageUrl: user.avatarUrl,
                  radius: 20,
                ),
                title: Text(user.displayName),
                subtitle:
                    user.bio != null && user.bio!.isNotEmpty
                        ? Text(user.bio!)
                        : null,
                trailing: FilledButton(
                  key: Key('blockUserButton-${user.id}'),
                  onPressed: _blocking ? null : () => _confirmAndBlock(user),
                  child: Text(l10n.block_blockUser),
                ),
              ),
          SectionHeader(title: l10n.block_blockedUsers),
          if (_loadingBlocked)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 24),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (_blocked.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 24),
              child: Center(child: Text(l10n.block_empty)),
            )
          else
            for (final BlockableUser user in _blocked)
              ListTile(
                leading: PremiumAvatar(
                  label: user.displayName,
                  imageUrl: user.avatarUrl,
                  radius: 20,
                ),
                title: Text(user.displayName),
                subtitle:
                    user.bio != null && user.bio!.isNotEmpty
                        ? Text(user.bio!)
                        : null,
              ),
          Padding(
            padding: const EdgeInsets.fromLTRB(
              BlablaXSpace.screenPadding,
              BlablaXSpace.md,
              BlablaXSpace.screenPadding,
              BlablaXSpace.sm,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  l10n.block_listNote,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 4),
                Text(
                  l10n.block_unblockUnavailable,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
