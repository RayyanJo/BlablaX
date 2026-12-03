// BlablaX — MyBlablaX hub (the user's-space tab of the 6-tab nav).
//
// Home for the user's own things: Status/Stories, the starred hub and
// the archive (both MOVED here from the Chats list and Settings),
// my media, and the real AI-usage card.
//
// Honesty rules, same as the BlabaX hub: Status is a shell only —
// creating one shows an honest "coming with photo sending" message
// (there is no media upload yet, so no fake stories and no placeholder
// people). My media shows only real media the user actually has; until
// photo/video sending exists that is none, so it shows an honest empty
// state, never sample content. The AI usage card shows the real daily
// usage from GET /ai/usage when it is greater than zero and is omitted
// entirely when unavailable — never invented numbers. There is no
// backup/storage card: no real backup or storage values exist yet, so
// inventing one would be fake.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:blablax/core/theme/design_tokens.dart';
import 'package:blablax/features/ai/presentation/providers/ai_provider.dart';
import 'package:blablax/features/chat/presentation/providers/chat_provider.dart';
import 'package:blablax/l10n/gen/app_localizations.dart';
import 'package:blablax/shared/widgets/premium_widgets.dart';

class MyBlablaXScreen extends ConsumerWidget {
  const MyBlablaXScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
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
          // ---- Status / Stories (24h) — shell only, honest state ----
          SectionHeader(title: l10n.status),
          _HubCard(
            children: <Widget>[
              ListTile(
                dense: true,
                visualDensity: VisualDensity.compact,
                leading: CircleAvatar(
                  backgroundColor: BlablaXColors.blue.withOpacity(0.15),
                  child: const Icon(
                    Icons.add_a_photo_outlined,
                    color: BlablaXColors.blue,
                  ),
                ),
                title: Text(l10n.createStatus),
                subtitle: Text(l10n.statusComingSoonHint),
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
                    SnackBar(content: Text(l10n.statusComingSoon)),
                  );
                },
              ),
            ],
          ),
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
