// BlablaX — AI chat screen.
//
// Must NOT fake AI replies: if the repository/stream is unavailable, the
// UI shows an error state, never a canned fake answer.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:blablax/core/storage/composer_draft_store.dart';
import 'package:blablax/core/theme/design_tokens.dart';
import 'package:blablax/core/utils/markdown_strip.dart';
import 'package:blablax/core/utils/text_direction.dart';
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

class _AiChatScreenState extends ConsumerState<AiChatScreen>
    with WidgetsBindingObserver {
  final _controller = TextEditingController();
  final _scrollController = ScrollController();

  /// Unsent AI input (round 3, item 29): same mechanism as the chat
  /// composer — saved while typing and on leaving, restored on open,
  /// cleared on send.
  final ComposerDraftStore _draftStore = const ComposerDraftStore();
  Timer? _draftSaveTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _controller.addListener(_onInputChanged);
    unawaited(_restoreDraft());
  }

  @override
  void didChangeMetrics() {
    super.didChangeMetrics();
    // Keyboard opened/closed: with the list already near the newest
    // reply, keep it visible above the composer instead of letting the
    // keyboard cover it (round 3, item 33).
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _scrollToBottomIfNear(),
    );
  }

  /// Whether the list is already at (or near) the newest message.
  bool _isNearBottom() {
    if (!_scrollController.hasClients) return false;
    return _scrollController.position.maxScrollExtent -
            _scrollController.offset <=
        150;
  }

  /// Jumps to the newest message. No-op before the list is laid out.
  void _scrollToBottom() {
    if (!_scrollController.hasClients) return;
    _scrollController.jumpTo(
      _scrollController.position.maxScrollExtent,
    );
  }

  /// Keeps the newest reply visible when a message arrives, while
  /// streaming, or when the viewport shrinks — but only while the user
  /// is already near it, so reading older replies is never yanked away.
  void _scrollToBottomIfNear() {
    if (_isNearBottom()) _scrollToBottom();
  }

  /// Draft save (debounced ~0.5 s) + keeps the newest reply visible
  /// while the composer grows as the user types.
  void _onInputChanged() {
    _draftSaveTimer?.cancel();
    _draftSaveTimer = Timer(const Duration(milliseconds: 500), () {
      unawaited(
        _draftStore.save(ComposerDraftStore.aiChatKey, _controller.text),
      );
    });
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _scrollToBottomIfNear(),
    );
  }

  /// Loads the saved AI input draft into the composer (or an empty one
  /// when there is none). Sets the text with the input listener
  /// detached so restoring never re-saves or scrolls spuriously.
  Future<void> _restoreDraft() async {
    final String? draft =
        await _draftStore.load(ComposerDraftStore.aiChatKey);
    if (!mounted) return;
    _controller.removeListener(_onInputChanged);
    _controller.value = TextEditingValue(
      text: draft ?? '',
      selection: TextSelection.collapsed(offset: (draft ?? '').length),
    );
    _controller.addListener(_onInputChanged);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller.removeListener(_onInputChanged);
    _draftSaveTimer?.cancel();
    // Leaving the screen keeps the unsent text for next time.
    unawaited(
      _draftStore.save(ComposerDraftStore.aiChatKey, _controller.text),
    );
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

    // A reply arrives — or grows while streaming: keep the newest reply
    // visible when the user is already near it, so the keyboard /
    // composer never covers it and nobody has to scroll manually.
    // Reading older replies is never yanked away.
    ref.listen<List<AiChatMessage>>(aiChatProvider,
        (List<AiChatMessage>? previous, List<AiChatMessage> next) {
      final bool messageAdded = next.length > (previous?.length ?? 0);
      final bool streamingGrew = previous != null &&
          next.isNotEmpty &&
          previous.isNotEmpty &&
          next.last.id == previous.last.id &&
          next.last.content.length > previous.last.content.length;
      if (messageAdded || streamingGrew) {
        WidgetsBinding.instance.addPostFrameCallback(
          (_) => _scrollToBottomIfNear(),
        );
      }
    });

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
              _draftSaveTimer?.cancel();
              unawaited(_draftStore.clear(ComposerDraftStore.aiChatKey));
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
              // Sent: the draft is gone, and the user's own message (and
              // the reply that follows) must be visible even when the
              // user had scrolled up to read older replies.
              _draftSaveTimer?.cancel();
              unawaited(_draftStore.clear(ComposerDraftStore.aiChatKey));
              WidgetsBinding.instance.addPostFrameCallback(
                (_) => _scrollToBottom(),
              );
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
    // Exactly what is shown on screen: the user's own text as typed,
    // an assistant reply without its Markdown markers. Copying copies
    // this text, never the raw Markdown.
    final String displayText = message.hasError
        ? (Localizations.localeOf(context).languageCode == 'ar'
            ? 'تعذّر تحميل رد الذكاء الاصطناعي — تحقق من الاتصال وحاول مجدداً.'
            : 'Something went wrong. The AI reply could not be loaded — please try again.')
        : (message.isStreaming && message.content.isEmpty
            ? 'Thinking…'
            : isUser
                ? message.content
                : stripMarkdownSymbols(message.content));

    // Long-press anywhere on the bubble copies its text (round 3,
    // item 28); assistant replies also get a visible copy button, so
    // the action is discoverable without knowing the gesture.
    // (Forwarding to another chat is NOT in this round: it needs a
    // conversation / contact picker that does not exist yet.)
    return GestureDetector(
      onLongPress: message.hasError
          ? null
          : () => _copyText(context, displayText),
      child: Column(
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
            // Per-message direction (same rule as the chat bubbles):
            // without it an English question in this Arabic-locale app
            // inherits RTL, and its trailing "?" lands at the far left
            // end of the line instead of next to the last word.
            // Assistant replies are also shown without their Markdown
            // markers (see stripMarkdownSymbols) — the screen renders
            // plain Text, so "**bold**" / "#" / backticks would
            // otherwise show up as literal symbols. The user's own text
            // is shown exactly as typed.
            child: _DirectionalText(displayText),
          ),
        ),
        if (!isUser && !message.hasError)
          IconButton(
            icon: const Icon(Icons.copy_outlined, size: 18),
            tooltip: Localizations.localeOf(context).languageCode == 'ar'
                ? 'نسخ'
                : 'Copy',
            visualDensity: VisualDensity.compact,
            padding: EdgeInsets.zero,
            constraints:
                const BoxConstraints.tightFor(width: 32, height: 32),
            onPressed: () => _copyText(context, displayText),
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
    ),
    );
  }
}

