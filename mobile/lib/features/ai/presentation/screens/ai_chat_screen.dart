// BlablaX — AI chat screen.
//
// Must NOT fake AI replies: if the repository/stream is unavailable, the
// UI shows an error state, never a canned fake answer.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:blablax/core/theme/design_tokens.dart';
import 'package:blablax/shared/widgets/premium_widgets.dart';

import '../../data/models/ai_models.dart';
import '../providers/ai_provider.dart';
import '../widgets/model_selector.dart';

class AiChatScreen extends ConsumerStatefulWidget {
  const AiChatScreen({super.key, this.agentId});

  final String? agentId;

  @override
  ConsumerState<AiChatScreen> createState() => _AiChatScreenState();
}

class _AiChatScreenState extends ConsumerState<AiChatScreen> {
  final _controller = TextEditingController();
  final _scrollController = ScrollController();

  @override
  void dispose() {
    _controller.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final messages = ref.watch(aiChatProvider);
    final modelsAsync = ref.watch(modelsProvider);
    final selectedModelId = ref.watch(selectedModelIdProvider);
    final usageAsync = ref.watch(usageProvider);

    final models = modelsAsync.valueOrNull ?? const <AiModel>[];
    final effectiveModelId = selectedModelId ??
        (models.isNotEmpty ? models.first.id : null);

    return Scaffold(
      appBar: AppBar(
        title: ModelSelector(
          selectedModelId: effectiveModelId,
          onChanged: (id) =>
              ref.read(selectedModelIdProvider.notifier).state = id,
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.add_comment_outlined),
            tooltip: 'New chat',
            onPressed: () {
              ref.read(aiChatProvider.notifier).newChat();
              _controller.clear();
            },
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: modelsAsync.when(
              loading: () =>
                  const Center(child: CircularProgressIndicator()),
              error: (error, _) => _ErrorState(
                message: 'Could not load models. Check your connection and try again.',
                onRetry: () => ref.refresh(modelsProvider),
              ),
              data: (_) {
                if (messages.isEmpty) {
                  return const Center(
                    child: Text('Ask BlablaX AI anything to get started.'),
                  );
                }
                return ListView.builder(
                  controller: _scrollController,
                  padding: const EdgeInsets.all(16),
                  itemCount: messages.length,
                  itemBuilder: (context, index) =>
                      _MessageBubble(message: messages[index]),
                );
              },
            ),
          ),
          // Token-usage footer. The stream reports no usage, so this
          // reads GET /ai/usage and is refreshed after each send (see
          // onSend). While no usage has been recorded yet the counter
          // is hidden — "0 / 0 tokens" is a backend-shaped default,
          // not a real measurement.
          usageAsync.when(
            loading: () => const SizedBox.shrink(),
            error: (_, __) => const Padding(
              padding: EdgeInsets.symmetric(vertical: 4),
              child: Text(
                'Usage unavailable',
                style: TextStyle(fontSize: 12),
              ),
            ),
            data: (usage) {
              if (usage.tokensUsed <= 0) return const SizedBox.shrink();
              final String count = usage.quota > 0
                  ? '${usage.tokensUsed} / ${usage.quota} tokens'
                  : '${usage.tokensUsed} tokens';
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Text(
                  '$count'
                  ' · est. \$${usage.costEstimate.toStringAsFixed(2)}',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              );
            },
          ),
          _InputBar(
            controller: _controller,
            enabled: effectiveModelId != null,
            onSend: () async {
              final modelId = effectiveModelId;
              if (modelId == null) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('No model selected yet.')),
                );
                return;
              }
              final text = _controller.text;
              _controller.clear();
              await ref.read(aiChatProvider.notifier).sendMessage(
                    content: text,
                    modelId: modelId,
                    agentId: widget.agentId,
                  );
              // The stream reports no usage, so refresh the usage
              // footer after a reply so a successful message updates
              // the counter instead of it staying at "0 / 0".
              ref.invalidate(usageProvider);
            },
          ),
        ],
      ),
    );
  }
}

class _MessageBubble extends StatelessWidget {
  const _MessageBubble({required this.message});

  final AiChatMessage message;

