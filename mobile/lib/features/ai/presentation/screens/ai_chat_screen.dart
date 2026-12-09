// BlablaX — AI chat screen.
//
// Must NOT fake AI replies: if the repository/stream is unavailable, the
// UI shows an error state, never a canned fake answer.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:blablax/core/storage/ai_starred_store.dart';
import 'package:blablax/core/storage/composer_draft_store.dart';
import 'package:blablax/core/storage/forwarded_message_store.dart';
import 'package:blablax/core/theme/design_tokens.dart';
import 'package:blablax/core/utils/markdown_strip.dart';
import 'package:blablax/core/utils/text_direction.dart';
import 'package:blablax/shared/widgets/premium_widgets.dart';
import 'package:blablax/features/settings/data/sound_service.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../../chat/data/models/message.dart';
import '../../../chat/presentation/providers/chat_provider.dart';
import '../../../chat/presentation/widgets/conversation_picker.dart';
import '../../../chat/presentation/widgets/dolphin_widgets.dart';

import '../../data/models/ai_models.dart';
import '../../data/repositories/ai_repository.dart';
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

  /// Message being replied to (round 4, item 38 — Reply): the next
  /// sent message quotes it, and a preview strip above the composer
  /// shows what is being answered until it is sent or cancelled.
  AiChatMessage? _replyTo;

  /// The user's own message being edited (round 4, item 38 — Edit):
  /// its text is prefilled in the composer, and sending resends the
  /// edited prompt (replacing the old prompt and its reply) instead
  /// of appending a new turn.
  AiChatMessage? _editingMessage;

  /// Starred AI message ids (local-only store — AI messages have no
  /// server id). Loaded on open; the bubbles read this set for their
  /// star marker, and the Starred hub reads the store directly.
  final AiStarredStore _starStore = const AiStarredStore();
  Set<String> _starredIds = <String>{};

  /// The chat notifier, captured in [initState]: `ref` cannot be used
  /// in [dispose] ("Cannot use ref after the widget was disposed"),
  /// and dispose is where the dialogue is persisted on exit.
  late final AiChatNotifier _aiChatNotifier;

  /// Whether the open-at-last-message jump (fix round, item 11)
  /// already ran for this screen instance. Once only: the list rebuilds
  /// on every stream chunk, and re-jumping would yank the user away
  /// from where they scrolled to.
  bool _jumpedToBottomOnOpen = false;

  /// Post-frame retries still pending for the open-at-last-message
  /// jump (fix round 2, item 2): the jump used to run exactly once,
  /// right after the history restore — but while the models were still
  /// loading the screen showed a spinner instead of the list, so the
  /// scroll controller had no clients, the jump silently no-opped, and
  /// the flag was already spent: the chat opened at the oldest reply
  /// (Ibrahim's phone test 4). The jump now retries on the next frame
  /// until the list is actually laid out (bounded, so it can never
  /// spin forever), and only then marks itself done.
  int _jumpToBottomAttempts = 0;

  /// Opens at the LAST message (fix round, item 11): this list is a
  /// forward list, so without this it opens at the oldest reply. Runs
  /// once per screen instance and never again, so reading older replies
  /// is never yanked away.
  void _jumpToBottomOnOpen() {
    if (_jumpedToBottomOnOpen) return;
    _tryJumpToBottom();
  }

  void _tryJumpToBottom() {
    if (_jumpedToBottomOnOpen || !mounted) return;
    // No list yet (models still loading, spinner showing): wait for
    // the next frame and try again instead of consuming the jump.
    if (!_scrollController.hasClients) {
      if (_jumpToBottomAttempts < 30) {
        _jumpToBottomAttempts++;
        WidgetsBinding.instance.addPostFrameCallback(
          (_) => _tryJumpToBottom(),
        );
      }
      return;
    }
    _jumpedToBottomOnOpen = true;
    _scrollToBottom();
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _aiChatNotifier = ref.read(aiChatProvider.notifier);
    _controller.addListener(_onInputChanged);
    unawaited(_restoreDraft());
    unawaited(_loadStars());
    // Round 4, item 36: the dialogue is no longer memory-only — the
    // saved conversation is restored on open, so leaving the app
    // (or restarting it) no longer deletes it. The restore is async,
    // so the open-at-last-message jump waits for it (fix round,
    // item 11): without this the screen opens at the oldest reply.
    unawaited(
      _aiChatNotifier.restoreHistory().then((_) {
        if (mounted) _jumpToBottomOnOpen();
      }),
    );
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
    final String? draft = await _draftStore.load(ComposerDraftStore.aiChatKey);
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
    // Round 4, item 36: persist the dialogue now, so a fast exit
    // still keeps it (the provider also saves on every completed turn
    // and debounced while streaming). Uses the notifier captured in
    // initState — `ref` is unusable here (see [_aiChatNotifier]).
    // Best-effort only: a save that fails (or a notifier already
    // disposed with its container) must never crash screen teardown.
    unawaited(() async {
      try {
        await _aiChatNotifier.saveHistoryNow();
      } catch (_) {
        // Persistence is best-effort; the dialogue stays in memory.
      }
    }());
    _controller.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  bool get _isArabic => Localizations.localeOf(context).languageCode == 'ar';

  /// Long-press / swipe action menu (round 4, item 38 — replaces the
  /// round-3 long-press = copy-only behaviour), same ListTile sheet
  /// pattern as the regular chat's long-press menu. No dead items:
  /// Edit is only offered for the user's own messages — it never
  /// appears on an assistant reply. Forward (item 58) sends the text
  /// into another BlablaX conversation via the shared picker — it used
  /// to be the system share sheet.
  /// Error bubbles have no content to act on and get no menu.
  Future<void> _showMessageActions(AiChatMessage message) async {
    if (message.hasError) return;
    final bool isUser = message.role == AiMessageRole.user;
    final String displayText =
        isUser ? message.content : stripMarkdownSymbols(message.content);
    await showModalBottomSheet<void>(
      context: context,
      builder: (BuildContext sheetContext) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              ListTile(
                leading: const Icon(Icons.reply),
                title: Text(_isArabic ? 'رد' : 'Reply'),
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  setState(() {
                    _editingMessage = null;
                    _replyTo = message;
                  });
                },
              ),
              ListTile(
                leading: const Icon(Icons.forward_outlined),
                title: Text(_isArabic ? 'إعادة توجيه' : 'Forward'),
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  unawaited(_forwardMessage(displayText));
                },
              ),
              if (isUser && !message.isStreaming)
                ListTile(
                  leading: const Icon(Icons.edit_outlined),
                  title: Text(_isArabic ? 'تعديل' : 'Edit'),
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    setState(() {
                      _replyTo = null;
                      _editingMessage = message;
                      _controller.text = message.content;
                    });
                  },
                ),
              ListTile(
                leading: const Icon(Icons.copy_outlined),
                title: Text(_isArabic ? 'نسخ' : 'Copy'),
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  unawaited(_copyText(context, displayText));
                },
              ),
              ListTile(
                leading: Icon(
                  _starredIds.contains(message.id)
                      ? Icons.star
                      : Icons.star_border_outlined,
                  color: _starredIds.contains(message.id)
                      ? BlablaXColors.starGold
                      : null,
                ),
                title: Text(
                  _starredIds.contains(message.id)
                      ? (_isArabic ? 'إلغاء التمييز بنجمة' : 'Unstar')
                      : (_isArabic ? 'تمييز بنجمة' : 'Star'),
                ),
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  unawaited(_toggleAiStar(message));
                },
              ),
              ListTile(
                leading: Icon(
                  Icons.delete_outline,
                  color: Theme.of(context).colorScheme.error,
                ),
                title: Text(
                  _isArabic ? 'حذف' : 'Delete',
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.error,
                  ),
                ),
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  // Deleting a message that is being replied to or
                  // edited clears that pending state too.
                  setState(() {
                    if (_replyTo?.id == message.id) _replyTo = null;
                    if (_editingMessage?.id == message.id) {
                      _editingMessage = null;
                      _controller.clear();
                    }
                  });
                  unawaited(_deleteMessage(message));
                },
              ),
            ],
          ),
        );
      },
    );
  }

  /// Forwards an AI-chat message into a regular BlablaX conversation
  /// (item 58): picks the target with the shared conversation picker
  /// and sends the text there as a normal message, marked forwarded.
  /// The system share sheet used to be the only "forward" — in-app
  /// forward replaces it.
  Future<void> _forwardMessage(String text) async {
    final Conversation? target = await ConversationPickerSheet.show(
      context,
      mode: ConversationPickerMode.forward,
    );
    if (target == null || !mounted) return;
    final String currentUserId = ref.read(authProvider).user?.id ?? '';
    try {
      final Message toForward = Message(
        id: 'ai-forward-${DateTime.now().microsecondsSinceEpoch}',
        conversationId: target.id,
        senderId: currentUserId,
        type: MessageType.text,
        text: text,
        createdAt: DateTime.now(),
      );
      final bool forwarded = await ref
          .read(messagesProvider(target.id).notifier)
          .forwardMessage(toForward, senderId: currentUserId);
      if (!mounted) return;
      if (!forwarded) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              _isArabic
                  ? 'تعذّر إعادة توجيه هذه الرسالة'
                  : 'This message can\'t be forwarded yet',
            ),
          ),
        );
        return;
      }
      // The confirmed copy is the newest message in the target chat:
      // record its id so the "Forwarded" label shows there too.
      final List<Message> targetMessages =
          ref.read(messagesProvider(target.id)).valueOrNull ?? <Message>[];
      if (targetMessages.isNotEmpty) {
        final Message sent = targetMessages.last;
        if (sent.senderId == currentUserId) {
          unawaited(const ForwardedMessageStore().record(sent.id));
        }
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(_isArabic ? 'تمت إعادة التوجيه' : 'Forwarded'),
          duration: const Duration(seconds: 2),
        ),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _isArabic ? 'تعذّرت إعادة التوجيه' : 'Could not forward',
          ),
        ),
      );
    }
  }

  /// Loads the starred ids for the star markers on the bubbles.
  Future<void> _loadStars() async {
    final List<AiStarredMessage> starred = await _starStore.load();
    if (!mounted) return;
    setState(() {
      _starredIds = starred.map((AiStarredMessage m) => m.id).toSet();
    });
  }

  /// Stars / unstars an AI message in the local store. The stored copy
  /// keeps the text as shown (assistant replies without Markdown
  /// markers), so the Starred hub can list it even after the chat is
  /// cleared. The bubble's star marker updates from [_starredIds].
  Future<void> _toggleAiStar(AiChatMessage message) async {
    final bool isUser = message.role == AiMessageRole.user;
    final String displayText =
        isUser ? message.content : stripMarkdownSymbols(message.content);
    final bool starred = await _starStore.toggle(
      AiStarredMessage(
        id: message.id,
        content: displayText,
        modelId: message.modelId,
        isUser: isUser,
        createdAt: message.createdAt,
      ),
    );
    if (!mounted) return;
    setState(() {
      if (starred) {
        _starredIds = <String>{..._starredIds, message.id};
      } else {
        _starredIds =
            _starredIds.where((String id) => id != message.id).toSet();
      }
    });
    // The Starred hub listens to this (item 46): it reloads live
    // instead of waiting for a manual refresh.
    ref.read(starredVersionProvider.notifier).state++;
  }

  /// Retries a failed AI reply: resends the user message the failed
  /// bubble answers, via the existing editAndResend path (which
  /// truncates the failed exchange first, so the retry replaces it
  /// instead of piling up behind it). The nearest preceding user
  /// message is the prompt; if none exists there is nothing to resend.
  Future<void> _retryMessage(
    List<AiChatMessage> messages,
    int index,
    String modelId,
  ) async {
    for (int i = index - 1; i >= 0; i--) {
      if (messages[i].role == AiMessageRole.user) {
        await ref.read(aiChatProvider.notifier).editAndResend(
              messageId: messages[i].id,
              content: messages[i].content,
              modelId: modelId,
              agentId: widget.agentId,
            );
        return;
      }
    }
  }

  /// Deletes one message (user or AI reply alike) and confirms. The
  /// provider removes it from the persisted history too, so it never
  /// comes back after a restart (round 4, item 38b).
  Future<void> _deleteMessage(AiChatMessage message) async {
    await ref.read(aiChatProvider.notifier).deleteMessage(message.id);
    // A deleted message loses its star too, so it never reappears in
    // the Starred hub after being deleted here.
    await _starStore.remove(message.id);
    if (!mounted) return;
    setState(() {
      _starredIds = _starredIds.where((String id) => id != message.id).toSet();
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(_isArabic ? 'تم الحذف' : 'Deleted'),
        duration: const Duration(seconds: 2),
      ),
    );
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
      // First load (fix round, item 11): the history may already be
      // restored before this listener first fires — open at the last
      // message instead of the oldest reply. Once only (see
      // [_jumpToBottomOnOpen]).
      if ((previous?.isEmpty ?? true) && next.isNotEmpty) {
        _jumpToBottomOnOpen();
      }
    });

    final models = modelsAsync.valueOrNull ?? const <AiModel>[];
    final effectiveModelId = selectedModelId ?? defaultModelId(models);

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
              setState(() {
                _replyTo = null;
                _editingMessage = null;
              });
              unawaited(_draftStore.clear(ComposerDraftStore.aiChatKey));
            },
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: modelsAsync.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (error, _) => _ErrorState(
                message:
                    'Could not load models. Check your connection and try again.',
                onRetry: () => ref.refresh(modelsProvider),
              ),
              data: (_) {
                if (messages.isEmpty) {
                  return const DolphinEmptyState(
                    title: 'Ask BlablaX AI anything to get started.',
                  );
                }
                // The models just loaded, so the list exists now: make
                // sure the open-at-last-message jump runs against the
                // laid-out list (fix round 2, item 2 — the restore may
                // have fired it while the spinner was showing, and the
                // retry loop in [_tryJumpToBottom] covers that too;
                // this is the trigger for the case where the listener
                // never fired at all). Only schedules post-frame work.
                _jumpToBottomOnOpen();
                return ListView.builder(
                  controller: _scrollController,
                  padding: const EdgeInsets.all(16),
                  itemCount: messages.length,
                  itemBuilder: (context, index) {
                    final AiChatMessage message = messages[index];
                    // A failed assistant bubble shows WHY it failed
                    // (live report 2026-12-09 09:36: the generic text
                    // hid the reason) plus a retry button that resends
                    // the user message it answers, via editAndResend.
                    final bool failed =
                        message.role == AiMessageRole.assistant &&
                            message.hasError;
                    final AiChatErrorKind? errorKind = failed
                        ? ref
                            .read(aiChatProvider.notifier)
                            .errorKindFor(message.id)
                        : null;
                    // Which model ACTUALLY answered (fix round 2,
                    // item 8c): the backend reports the serving model
                    // id, which after a failover differs from the
                    // requested one. Shown as a small label under the
                    // reply — display name when known, raw id
                    // otherwise. No label at all when the backend never
                    // reported a serving model: guessing from the
                    // requested model would be a lie after failover.
                    String? servingLabel;
                    if (message.role == AiMessageRole.assistant &&
                        !failed &&
                        message.servingModelId != null) {
                      final AiModel? serving = models
                          .where(
                            (AiModel m) =>
                                m.id == message.servingModelId,
                          )
                          .firstOrNull;
                      final String name =
                          serving?.displayName ?? message.servingModelId!;
                      servingLabel = _isArabic
                          ? 'أجاب: $name'
                          : 'Answered by $name';
                    }
                    return _MessageBubble(
                      message: message,
                      isStarred: _starredIds.contains(message.id),
                      servingModelLabel: servingLabel,
                      onOpenActions: () => _showMessageActions(message),
                      errorText: failed
                          ? aiChatErrorText(
                              errorKind ?? AiChatErrorKind.unknown,
                              isArabic: _isArabic,
                            )
                          : null,
                      onRetry: failed && effectiveModelId != null
                          ? () => _retryMessage(
                                messages,
                                index,
                                effectiveModelId,
                              )
                          : null,
                    );
                  },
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
          // Reply / edit preview strip above the composer (round 4,
          // item 38): shows what is being answered, or which prompt is
          // being edited, until it is sent or cancelled.
          if (_editingMessage != null || _replyTo != null)
            _ReplyEditPreview(
              label: _editingMessage != null
                  ? (_isArabic ? 'تعديل' : 'Edit')
                  : (_isArabic ? 'رد' : 'Reply'),
              senderName: _editingMessage != null
                  ? (_isArabic ? 'أنت' : 'You')
                  : (_replyTo!.role == AiMessageRole.user
                      ? (_isArabic ? 'أنت' : 'You')
                      : (_isArabic ? 'الذكاء الاصطناعي' : 'BlablaX AI')),
              text: _editingMessage?.content ?? _replyTo!.content,
              onCancel: () {
                // Cancelling an edit clears the prefilled composer
                // text; cancelling a reply keeps whatever was typed.
                final bool wasEditing = _editingMessage != null;
                setState(() {
                  _replyTo = null;
                  _editingMessage = null;
                  if (wasEditing) _controller.clear();
                });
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
              // Send swoosh (polish round, item 54): plays on send,
              // whether this is a new prompt or an edited resend.
              unawaited(ref.read(soundServiceProvider).playSend());
              final AiChatMessage? editing = _editingMessage;
              final AiChatMessage? replyTo = _replyTo;
              _controller.clear();
              setState(() {
                _replyTo = null;
                _editingMessage = null;
              });
              // Sent: the draft is gone, and the user's own message (and
              // the reply that follows) must be visible even when the
              // user had scrolled up to read older replies.
              _draftSaveTimer?.cancel();
              unawaited(_draftStore.clear(ComposerDraftStore.aiChatKey));
              WidgetsBinding.instance.addPostFrameCallback(
                (_) => _scrollToBottom(),
              );
              if (editing != null) {
                // Edited prompt: the old prompt and its reply are
                // replaced by the new exchange (see editAndResend).
                await ref.read(aiChatProvider.notifier).editAndResend(
                      messageId: editing.id,
                      content: text,
                      modelId: modelId,
                      agentId: widget.agentId,
                    );
              } else {
                await ref.read(aiChatProvider.notifier).sendMessage(
                      content: text,
                      modelId: modelId,
                      agentId: widget.agentId,
                      replyTo: replyTo,
                    );
              }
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

class _MessageBubble extends StatefulWidget {
  const _MessageBubble({
    required this.message,
    required this.onOpenActions,
    this.isStarred = false,
    this.servingModelLabel,
    this.errorText,
    this.onRetry,
  });

  final AiChatMessage message;

  /// Whether this message is starred (local store): a small gold star
  /// under the bubble marks it.
  final bool isStarred;

  /// "Answered by <model>" label under an assistant reply (fix round
  /// 2, item 8c): the model that actually served the turn, as reported
  /// by the backend. Null when the backend never reported one — the
  /// label is hidden rather than guessed.
  final String? servingModelLabel;

  /// Opens the long-press action menu (Reply / Forward / Edit /
  /// Copy / Delete) — from a long-press or a horizontal swipe.
  final VoidCallback onOpenActions;

  /// The specific failure reason for a failed assistant bubble, in the
  /// user's language (live report 2026-12-09 09:36: the generic text
  /// hid it). Null for bubbles that did not fail.
  final String? errorText;

  /// Resends the user message this failed bubble answers (via
  /// editAndResend). Null when there is nothing to retry.
  final VoidCallback? onRetry;

  @override
  State<_MessageBubble> createState() => _MessageBubbleState();
}

class _MessageBubbleState extends State<_MessageBubble> {
  /// Accumulated horizontal drag distance for the current swipe:
  /// a swipe past the threshold opens the action menu. Reset on
  /// every new drag so a slow drift never opens it by accident.
  double _dragDx = 0;

  @override
  Widget build(BuildContext context) {
    final AiChatMessage message = widget.message;
    final isUser = message.role == AiMessageRole.user;
    final alignment =
        isUser ? CrossAxisAlignment.end : CrossAxisAlignment.start;
    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    // Exactly what is shown on screen: the user's own text as typed,
    // an assistant reply without its Markdown markers. Copying copies
    // this text, never the raw Markdown. A failed bubble shows the
    // specific reason the provider kept (daily limit, rate limit,
    // provider down, network, …) — the generic text below is only the
    // fallback when no reason survived (e.g. after a restart).
    final String displayText = message.hasError
        ? (widget.errorText ??
            (Localizations.localeOf(context).languageCode == 'ar'
                ? 'تعذّر تحميل رد الذكاء الاصطناعي — تحقق من الاتصال وحاول مجدداً.'
                : 'Something went wrong. The AI reply could not be loaded — please try again.'))
        : (message.isStreaming && message.content.isEmpty
            ? 'Thinking…'
            : isUser
                ? message.content
                : stripMarkdownSymbols(message.content));

    // Long-press opens the action menu (round 4, item 38 — it used
    // to copy-only); so does a left/right swipe past ~60 px, in
    // either direction. Error bubbles have no content to act on and
    // get neither gesture. The horizontal recogniser never fights
    // the list's vertical scrolling: vertical drags stay with the
    // list, horizontal ones come here.
    return GestureDetector(
      onLongPress: message.hasError ? null : widget.onOpenActions,
      onHorizontalDragStart: (_) => _dragDx = 0,
      onHorizontalDragUpdate: (DragUpdateDetails details) {
        _dragDx += details.delta.dx;
      },
      onHorizontalDragEnd: (_) {
        if (!message.hasError && _dragDx.abs() >= 60) {
          widget.onOpenActions();
        }
        _dragDx = 0;
      },
      onHorizontalDragCancel: () => _dragDx = 0,
      child: Column(
        crossAxisAlignment: alignment,
        children: [
          // The dolphin is the AI assistant's avatar (branding
          // stretch): a small disc with the logo next to the AI badge,
          // above every assistant reply.
          if (!isUser)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Container(
                    width: 28,
                    height: 28,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: isDark
                          ? BlablaXColors.surfaceElevatedDark
                          : BlablaXColors.surfaceSubtleLight,
                      border: Border.all(
                        color: BlablaXColors.blue.withOpacity(0.45),
                      ),
                    ),
                    // Blue logo on the small disc (blue rebrand
                    // 2026-12-03 21:58): the same blue dolphin on
                    // light and dark — vivid royal blue stays
                    // visible on the pale-blue disc and on dark navy.
                    child: const Padding(
                      padding: EdgeInsets.all(4),
                      child: DolphinLogo(size: 20),
                    ),
                  ),
                  const SizedBox(width: 6),
                  const AiBadge(),
                ],
              ),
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
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Reply quote (round 4, item 38): the message this one
                  // answers, as a short excerpt above the text.
                  if (message.replyToExcerpt != null)
                    Container(
                      margin: const EdgeInsets.only(bottom: 6),
                      padding: const EdgeInsets.only(left: 8),
                      decoration: BoxDecoration(
                        border: Border(
                          left: BorderSide(
                            color: isUser
                                ? Colors.white.withOpacity(0.7)
                                : BlablaXColors.teal,
                            width: 2,
                          ),
                        ),
                      ),
                      child: _DirectionalText(
                        message.replyToExcerpt!,
                        style: TextStyle(
                          fontSize: 12,
                          color: isUser
                              ? Colors.white.withOpacity(0.85)
                              : Theme.of(context)
                                  .colorScheme
                                  .onSurface
                                  .withOpacity(0.65),
                        ),
                        maxLines: 2,
                      ),
                    ),
                  _DirectionalText(displayText),
                ],
              ),
            ),
          ),
          // Serving-model label (fix round 2, item 8c): which model
          // actually answered, under the reply in small muted text.
          if (widget.servingModelLabel != null)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(
                widget.servingModelLabel!,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color:
                          Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
              ),
            ),
          // Retry for a failed AI reply (live report 2026-12-09
          // 09:36): resends the user message this bubble answers,
          // via the existing editAndResend path.
          if (message.hasError && widget.onRetry != null)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: TextButton.icon(
                onPressed: widget.onRetry,
                icon: const Icon(Icons.refresh, size: 18),
                label: Text(
                  Localizations.localeOf(context).languageCode == 'ar'
                      ? 'إعادة المحاولة'
                      : 'Try again',
                ),
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                ),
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
              constraints: const BoxConstraints.tightFor(width: 32, height: 32),
              onPressed: () => _copyText(context, displayText),
            ),
          // Starred marker: a small gold star under the bubble, aligned
          // to the bubble's side (end for own messages, start for AI).
          if (widget.isStarred && !message.hasError)
            const Padding(
              padding: EdgeInsets.only(top: 2),
              child: Icon(
                Icons.star,
                size: 14,
                color: BlablaXColors.starGold,
              ),
            ),
          // While streaming, a small spinner instead of a plain
          // text cursor (fix round 2026-12-09, item 4 — the
          // swimming dolphin is gone); the blinking cursor stays.
          if (message.isStreaming)
            const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  width: 16,
                  height: 16,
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
  const _DirectionalText(this.text, {this.style, this.maxLines});

  final String text;
  final TextStyle? style;
  final int? maxLines;

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: detectTextDirection(text) ?? Directionality.of(context),
      child: Text(
        text,
        style: style,
        maxLines: maxLines,
        overflow: maxLines == null ? null : TextOverflow.ellipsis,
      ),
    );
  }
}

