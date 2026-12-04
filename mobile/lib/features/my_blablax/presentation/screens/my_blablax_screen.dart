// BlablaX — MyBlablaX hub (the user's-space tab of the 6-tab nav).
//
// Home for the user's own things: Status/Stories (batch B — real:
// create from camera/gallery, 24h expiry enforced server-side, tray
// + full-screen viewer, own stories deletable), the starred hub and
// the archive (both MOVED here from the Chats list and Settings),
// my media, and the real AI-usage card.
//
// Honesty rules, same as the BlabaX hub: My media shows only real
// media the user actually has; until photo/video sending exists that
// is none, so it shows an honest empty state, never sample content.
// The AI usage card shows the real daily usage from GET /ai/usage when
// it is greater than zero and is omitted entirely when unavailable —
// never invented numbers. There is no backup/storage card: no real
// backup or storage values exist yet, so inventing one would be fake.

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:blablax/core/errors/app_exceptions.dart';
import 'package:blablax/core/theme/design_tokens.dart';
import 'package:blablax/features/ai/presentation/providers/ai_provider.dart';
import 'package:blablax/features/chat/presentation/providers/chat_provider.dart';
import 'package:blablax/features/media/data/media_uploader.dart';
import 'package:blablax/features/media/presentation/providers/media_providers.dart';
import 'package:blablax/features/media/presentation/widgets/media_pick_sheet.dart';
import 'package:blablax/features/media/presentation/widgets/story_tray.dart';
import 'package:blablax/l10n/gen/app_localizations.dart';
import 'package:blablax/shared/widgets/premium_widgets.dart';

class MyBlablaXScreen extends ConsumerStatefulWidget {
  const MyBlablaXScreen({super.key});

  @override
  ConsumerState<MyBlablaXScreen> createState() => _MyBlablaXScreenState();
}

class _MyBlablaXScreenState extends ConsumerState<MyBlablaXScreen> {
  bool _creatingStory = false;