/// Copies [text] to the clipboard and confirms with a snackbar.
Future<void> _copyText(BuildContext context, String text) async {
  await Clipboard.setData(ClipboardData(text: text));
  if (!context.mounted) return;
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Text(
        Localizations.localeOf(context).languageCode == 'ar'
            ? 'تم النسخ'
            : 'Copied',
      ),
      duration: const Duration(seconds: 2),
    ),
  );
}

/// Message text in its own direction: the first strong character decides
/// (Latin => LTR, Arabic/Hebrew => RTL), so an English question in an
/// Arabic-locale app reads left-to-right — and its trailing "?" stays
/// next to the last word instead of landing at the far left end of the
/// line (the round-3 report 26a bug: the AI screen rendered plain [Text]
/// with no direction of its own). Falls back to the ambient direction
/// when the text has no strong character.
class _DirectionalText extends StatelessWidget {
  const _DirectionalText(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection:
          detectTextDirection(text) ?? Directionality.of(context),
      child: Text(text),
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
                // Fixed composer radius + clipping, like the chat
                // composer (round 3, item 32): a height-growing stadium
                // radius makes the text block's corners sit at a
                // different distance from the edge at every height.
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(
                  color: (isDark
                          ? BlablaXColors.surfaceElevatedDark
                          : BlablaXColors.surfaceLight)
                      .withOpacity(0.9),
                  borderRadius: BlablaXRadius.composerRadius,
                  border: Border.all(
                    color: Theme.of(context).colorScheme.outlineVariant,
                  ),
                  boxShadow: BlablaXShadows.card(isDark: isDark),
                ),
                child: TextField(
                  controller: controller,
                  enabled: enabled,
                  textAlignVertical: TextAlignVertical.center,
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