  @override
  Widget build(BuildContext context) {
    final isUser = message.role == AiMessageRole.user;
    final alignment =
        isUser ? CrossAxisAlignment.end : CrossAxisAlignment.start;
    final bool isDark = Theme.of(context).brightness == Brightness.dark;

    return Column(
      crossAxisAlignment: alignment,
      children: [
        if (!isUser)
          const Padding(
            padding: EdgeInsets.only(bottom: 4),
            child: AiBadge(),
          ),
        Container(
          margin: const EdgeInsets.symmetric(vertical: 4),
          padding: const EdgeInsets.symmetric(
            vertical: 10,
            horizontal: 14,
          ),
          decoration: BoxDecoration(
            gradient: isUser ? BlablaXColors.brandGradient : null,
            color: isUser
                ? null
                : (isDark
                    ? BlablaXColors.aiBubbleDark
                    : BlablaXColors.aiBubbleLight),
            borderRadius: BlablaXRadius.bubbleRadius(isMine: isUser),
            boxShadow: BlablaXShadows.card(isDark: isDark),
            border: isUser
                ? null
                : Border.all(
                    color: BlablaXColors.teal.withOpacity(0.35),
                  ),
          ),
          child: DefaultTextStyle(
            style: TextStyle(
              color: isUser
                  ? Colors.white
                  : Theme.of(context).colorScheme.onSurface,
            ),
            child: message.hasError
                ? Text(
                    Localizations.localeOf(context).languageCode == 'ar'
                        ? 'تعذّر تحميل رد الذكاء الاصطناعي — تحقق من الاتصال وحاول مجدداً.'
                        : 'Something went wrong. The AI reply could not be loaded — please try again.',
                  )
                : Text(
                    message.isStreaming && message.content.isEmpty
                        ? 'Thinking…'
                        : message.content,
                  ),
          ),
        ),
        if (message.isStreaming)
          const Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 12,
                height: 12,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
              SizedBox(width: 6),
              // Blinking-cursor stand-in: a small pulsing dot via progress
              // indicator above; content grows as chunks arrive.
              Text('▍', style: TextStyle(fontSize: 12)),
            ],
          ),
      ],
    );
  }
}

class _InputBar extends StatelessWidget {
  const _InputBar({
    required this.controller,
    required this.enabled,
    required this.onSend,
  });

  final TextEditingController controller;
  final bool enabled;
  final VoidCallback onSend;

  @override
  Widget build(BuildContext context) {
    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          BlablaXSpace.md,
          BlablaXSpace.xs,
          BlablaXSpace.md,
          BlablaXSpace.sm,
        ),
        child: Row(
          children: [
            Expanded(
              child: Container(
                decoration: BoxDecoration(
                  color: (isDark
                          ? BlablaXColors.surfaceElevatedDark
                          : BlablaXColors.surfaceLight)
                      .withOpacity(0.9),
                  borderRadius: BlablaXRadius.pillRadius,
                  border: Border.all(
                    color: Theme.of(context).colorScheme.outlineVariant,
                  ),
                  boxShadow: BlablaXShadows.card(isDark: isDark),
                ),
                child: TextField(
                  controller: controller,
                  enabled: enabled,
                  decoration: const InputDecoration(
                    hintText: 'Message BlablaX AI…',
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    contentPadding: EdgeInsets.symmetric(
                      horizontal: BlablaXSpace.xl,
                      vertical: BlablaXSpace.md,
                    ),
                  ),
                  minLines: 1,
                  maxLines: 5,
                  onSubmitted: (_) => onSend(),
                ),
              ),
            ),
            const SizedBox(width: BlablaXSpace.sm),
            GradientActionButton(
              icon: Icons.send_rounded,
              tooltip: 'Send',
              size: 52,
              onPressed: enabled ? onSend : null,
            ),
          ],
        ),
      ),
    );
  }
}

class _ErrorState extends StatelessWidget {
  const _ErrorState({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline, size: 48),
            const SizedBox(height: 12),
            Text(message, textAlign: TextAlign.center),
            const SizedBox(height: 12),
            FilledButton(onPressed: onRetry, child: const Text('Retry')),
          ],
        ),
      ),
    );
  }
}