  /// Creates a story (batch B): pick a photo/video, optional caption,
  /// upload via the shared uploader, `POST /stories`, then the feed
  /// refreshes so the new ring appears immediately. Failures are
  /// honest snackbars.
  Future<void> _createStory() async {
    if (_creatingStory) return;
    final AppLocalizations l10n = AppLocalizations.of(context);
    final AttachChoice? choice = await showAttachSheet(context);
    if (choice == null || !mounted) return;
    XFile? picked;
    try {
      switch (choice) {
        case AttachChoice.galleryPhoto:
          picked = await ImagePicker().pickImage(
            source: ImageSource.gallery,
          );
        case AttachChoice.galleryVideo:
          picked = await ImagePicker().pickVideo(
            source: ImageSource.gallery,
          );
        case AttachChoice.cameraPhoto:
          picked = await ImagePicker().pickImage(
            source: ImageSource.camera,
          );
        case AttachChoice.cameraVideo:
          picked = await ImagePicker().pickVideo(
            source: ImageSource.camera,
          );
      }
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.pickFailed)),
      );
      return;
    }
    if (picked == null || !mounted) return;
    final File file = File(picked.path);
    try {
      if (await file.length() > kMaxMediaBytes) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l10n.fileTooLarge)),
        );
        return;
      }
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.pickFailed)),
      );
      return;
    }
    final String? caption = await _askCaption();
    if (!mounted) return;
    if (caption == null) return; // Dialog dismissed — do not post.
    setState(() => _creatingStory = true);
    try {
      final String mediaId = (await ref
              .read(mediaUploaderProvider)
              .uploadFile(file))
          .mediaId;
      await ref.read(storiesFeedProvider.notifier).createStory(
            mediaId: mediaId,
            caption: caption.isEmpty ? null : caption,
          );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.storyPosted)),
      );
    } on AppException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.message)),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.uploadFailed)),
      );
    } finally {
      if (mounted) setState(() => _creatingStory = false);
    }
  }

  /// Optional caption dialog: Post with an empty field posts without
  /// a caption; dismissing (back / outside tap) returns null and the
  /// story is NOT posted.
  Future<String?> _askCaption() {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final TextEditingController controller = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        title: Text(l10n.createStatus),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLength: 200,
          decoration: InputDecoration(hintText: l10n.addCaption),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.of(context).pop(controller.text.trim()),
            child: Text(l10n.send),
          ),
        ],
      ),
    ).then((String? value) {
      controller.dispose();
      return value;
    });
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final archivedAsync = ref.watch(archivedConversationsProvider);
    final int? archivedCount = archivedAsync.valueOrNull?.length;
    final usageAsync = ref.watch(usageProvider);

    return Scaffold(
      appBar: AppBar(title: Text(l10n.myBlablaX)),
      body: ListView(
        padding: const EdgeInsets.only(bottom: BlablaXSpace.xxxl),
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(
              BlablaXSpace.screenPadding,
              BlablaXSpace.sm,
              BlablaXSpace.screenPadding,
              BlablaXSpace.sm,
            ),
            child: Text(
              l10n.myBlablaXSubtitle,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
            ),
          ),
          // ---- Status / Stories (24h) — real (batch B) ----
          SectionHeader(title: l10n.status),
          if (_creatingStory)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: BlablaXSpace.sm),
              child: Center(child: CircularProgressIndicator()),
            ),
          StoryTray(onCreate: _createStory),
          // ---- Starred hub + Archive (moved here) ----
          SectionHeader(title: l10n.starredMessages),
          _HubCard(
            children: <Widget>[
              ListTile(
                dense: true,
                visualDensity: VisualDensity.compact,
                leading: CircleAvatar(
                  backgroundColor: BlablaXColors.blue.withOpacity(0.15),
                  child: const Icon(
                    Icons.star,
                    color: BlablaXColors.starGold,
                  ),
                ),
                title: Text(l10n.starredMessages),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.push('/starred'),
              ),
              ListTile(
                dense: true,
                visualDensity: VisualDensity.compact,
                leading: CircleAvatar(
                  backgroundColor: BlablaXColors.blue.withOpacity(0.15),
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
              ),
            ],
          ),
          // ---- My media: real media only, honest empty state ----
          SectionHeader(title: l10n.myMedia),
          _HubCard(
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.all(BlablaXSpace.md),
                child: Row(
                  children: <Widget>[
                    const Icon(
                      Icons.photo_library_outlined,
                      color: BlablaXColors.blue,
                    ),
                    const SizedBox(width: BlablaXSpace.md),
                    Expanded(
                      child: Text(
                        l10n.myMediaEmpty,
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          // ---- AI usage: real values only, omitted when unavailable ----
          usageAsync.when(
            loading: () => const SizedBox.shrink(),
            error: (_, __) => const SizedBox.shrink(),
            data: (usage) {
              final int tokensUsed = usage.tokensUsed;
              if (tokensUsed <= 0) return const SizedBox.shrink();
              final int quota = usage.quota;
              final String count = quota > 0
                  ? '$tokensUsed / $quota tokens'
                  : '$tokensUsed tokens';
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  SectionHeader(title: l10n.aiUsage),
                  _HubCard(
                    children: <Widget>[
                      ListTile(
                        dense: true,
                        visualDensity: VisualDensity.compact,
                        leading: const Icon(
                          Icons.auto_awesome,
                          color: BlablaXColors.blue,
                        ),
                        title: Text(count),
                        subtitle: Text(
                          l10n.blabaxSubtitle,
                        ),
                      ),
                    ],
                  ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

class _HubCard extends StatelessWidget {
  const _HubCard({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        BlablaXSpace.screenPadding,
        0,
        BlablaXSpace.screenPadding,
        BlablaXSpace.sm,
      ),
      child: GlassCard(
        padding: EdgeInsets.zero,
        child: Column(children: children),
      ),
    );
  }
}
