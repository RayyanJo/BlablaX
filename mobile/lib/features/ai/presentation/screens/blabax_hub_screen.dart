// BlablaX — BlabaX hub (the AI tab of the 6-tab nav).
//
// Home for everything AI: the AI chat, the agents group, the Agent
// Council rooms and AI image generation are real and open their
// existing screens. Everything else the plan puts here that is NOT
// built yet (group catch-up / summaries, semantic "Ask your chats",
// task assistant, Ask-AI-about-starred, smart replies, translation,
// the AI off-switch) is shown ONLY as a clearly-marked "coming soon"
// row — tapping it shows an honest message, never a fake feature or
// dead button. When in doubt a row is omitted rather than faked.

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:blablax/core/theme/design_tokens.dart';
import 'package:blablax/l10n/gen/app_localizations.dart';
import 'package:blablax/shared/widgets/premium_widgets.dart';

class BlabaxHubScreen extends StatelessWidget {
  const BlabaxHubScreen({super.key});

  void _comingSoon(BuildContext context, {String? message}) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message ?? l10n.comingSoonMessage)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.blabaxAi)),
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
              l10n.blabaxSubtitle,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
            ),
          ),
          SectionHeader(title: l10n.blabaxAi),
          GlassCard(
            margin: const EdgeInsets.symmetric(
              horizontal: BlablaXSpace.screenPadding,
            ),
            padding: EdgeInsets.zero,
            child: Column(
              children: <Widget>[
                ListTile(
                  dense: true,
                  visualDensity: VisualDensity.compact,
                  leading: const Icon(
                    Icons.auto_awesome,
                    color: BlablaXColors.blue,
                  ),
                  title: Text(l10n.aiChat),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => context.push('/ai-chat'),
                ),
                ListTile(
                  dense: true,
                  visualDensity: VisualDensity.compact,
                  leading: const Icon(
                    Icons.group_outlined,
                    color: BlablaXColors.blue,
                  ),
                  title: Text(l10n.agentsGroup),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => context.push('/agents'),
                ),
                ListTile(
                  dense: true,
                  visualDensity: VisualDensity.compact,
                  leading: const Icon(
                    Icons.forum_outlined,
                    color: BlablaXColors.blue,
                  ),
                  title: Text(l10n.agentCouncil),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => context.push('/council'),
                ),
                ListTile(
                  dense: true,
                  visualDensity: VisualDensity.compact,
                  leading: const Icon(
                    Icons.image_outlined,
                    color: BlablaXColors.blue,
                  ),
                  title: Text(l10n.imageGeneration),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => context.push('/ai-image'),
                ),
              ],
            ),
          ),
          SectionHeader(title: l10n.memoryTitle),
          Padding(
            padding: const EdgeInsets.fromLTRB(
              BlablaXSpace.screenPadding,
              0,
              BlablaXSpace.screenPadding,
              BlablaXSpace.sm,
            ),
            child: Text(
              l10n.memorySubtitle,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
            ),
          ),
          GlassCard(
            margin: const EdgeInsets.symmetric(
              horizontal: BlablaXSpace.screenPadding,
            ),
            padding: EdgeInsets.zero,
            child: Column(
              children: <Widget>[
                ListTile(
                  dense: true,
                  visualDensity: VisualDensity.compact,
                  leading: const Icon(
                    Icons.file_upload_outlined,
                    color: BlablaXColors.blue,
                  ),
                  title: Text(l10n.importWhatsApp),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => context.push('/memory/import'),
                ),
                ListTile(
                  dense: true,
                  visualDensity: VisualDensity.compact,
                  leading: const Icon(
                    Icons.question_answer_outlined,
                    color: BlablaXColors.blue,
                  ),
                  title: Text(l10n.askYourChats),
                  trailing: const Icon(Icons.chevron_right),
                  // Ask needs an import (or a conversation) to ask
                  // about: the import list is the picker — every row
                  // there opens Ask for that import.
                  onTap: () => context.push('/memory/import'),
                ),
              ],
            ),
          ),
          SectionHeader(title: l10n.comingSoon),
          GlassCard(
            margin: const EdgeInsets.symmetric(
              horizontal: BlablaXSpace.screenPadding,
            ),
            padding: EdgeInsets.zero,
            child: Column(
              children: <Widget>[
                for (final (String title, String message) in <(String, String)>[
                  (l10n.groupSummaries, l10n.comingSoonMessage),
                  (l10n.taskAssistant, l10n.comingSoonMessage),
                  (l10n.askAiAboutStarred, l10n.comingSoonMessage),
                  (l10n.smartReplies, l10n.comingSoonMessage),
                  (l10n.translation, l10n.comingSoonMessage),
                  (l10n.aiOffSwitch, l10n.comingSoonMessage),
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
                    onTap: () => _comingSoon(context, message: message),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
