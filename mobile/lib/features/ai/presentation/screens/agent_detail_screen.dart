// BlablaX — agent detail screen.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../data/models/ai_models.dart';
import '../providers/ai_provider.dart';

final agentProvider = FutureProvider.family<AiAgent, String>((ref, agentId) async {
  return ref.read(aiRepositoryProvider).getAgent(agentId);
});

class AgentDetailScreen extends ConsumerWidget {
  const AgentDetailScreen({super.key, required this.agentId});

  final String agentId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final agentAsync = ref.watch(agentProvider(agentId));

    return Scaffold(
      appBar: AppBar(title: const Text('Agent')),
      body: agentAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Could not load agent.'),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: () => ref.refresh(agentProvider(agentId)),
                child: const Text('Retry'),
              ),
            ],
          ),
        ),
        data: (agent) => _AgentDetailBody(agent: agent),
      ),
    );
  }
}

class _AgentDetailBody extends ConsumerWidget {
  const _AgentDetailBody({required this.agent});

  final AiAgent agent;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // TODO(auth): system instructions are read-only unless the current
    // user is the owner or an admin. Ownership/admin check must come from
    // the auth/user profile — no local role assumption here.
    const canEdit = false;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Row(
          children: [
            agent.avatarUrl != null
                ? CircleAvatar(
                    radius: 28,
                    backgroundImage: NetworkImage(agent.avatarUrl!),
                  )
                : CircleAvatar(
                    radius: 28,
                    child: Text(agent.name.characters.first),
                  ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(agent.name, style: Theme.of(context).textTheme.titleLarge),
                  Text(agent.description),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        ListTile(
          title: const Text('Model'),
          subtitle: Text(agent.modelId),
        ),
        const Divider(),
        ListTile(
          title: const Text('System instructions'),
          subtitle: Text(agent.systemInstructions),
          trailing: canEdit ? const Icon(Icons.edit) : null,
          onTap: canEdit
              ? () {
                  // TODO: edit system instructions (owner/admin only).
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Edit instructions: Not implemented yet')),
                  );
                }
              : null,
        ),
        const Divider(),
        const Text('Tool permissions', style: TextStyle(fontWeight: FontWeight.bold)),
        if (agent.toolPermissions.isEmpty)
          const Text('No tool permissions granted.')
        else
          for (final permission in agent.toolPermissions)
            ListTile(
              leading: const Icon(Icons.build_outlined),
              title: Text(permission),
            ),
        const Divider(),
        const Text('Activity history', style: TextStyle(fontWeight: FontWeight.bold)),
        // TODO(backend): activity history list from the backend.
        const ListTile(
          title: Text('Activity history is not implemented yet.'),
          subtitle: Text('No activity data is shown until the backend provides it.'),
        ),
        const SizedBox(height: 24),
        Row(
          children: [
            Expanded(
              child: FilledButton.tonal(
                onPressed: () => _toggleEnabled(context, ref),
                child: Text(agent.isEnabled ? 'Disable' : 'Enable'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: OutlinedButton(
                style: OutlinedButton.styleFrom(
                  foregroundColor: Theme.of(context).colorScheme.error,
                ),
                onPressed: () => _confirmDelete(context, ref),
                child: const Text('Delete'),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Future<void> _toggleEnabled(BuildContext context, WidgetRef ref) async {
    try {
      // TODO(backend): confirm PATCH /ai/agents/:id with the AI Gateway spec.
      await ref
          .read(aiRepositoryProvider)
          .updateAgent(agent.copyWith(isEnabled: !agent.isEnabled));
      ref.invalidate(agentsProvider);
      ref.invalidate(agentProvider(agent.id));
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not update agent. Not implemented yet.')),
        );
      }
    }
  }

  Future<void> _confirmDelete(BuildContext context, WidgetRef ref) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete agent?'),
        content: Text('Delete "${agent.name}"? This cannot be undone.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    try {
      // TODO(backend): confirm DELETE /ai/agents/:id with the AI Gateway spec.
      await ref.read(aiRepositoryProvider).deleteAgent(agent.id);
      ref.invalidate(agentsProvider);
      if (context.mounted) context.pop();
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not delete agent. Not implemented yet.')),
        );
      }
    }
  }
}