/// Quote/edit preview strip above the composer while replying to, or
/// editing, a message (round 4, item 38 — same pattern as the regular
/// chat's composer preview). Cancelling an edit clears the prefilled
/// composer text; cancelling a reply keeps whatever was typed.
class _ReplyEditPreview extends StatelessWidget {
  const _ReplyEditPreview({
    required this.label,
    required this.senderName,
    required this.text,
    required this.onCancel,
  });

  final String label;
  final String senderName;
  final String text;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(
        horizontal: BlablaXSpace.md,
        vertical: BlablaXSpace.xs,
      ),
      decoration: BoxDecoration(
        border: Border(
          top: BorderSide(
            color: Theme.of(context).colorScheme.outlineVariant,
          ),
        ),
      ),
      child: Row(
        children: <Widget>[
          Icon(
            Icons.reply,
            size: 18,
            color: Theme.of(context).colorScheme.primary,
          ),
          const SizedBox(width: BlablaXSpace.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Text(
                  '$label · $senderName',
                  style: Theme.of(context).textTheme.labelMedium?.copyWith(
                        color: Theme.of(context).colorScheme.primary,
                      ),
                ),
                Text(
                  text.replaceAll(RegExp(r'\s+'), ' ').trim(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
          IconButton(
            icon: const Icon(Icons.close, size: 18),
            tooltip: 'Cancel',
            visualDensity: VisualDensity.compact,
            onPressed: onCancel,
          ),
        ],
      ),
    );
  }
}

class _InputBar extends ConsumerWidget {
  const _InputBar({
    required this.controller,
    required this.enabled,
    required this.onSend,
  });

  final TextEditingController controller;
  final bool enabled;
  final VoidCallback onSend;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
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
                  // Explicit theme text colour (bug 51), like the
                  // regular chat's composer.
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurface,
                  ),
                  textAlignVertical: TextAlignVertical.center,
                  // Key-click (polish round, item 54): throttled inside
                  // the service, so fast typing does not stack clicks.
                  onChanged: (_) => unawaited(
                    ref.read(soundServiceProvider).playKeyClick(),
                  ),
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
            // Image generation (Round 1, item 15): opens the dedicated
            // generator screen — the result comes back as a normal
            // image message, not as chat text.
            IconButton(
              icon: const Icon(Icons.image_outlined),
              tooltip: Localizations.localeOf(context).languageCode == 'ar'
                  ? 'توليد صورة'
                  : 'Generate image',
              onPressed: () => context.push('/ai-image'),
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
