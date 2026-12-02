// BlablaX — agent list screen.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:blablax/core/theme/design_tokens.dart';
import 'package:blablax/shared/widgets/premium_widgets.dart';

import '../../data/models/ai_models.dart';
import '../providers/ai_provider.dart';

/// Built-in agent categories shown as hints in the create dialog.
/// The list itself comes from the backend; these are category labels only,
/// not fake agents.
const _agentCategories = <String>[
  'Personal assistant',
  'Research',
  'Writing',
  'Translation',
  'Coding',
  'Scheduling',
  'Support',
  'Custom',
];

class AgentListScreen extends ConsumerWidget {
  const AgentListScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final agentsAsync = ref.watch(agentsProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('AI Agents')),
      body: agentsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Could not load agents.'),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: () => ref.refresh(agentsProvider),
                child: const Text('Retry'),
              ),
            ],
          ),
        ),
        data: (agents) {
          if (agents.isEmpty) {
            return const Center(
              child: Text('No agents yet. Create one to get started.'),
            );
          }
          return ListView.builder(
            padding: const EdgeInsets.symmetric(
              vertical: BlablaXSpace.sm,
            ),
            itemCount: agents.length,
            itemBuilder: (context, index) {
              final agent = agents[index];
              return Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: BlablaXSpace.screenPadding,
                  vertical: BlablaXSpace.xs,
                ),
                child: GlassCard(
                  padding: const EdgeInsets.all(BlablaXSpace.sm),
                  onTap: () => context.push('/agents/${agent.id}'),
                  child: Row(
                    children: <Widget>[
                      PremiumAvatar(
                        label: agent.name,
                        imageUrl: agent.avatarUrl,
                        showRing: agent.isEnabled,
                      ),
                      const SizedBox(width: BlablaXSpace.md),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Row(
                              children: <Widget>[
                                Flexible(
                                  child: Text(
                                    agent.name,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: BlablaXSpace.sm),
                                const AiBadge(),
                              ],
                            ),
                            const SizedBox(height: 2),
                            Text(
                              agent.description,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                      Switch(
                        value: agent.isEnabled,
                        onChanged: (value) =>
                            _toggleAgent(context, ref, agent, value),
                      ),
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
      floatingActionButton: GradientActionButton(
        icon: Icons.add,
        tooltip: 'Create agent',
        onPressed: () => _showCreateAgentDialog(context, ref),
      ),
    );
  }

  Future<void> _toggleAgent(
    BuildContext context,
    WidgetRef ref,
    AiAgent agent,
    bool value,
  ) async {
    try {
      // TODO(backend): confirm PATCH /ai/agents/:id enable/disable with
      // the AI Gateway spec.
      await ref
          .read(aiRepositoryProvider)
          .updateAgent(agent.copyWith(isEnabled: value));
      ref.invalidate(agentsProvider);
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not update agent. Not implemented yet.')),
        );
      }
    }
  }

  void _showCreateAgentDialog(BuildContext context, WidgetRef ref) {
    // TODO: full create-agent form (name, description, system instructions,
    // model, tool permissions) wired to AiRepository.createAgent once the
    // backend spec is final. This is a stub dialog only.
    final nameController = TextEditingController();
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Create agent'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameController,
              decoration: const InputDecoration(labelText: 'Name'),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              decoration: const InputDecoration(labelText: 'Category'),
              items: _agentCategories
                  .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                  .toList(),
              onChanged: (_) {},
            ),
            const SizedBox(height: 12),
            const Text(
              'Full form (instructions, model, tools) — not implemented yet.',
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              Navigator.of(dialogContext).pop();
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Create agent: Not implemented yet')),
              );
            },
            child: const Text('Create'),
          ),
        ],
      ),
    );
  }
}
