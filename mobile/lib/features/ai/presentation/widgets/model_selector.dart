// BlablaX — model selector for AI chat.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/models/ai_models.dart';
import '../providers/ai_provider.dart';

/// Dropdown / bottom-sheet listing the available [AiModel]s.
///
/// Shows provider + premium badge. Disabled while models are loading.
class ModelSelector extends ConsumerWidget {
  const ModelSelector({
    super.key,
    required this.selectedModelId,
    required this.onChanged,
  });

  final String? selectedModelId;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final modelsAsync = ref.watch(modelsProvider);

    return modelsAsync.when(
      loading: () => const _DisabledSelector(label: 'Loading models…'),
      error: (error, _) => _DisabledSelector(
        label: 'Models unavailable',
        onTap: () {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Could not load models.')),
          );
        },
      ),
      data: (models) {
        // Fix round 2, item 8b: disabled models (backend
        // `enabled: false` — the dead Gemini models) are never shown:
        // not as the current selection, not in the sheet. A list with
        // no enabled model at all is "no models", not a dead default.
        final List<AiModel> enabled =
            models.where((AiModel m) => m.enabled).toList();
        if (enabled.isEmpty) {
          return const _DisabledSelector(label: 'No models available');
        }
        final selected =
            enabled.where((m) => m.id == selectedModelId).firstOrNull ??
                enabled.first;
        return InkWell(
          onTap: () => _showModelSheet(context, enabled, selected),
          borderRadius: BorderRadius.circular(20),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              border: Border.all(color: Theme.of(context).dividerColor),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: Text(
                    selected.displayName,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                ),
                if (selected.isPremium) ...[
                  const SizedBox(width: 6),
                  const _PremiumBadge(),
                ],
                const SizedBox(width: 4),
                const Icon(Icons.keyboard_arrow_down, size: 18),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _showModelSheet(
    BuildContext context,
    List<AiModel> models,
    AiModel selected,
  ) {
    return showModalBottomSheet<void>(
      context: context,
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            const ListTile(title: Text('Choose a model')),
            for (final model in models)
              ListTile(
                title: Row(
                  children: [
                    Expanded(child: Text(model.displayName)),
                    if (model.isPremium) const _PremiumBadge(),
                  ],
                ),
                subtitle: Text(
                  '${model.provider}'
                  '${model.supportsVision ? ' · Vision' : ''}'
                  '${model.contextWindow > 0 ? ' · ${model.contextWindow} context' : ''}',
                ),
                trailing: model.id == selected.id
                    ? const Icon(Icons.check)
                    : null,
                onTap: () {
                  Navigator.of(context).pop();
                  onChanged(model.id);
                },
              ),
          ],
        ),
      ),
    );
  }
}

class _PremiumBadge extends StatelessWidget {
  const _PremiumBadge();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.primaryContainer,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        'PREMIUM',
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: Theme.of(context).colorScheme.onPrimaryContainer,
            ),
      ),
    );
  }
}

class _DisabledSelector extends StatelessWidget {
  const _DisabledSelector({required this.label, this.onTap});

  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          border: Border.all(color: Theme.of(context).dividerColor),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(label, style: Theme.of(context).textTheme.titleSmall),
            const SizedBox(width: 4),
            const Icon(Icons.keyboard_arrow_down, size: 18),
          ],
        ),
      ),
    );
  }
}
