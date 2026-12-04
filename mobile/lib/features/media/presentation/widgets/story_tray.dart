import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:blablax/core/theme/design_tokens.dart';
import 'package:blablax/features/auth/presentation/providers/auth_provider.dart';
import 'package:blablax/l10n/gen/app_localizations.dart';
import 'package:blablax/shared/widgets/premium_widgets.dart';
import '../../data/stories_repository.dart';
import '../providers/media_providers.dart';
import '../screens/story_viewer_screen.dart';

/// Stories tray for MyBlablaX: the user's own ring first ("Your
/// story" / create), then one ring per user with live stories. Tapping
/// a ring opens the full-screen viewer. The create tile calls
/// [onCreate] — the parent owns picking + uploading. The create tile
/// is always visible, even while the feed loads or has failed, so a
/// feed error never blocks creating a story.
///
/// An empty feed shows the honest empty state, never placeholder
/// people. A loading feed shows a spinner; a failed feed shows the
/// error with a retry button.
class StoryTray extends ConsumerWidget {
  const StoryTray({required this.onCreate, super.key});

  final VoidCallback onCreate;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final AsyncValue<List<StoryFeedGroup>> feedAsync =
        ref.watch(storiesFeedProvider);
    final String? ownId = ref.watch(authProvider).user?.id;

    return SizedBox(
      height: 96,
      child: Row(
        children: <Widget>[
          Padding(
            padding: const EdgeInsetsDirectional.only(
              start: BlablaXSpace.screenPadding,
            ),
            child: _CreateRing(onCreate: onCreate),
          ),
          Expanded(
            child: feedAsync.when(
              loading: () => const Center(
                child: CircularProgressIndicator(),
              ),
              error: (Object error, StackTrace stackTrace) => Padding(
                padding: const EdgeInsets.all(BlablaXSpace.md),
                child: Row(
                  children: <Widget>[
                    Expanded(child: Text(error.toString())),
                    TextButton(
                      onPressed: () =>
                          ref.read(storiesFeedProvider.notifier).refresh(),
                      child: Text(l10n.retry),
                    ),
                  ],
                ),
              ),
              data: (List<StoryFeedGroup> feed) {
                // The signed-in user's own group goes first in the tray.
                final List<StoryFeedGroup> groups =
                    List<StoryFeedGroup>.of(feed);
                if (ownId != null) {
                  groups.sort((StoryFeedGroup a, StoryFeedGroup b) {
                    if (a.userId == ownId && b.userId != ownId) return -1;
                    if (a.userId != ownId && b.userId == ownId) return 1;
                    return 0;
                  });
                }
                if (groups.isEmpty) {
                  return Center(
                    child: Text(
                      l10n.noStories,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                            color: Theme.of(context)
                                .colorScheme
                                .onSurfaceVariant,
                          ),
                    ),
                  );
                }
                return ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsetsDirectional.only(
                    start: BlablaXSpace.md,
                  ),
                  children: <Widget>[
                    ...groups.map((StoryFeedGroup group) {
                      final bool isOwn =
                          ownId != null && group.userId == ownId;
                      return _StoryRing(
                        group: group,
                        label: isOwn ? l10n.yourStory : group.displayName,
                        onTap: () => StoryViewerScreen.open(
                          context,
                          groups: groups,
                          startGroupIndex: groups.indexOf(group),
                          currentUserId: ownId,
                        ),
                      );
                    }),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _CreateRing extends StatelessWidget {
  const _CreateRing({required this.onCreate});

  final VoidCallback onCreate;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    return _RingColumn(
      label: l10n.createStatus,
      onTap: onCreate,
      child: Stack(
        clipBehavior: Clip.none,
        children: <Widget>[
          CircleAvatar(
            radius: 30,
            backgroundColor: BlablaXColors.blue.withOpacity(0.15),
            child: const Icon(
              Icons.add_a_photo_outlined,
              color: BlablaXColors.blue,
            ),
          ),
          PositionedDirectional(
            end: 0,
            bottom: 0,
            child: Container(
              decoration: const BoxDecoration(
                color: BlablaXColors.blue,
                shape: BoxShape.circle,
              ),
              padding: const EdgeInsets.all(2),
              child: const Icon(Icons.add, size: 14, color: Colors.white),
            ),
          ),
        ],
      ),
    );
  }
}

class _StoryRing extends StatelessWidget {
  const _StoryRing({
    required this.group,
    required this.label,
    required this.onTap,
  });

  final StoryFeedGroup group;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final Story? first = group.stories.firstOrNull;
    // The ring shows the user's avatar; the story thumbnail is the
    // fallback when they have no picture.
    final String? image = (group.avatarUrl != null &&
            group.avatarUrl!.isNotEmpty)
        ? group.avatarUrl
        : (first != null && first.mediaUrl.isNotEmpty
            ? first.mediaUrl
            : null);
    return _RingColumn(
      label: label,
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(3),
        decoration: const BoxDecoration(
          shape: BoxShape.circle,
          gradient: LinearGradient(
            colors: <Color>[BlablaXColors.blue, BlablaXColors.teal],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
        child: CircleAvatar(
          radius: 28,
          backgroundColor: Theme.of(context).colorScheme.surface,
          backgroundImage:
              image != null ? CachedNetworkImageProvider(image) : null,
          child: image == null
              ? PremiumAvatar(
                  label: group.displayName,
                  radius: 28,
                )
              : null,
        ),
      ),
    );
  }
}

class _RingColumn extends StatelessWidget {
  const _RingColumn({
    required this.label,
    required this.onTap,
    required this.child,
  });

  final String label;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsetsDirectional.only(end: BlablaXSpace.md),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(BlablaXRadius.pill),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            child,
            const SizedBox(height: 4),
            SizedBox(
              width: 64,
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
