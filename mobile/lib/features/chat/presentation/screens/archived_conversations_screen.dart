import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:blablax/core/errors/app_exceptions.dart';
import 'package:blablax/core/utils/text_direction.dart';
import 'package:blablax/core/utils/time_format.dart';
import 'package:blablax/l10n/gen/app_localizations.dart';
import 'package:blablax/shared/widgets/empty_state.dart';
import 'package:blablax/shared/widgets/premium_widgets.dart';
import '../../data/models/message.dart';
import '../providers/chat_provider.dart';

/// Archived conversations (`/archived`): the same tile style as the
/// main chats list, but every tile offers Unarchive and never shows an
/// unread badge (archived chats receive no badge — the backend excludes
/// them from the main list, and this screen renders none either).
/// Tap a tile to open the chat; unarchiving removes it here and puts
/// it back in the main list.
class ArchivedConversationsScreen extends ConsumerWidget {
  const ArchivedConversationsScreen({super.key});

  String _timeLabel(DateTime updatedAt) {
    final DateTime now = DateTime.now();
    final Duration diff = now.difference(updatedAt);
    if (diff.inDays == 0) {
      // Local time, not server (UTC) time.
      return formatTimeOfDay(updatedAt);
    }
    if (diff.inDays < 7) {
      const List<String> days = <String>[
        'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun',
      ];
      return days[updatedAt.weekday - 1];
    }
    return '${updatedAt.day}/${updatedAt.month}/${updatedAt.year}';
  }

  Future<void> _unarchive(
    WidgetRef ref,
    BuildContext context,
    Conversation conversation,
  ) async {
    try {
      await ref
          .read(conversationsProvider.notifier)
          .setArchived(conversation.id, false);
      ref
          .read(archivedConversationsProvider.notifier)
          .removeLocal(conversation.id);
    } on AppException catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.message)),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final AsyncValue<List<Conversation>> archivedAsync =
        ref.watch(archivedConversationsProvider);

    return Scaffold(
      appBar: AppBar(title: Text(l10n.archived)),
      body: RefreshIndicator(
        onRefresh: () =>
            ref.read(archivedConversationsProvider.notifier).refresh(),
        child: archivedAsync.when(
          loading: () => ListView.builder(
            itemCount: 6,
            itemBuilder: (BuildContext context, int index) {
              return const ListTile(
                leading: CircleAvatar(),
                title: Text('…'),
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
                  'Could not load archived chats.\n${error.toString()}',
                  textAlign: TextAlign.center,
                ),
              ),
              const SizedBox(height: 16),
              Center(
                child: FilledButton(
                  onPressed: () => ref
                      .read(archivedConversationsProvider.notifier)
                      .refresh(),
                  child: Text(l10n.retry),
                ),
              ),
            ],
          ),
          data: (List<Conversation> conversations) {
            if (conversations.isEmpty) {
              return ListView(
                children: <Widget>[
                  const SizedBox(height: 64),
                  EmptyState(
                    icon: Icons.archive_outlined,
                    title: l10n.archivedEmpty,
                    subtitle: l10n.archivedEmptyHint,
                  ),
                ],
              );
            }
            return ListView.builder(
              itemCount: conversations.length,
              itemBuilder: (BuildContext context, int index) {
                final Conversation conversation = conversations[index];
                final Message? last = conversation.lastMessage;
                final String title = conversation.title.isEmpty
                    ? 'Conversation'
                    : conversation.title;
                // Compact density + theme text tokens (item 59): same
                // tile rhythm as the chats list and the starred hub.
                return ListTile(
                  dense: true,
                  visualDensity: VisualDensity.compact,
                  leading: PremiumAvatar(
                    label: title,
                    imageUrl: conversation.avatarUrl,
                  ),
                  title: Text(
                    title,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context)
                        .textTheme
                        .titleSmall
                        ?.copyWith(fontWeight: FontWeight.w600),
                  ),
                  subtitle: Directionality(
                    textDirection: detectTextDirection(last?.text) ??
                        Directionality.of(context),
                    child: Text(
                      last?.text ?? 'No messages yet',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Text(
                        _timeLabel(conversation.updatedAt),
                        style:
                            Theme.of(context).textTheme.bodySmall?.copyWith(
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onSurfaceVariant,
                                ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.unarchive_outlined),
                        tooltip: l10n.unarchive,
                        onPressed: () =>
                            _unarchive(ref, context, conversation),
                      ),
                    ],
                  ),
                  onTap: () => context.push('/chat/${conversation.id}'),
                );
              },
            );
          },
        ),
      ),
    );
  }
}
