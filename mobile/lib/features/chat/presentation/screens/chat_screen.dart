import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:blablax/core/errors/app_exceptions.dart';
import 'package:blablax/core/notifications/push_notification_service.dart';
import 'package:blablax/core/router/home_tab.dart';
import 'package:blablax/core/router/route_observer.dart';
import 'package:blablax/core/storage/composer_draft_store.dart';
import 'package:blablax/core/storage/forwarded_message_store.dart';
import 'package:blablax/core/theme/design_tokens.dart';
import 'package:blablax/core/utils/text_direction.dart';
import 'package:blablax/core/utils/time_format.dart';
import 'package:blablax/features/media/data/image_quality.dart';
import 'package:blablax/features/media/data/media_uploader.dart';
import 'package:blablax/features/media/presentation/widgets/media_pick_sheet.dart';
import 'package:blablax/l10n/gen/app_localizations.dart';
import 'package:blablax/shared/widgets/premium_widgets.dart';
import 'package:record/record.dart';
import '../../../ai/data/transcription_locales.dart';
import '../../../ai/data/transcription_service.dart';
import '../../../settings/presentation/transcription_settings.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../data/models/message.dart';
import '../../data/private_ai_qa_store.dart';
import '../providers/chat_provider.dart';
import '../providers/realtime_chat.dart';
import '../widgets/conversation_picker.dart';
import '../widgets/connection_status_banner.dart';
import '../widgets/dolphin_widgets.dart';
import '../widgets/emoji_picker_panel.dart';
import '../widgets/message_bubble.dart';
import '../widgets/offline_banner.dart';
import '../widgets/typing_indicator.dart';
import '../widgets/voice_note_bubble.dart';

/// Fixed emoji set for the long-press reaction picker.
const List<String> kReactionEmojis = <String>[
  '❤️',
  '👍',
  '😂',
  '😮',
  '😢',
  '🙏',
];

/// Disappearing-messages options in seconds: off, 24 hours, 7 days,
/// 90 days (matches the backend `PATCH /conversations/:cid/disappearing`
/// contract).
const List<int?> kDisappearingOptions = <int?>[null, 86400, 604800, 7776000];

/// @AI mention suggestion (AI round, part 1): show the "@AI" dropdown
/// row when the word being typed — up to the cursor — starts with "@"
/// and the rest is a prefix of "ai" ("@", "@a", "@ai"). The "@" must
/// start a word (start of text or after whitespace), so "a@ai.com"
/// never suggests. Pure, so it is unit-testable without pumping the
/// whole screen.
bool shouldShowAiMentionSuggestion(String text, int cursorOffset) {
  final int cursor = cursorOffset.clamp(0, text.length);
  final String before = text.substring(0, cursor);
  final int at = before.lastIndexOf('@');
  if (at < 0) return false;
  if (at > 0 && before[at - 1] != ' ' && before[at - 1] != '\n') return false;
  final String word = before.substring(at + 1);
  if (word.contains(' ') || word.contains('\n')) return false;
  return 'ai'.startsWith(word.toLowerCase());
}

/// Replace the "@..." word under the cursor with "@AI " (the rest of
/// the text is kept) and put the cursor right after the insert, so
/// tapping the suggestion lets the user keep typing the question.
TextEditingValue insertAiMention(TextEditingValue value) {
  final String text = value.text;
  final int cursor = value.selection.extentOffset.clamp(0, text.length);
  final String before = text.substring(0, cursor);
  final int at = before.lastIndexOf('@');
  if (at < 0) return value;
  final String after = text.substring(cursor);
  final String inserted = '${before.substring(0, at)}@AI $after';
  final int newOffset = at + 4; // "@AI " is 4 chars
  return TextEditingValue(
    text: inserted,
    selection: TextSelection.collapsed(offset: newOffset),
  );
}

/// Extracts the question from an "@AI ..." message for a private group
/// answer (fix round, item 17): the "@AI" mention word is removed and
/// the rest is the prompt. Returns null when there is no "@AI" mention
/// (same word-start rule as [shouldShowAiMentionSuggestion]) or nothing
/// is left after removing it — then the message sends normally. Pure,
/// so it is unit-testable without pumping the screen.
String? extractPrivateAiPrompt(String text) {
  final String lower = text.toLowerCase();
  int index = lower.indexOf('@ai');
  while (index >= 0) {
    final bool atWordStart = index == 0 ||
        text[index - 1] == ' ' ||
        text[index - 1] == '\n';
    final int after = index + 3;
    final bool atWordEnd = after >= text.length ||
        ' \n?,!.'.contains(text[after]);
    if (atWordStart && atWordEnd) {
      final String prompt = (text.substring(0, index) +
              text.substring(after))
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim();
      return prompt.isEmpty ? null : prompt;
    }
    index = lower.indexOf('@ai', index + 1);
  }
  return null;
}

class ChatScreen extends ConsumerStatefulWidget {
  const ChatScreen(
      {required this.conversationId, this.targetMessageId, super.key});

  final String conversationId;

  /// When set (e.g. from the Starred hub), the list scrolls to this
  /// message once it is loaded. Null opens the chat normally.
  final String? targetMessageId;

  @override
  ConsumerState<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends ConsumerState<ChatScreen>
    with WidgetsBindingObserver, RouteAware {
  final _messageController = TextEditingController();
  final _scrollController = ScrollController();

  /// The realtime service, read once in [initState]. [dispose] cannot
  /// use `ref.read` — Riverpod throws once the element is unmounted
  /// (the framework nulls the widget before calling dispose), so the
  /// `conversation:leave` in [closeConversation] never ran and the rest
  /// of dispose was skipped. The cached service is used everywhere in
  /// this state instead.
  late final RealtimeChatService _realtimeChat;
  bool _isRecording = false;
  String? _playingVoiceMessageId;

  /// Voice recording (Council proposal 3, prerequisite step): `record`
  /// captures to a temp file on this device; playback uses `just_audio`
  /// (see VoiceNoteBubble). Stopping a recording does NOT send it: the
  /// file becomes a draft ([_draftVoicePath]) shown in a review bar
  /// where the user can listen, send it explicitly, or delete it. An
  /// explicit Send hands the file to ChatNotifier.sendVoice, which
  /// uploads it (batch B) so the note plays on the other device too.
  final AudioRecorder _recorder = AudioRecorder();
  Timer? _recordTimer;
  int _recordSeconds = 0;

  /// Finished recording awaiting review (path + length). Null while
  /// recording or when no draft exists; the review bar replaces the
  /// composer while set.
  String? _draftVoicePath;
  int _draftVoiceSeconds = 0;

  /// Whether the draft is playing back in the review bar.
  bool _isReviewPlaying = false;

  /// An attachment upload in flight (batch B): the progress bar above
  /// the composer shows while true, with [_uploadProgress] 0..1 (null
  /// = indeterminate). The composer stays usable while uploading.
  bool _uploading = false;
  double? _uploadProgress;

  /// Voice-note transcripts by message id (Council proposal 3).
  final Map<String, TranscriptionResult> _transcripts =
      <String, TranscriptionResult>{};
  final Set<String> _transcribingIds = <String>{};

  // TODO: wire real connectivity (e.g. `connectivity_plus` + the realtime
  // socket state) — this flag is only flipped locally and defaults to
  // online. It must not be read as proof the socket is connected.
  final bool _isOffline = false;

  /// Message being quoted while composing (Phase 1 #3), or null.
  Message? _replyTo;

  /// Message being edited inline (Phase 1 #4), or null. While set, the
  /// composer edits this message instead of sending a new one.
  Message? _editingMessage;

  /// Whether the jump to [_targetMessageId] (from the Starred hub)
  /// already ran. Once only: the list rebuilds on every realtime
  /// event, and re-jumping would yank the user away from where they
  /// scrolled to.
  bool _jumpedToTarget = false;

  /// Ids of messages this device forwarded (item 58): the backend
  /// stores no forwarded flag, so the "Forwarded" label on a reloaded
  /// message comes from this local set (ForwardedMessageStore).
  final ForwardedMessageStore _forwardedStore = const ForwardedMessageStore();
  final Set<String> _forwardedIds = <String>{};

  Future<void> _loadForwardedIds() async {
    final Set<String> ids = await _forwardedStore.load();
    if (!mounted) return;
    setState(() => _forwardedIds.addAll(ids));
  }

  /// Keys per message id, so tapping a quote can scroll to the original.
  final Map<String, GlobalKey> _messageKeys = <String, GlobalKey>{};

  /// User ids whose presence has already been fetched for this screen.
  final Set<String> _presenceFetchedFor = <String>{};

  /// User id the realtime service was last opened with (for its own-typing
  /// filter); re-opened when the signed-in user becomes known.
  String _realtimeUserId = '';

  /// Unsent composer text for this conversation (round 3, item 29):
  /// saved while typing and on leaving, restored on open, cleared on
  /// send — so leaving the screen by mistake never loses typed text.
  final ComposerDraftStore _draftStore = const ComposerDraftStore();

  /// Debounce for draft saves: typing every keystroke to disk is
  /// wasteful; the save fires ~0.5 s after the last keystroke (and once
  /// more on dispose, so a fast exit still keeps the draft).
  Timer? _draftSaveTimer;

  /// Focus of the composer field. Tapping the field closes the emoji
  /// picker and shows the keyboard again (WhatsApp behaviour).
  final FocusNode _composerFocusNode = FocusNode();

  /// Whether the emoji/sticker picker panel is open below the composer.
  bool _emojiPickerVisible = false;

  /// Whether the "@AI" suggestion row shows above the composer
  /// (recomputed on every composer change — see [_onComposerChanged]).
  bool _showAiMentionSuggestion = false;

  /// Private group @AI Q&A (fix round, item 17): question + answer
  /// bubbles that exist ONLY on this device. They live in screen state
  /// (never in the messages provider, never posted) and are merged
  /// into the rendered list below the real messages.
  List<Message> _privateAiQa = <Message>[];

  /// Local persistence for [_privateAiQa] (fix round 2, item 4): the
  /// server stores nothing for a private @AI ask, so without this the
  /// Q&A vanished when the screen was left. Saved on every change and
  /// reloaded on open, per conversation, on this device only.
  final PrivateAiQaStore _privateAiQaStore = const PrivateAiQaStore();

  /// Loads this conversation's saved private @AI Q&A into [_privateAiQa].
  Future<void> _loadPrivateAiQa() async {
    final List<Message> saved =
        await _privateAiQaStore.load(_conversationId);
    if (!mounted) return;
    setState(() => _privateAiQa = saved);
  }

  /// Persists the current [_privateAiQa] for this conversation.
  /// Called after every mutation so a Q&A survives leaving the screen
  /// (and an app restart).
  void _persistPrivateAiQa() {
    unawaited(_privateAiQaStore.save(_conversationId, _privateAiQa));
  }

  /// True while a private group @AI answer is being fetched: the
  /// composer shows a thin progress line instead of another send.
  bool _privateAiLoading = false;

  /// Whether the open-at-last-message jump (fix round, item 11)
  /// already ran for this screen instance. Once only: the list rebuilds
  /// on every realtime event, and re-jumping would yank the user away
  /// from where they scrolled to.
  bool _jumpedToBottomOnOpen = false;

  /// A citation/quote jump whose target message is not rendered yet
  /// (older than the loaded page): older pages keep loading until it
  /// appears, then the jump runs. Null when no jump is pending.
  String? _pendingJumpId;

  /// Safety-net timer for the missed room-join race (fix round,
  /// item 8): re-opens the conversation a few seconds after open so a
  /// room that never joined (socket connected before the realtime
  /// service attached its listener) still joins. Cancelled on dispose.
  Timer? _roomJoinCheckTimer;

  /// In-chat search (item 44 header): true while the header shows the
  /// search field; [_searchQuery] filters the loaded messages
  /// client-side (a dolphin has no text, so it never matches — same
  /// rule as the backend search). Empty query shows everything.
  bool _searching = false;
  String _searchQuery = '';
  final TextEditingController _searchController = TextEditingController();

  /// Whether the picker panel is actually on screen right now. The
  /// flag alone is not enough: a voice-note review draft hides the
  /// panel (see build) while the flag stays true, and gating Back on
  /// the flag alone then swallows the first Back press with nothing
  /// visibly happening — the round-4 regression path (a picker opened
  /// before a voice note was recorded leaves `canPop` false while no
  /// picker is visible). Everything that decides on the picker —
  /// Back handling, the composer's keyboard icon, the panel itself —
  /// reads this getter, never the raw flag.
  bool get _isEmojiPickerOpen => _emojiPickerVisible && _draftVoicePath == null;

  @override
  void initState() {
    super.initState();
    _realtimeChat = ref.read(realtimeChatProvider);
    WidgetsBinding.instance.addObserver(this);
    _scrollController.addListener(_onListScrolled);
    _messageController.addListener(_onComposerChanged);
    _composerFocusNode.addListener(_onComposerFocusChanged);
    // A foreground push for this conversation is suppressed while it is
    // open (the message already appears live here) — see
    // PushNotificationService.
    PushNotificationService.setOpenConversation(_conversationId);
    final String currentUserId = ref.read(authProvider).user?.id ?? '';
    _realtimeUserId = currentUserId;
    // Connects the socket and registers the realtime handlers (typing,
    // presence, message:new/edited/deleted/reaction). Idempotent.
    unawaited(
      _realtimeChat.openConversation(
        _conversationId,
        currentUserId: currentUserId,
      ),
    );
    // Restore any unsent draft typed before leaving this chat.
    unawaited(_restoreDraft());
    // Restore this conversation's saved private @AI Q&A (fix round 2,
    // item 4): device-local only, never from the server.
    unawaited(_loadPrivateAiQa());
    // Forwarded-message ids for the "Forwarded" label (item 58).
    unawaited(_loadForwardedIds());
    // Room-join safety net (fix round, item 8): if the socket
    // connected before the realtime service attached its connection
    // listener, the join never fires and no live message arrives until
    // the chat is reopened. Re-opening here is idempotent when the
    // room is already joined. The real fix belongs in realtime_chat.dart
    // (see the fix-round report); this only narrows the window.
    _roomJoinCheckTimer = Timer(const Duration(seconds: 3), () {
      if (!mounted) return;
      if (_realtimeChat.joinedConversationId != _conversationId) {
        unawaited(
          _realtimeChat.openConversation(
            _conversationId,
            currentUserId: _realtimeUserId,
          ),
        );
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // RouteAware (item 7): re-join this room when the user comes Back
    // from a chat pushed on top of this one.
    final ModalRoute<void>? route = ModalRoute.of(context);
    if (route != null) routeObserver.subscribe(this, route);
  }

  @override
  void didPopNext() {
    // Back from a chat pushed on top of this one (e.g. chat B opened
    // while A was open): opening B left A's room and moved the "open
    // conversation" flag to B, and B's dispose cleared the flag — so
    // without this, A would stop receiving live messages until it was
    // opened again. Re-opening is idempotent: when A is still the open
    // room (a dialog or bottom sheet above it just popped) this joins
    // nothing twice.
    PushNotificationService.setOpenConversation(_conversationId);
    unawaited(
      _realtimeChat.openConversation(
        _conversationId,
        currentUserId: _realtimeUserId,
      ),
    );
    // A message that arrived while this chat was covered must render
    // when the user comes back — the room re-join alone does not
    // refetch (fix round, item 8). Skipped while one of my own
    // messages is still sending: a silent refresh would drop the
    // optimistic bubble before the server confirms it.
    _refreshSilentlyIfSettled();
  }

  /// Silent refetch of this conversation's messages, unless one of my
  /// own messages is still in flight (its optimistic bubble would be
  /// dropped by the refetch before the server confirms it).
  void _refreshSilentlyIfSettled() {
    final List<Message> current =
        ref.read(messagesProvider(_conversationId)).valueOrNull ??
            <Message>[];
    if (current.any((Message m) => m.status == MessageStatus.sending)) {
      return;
    }
    unawaited(
      ref.read(messagesProvider(_conversationId).notifier).refreshSilently(),
    );
  }

  @override
  void didUpdateWidget(ChatScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.conversationId == widget.conversationId) return;
    // Same screen, new conversation (the route was reused for another
    // chat): leave the old room BEFORE joining the new one, and move
    // the foreground-push suppression to the new conversation. Without
    // the leave the server keeps suppressing the old chat's pushes.
    PushNotificationService.clearOpenConversation(oldWidget.conversationId);
    _realtimeChat.closeConversation(oldWidget.conversationId);
    PushNotificationService.setOpenConversation(_conversationId);
    unawaited(
      _realtimeChat.openConversation(
        _conversationId,
        currentUserId: _realtimeUserId,
      ),
    );
    // Drafts are per conversation: keep the old chat's unsent text
    // under its own key and show the new chat's draft (or an empty
    // composer when it has none).
    _draftSaveTimer?.cancel();
    unawaited(
      _draftStore.save(
        ComposerDraftStore.keyForConversation(oldWidget.conversationId),
        _messageController.text,
      ),
    );
    unawaited(_restoreDraft());
    // Private @AI Q&A is per conversation too (fix round 2, item 4):
    // the old chat's Q&A is already saved (persisted on every change),
    // so drop it from state and load the new chat's saved Q&A.
    _privateAiQa = <Message>[];
    _privateAiLoading = false;
    unawaited(_loadPrivateAiQa());
  }

  /// Tapping the composer field closes the emoji picker (the keyboard
  /// comes back instead). The picker is only ever open while the field
  /// is unfocused, so the two never fight for the space above the
  /// composer.
  void _onComposerFocusChanged() {
    if (_composerFocusNode.hasFocus && _isEmojiPickerOpen) {
      _closeEmojiPicker(focusComposer: false);
    }
  }

  /// Closes the emoji/sticker picker. Re-focuses the composer (and its
  /// keyboard) unless [focusComposer] is false — the system back button
  /// just closes the panel without summoning the keyboard.
  void _closeEmojiPicker({bool focusComposer = true}) {
    if (!_emojiPickerVisible) return;
    setState(() => _emojiPickerVisible = false);
    if (focusComposer) _composerFocusNode.requestFocus();
  }

  /// Emoji button in the composer (round 1): opens the picker panel
  /// below the composer (hiding the keyboard first — the two never
  /// share the space above the composer); tapping again closes the
  /// panel and brings the keyboard back.
  void _toggleEmojiPicker() {
    if (_emojiPickerVisible) {
      _closeEmojiPicker();
      return;
    }
    _composerFocusNode.unfocus();
    setState(() => _emojiPickerVisible = true);
  }

  @override
  void didChangeMetrics() {
    super.didChangeMetrics();
    // Keyboard opened/closed (or the composer grew): with the list
    // already near the newest message, keep it visible above the
    // composer instead of letting the keyboard cover it.
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _scrollToBottomIfNear(),
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Backgrounding the app while this chat is open must NOT keep the
    // user "viewing" it: the server suppresses pushes for any
    // conversation whose socket room is joined
    // (MessagesService.notifyPush), so a backgrounded app left open on
    // a chat would silently swallow every push for it (Ibrahim,
    // 2026-12-09). Leaving the room on background makes the server
    // send the system notification; foregrounding re-joins the room
    // and restores the foreground-push suppression. The screen itself
    // is NOT disposed on background, so the suppression flag is
    // cleared here and re-set on resume. `inactive` is transient
    // (e.g. an incoming-call overlay) — the user is still in the app,
    // so nothing changes for it.
    switch (state) {
      case AppLifecycleState.paused:
      case AppLifecycleState.hidden:
      case AppLifecycleState.detached:
        PushNotificationService.clearOpenConversation(_conversationId);
        _realtimeChat.closeConversation(_conversationId);
      case AppLifecycleState.resumed:
        PushNotificationService.setOpenConversation(_conversationId);
        unawaited(
          _realtimeChat.openConversation(
            _conversationId,
            currentUserId: _realtimeUserId,
          ),
        );
        // Foregrounding after backgrounding: a message that arrived
        // while the app was backgrounded must render (fix round,
        // item 8) — the room re-join alone does not refetch.
        _refreshSilentlyIfSettled();
      case AppLifecycleState.inactive:
        break;
    }
  }

  /// Whether the list is already at (or near) the newest message. This
  /// list is reversed, so the newest message sits at offset 0 — "near
  /// the bottom" means a small offset.
  bool _isNearBottom() {
    if (!_scrollController.hasClients) return false;
    return _scrollController.offset <= 150;
  }

  /// Jumps to the newest message (offset 0 in this reversed list).
  /// No-op before the list is laid out.
  void _scrollToBottom() {
    if (!_scrollController.hasClients) return;
    _scrollController.jumpTo(
      _scrollController.position.minScrollExtent,
    );
  }

  /// Scroll-up pagination (bug 50): the list is reversed, so the
  /// oldest messages sit at [ScrollPosition.maxScrollExtent]. When
  /// the user scrolls near that end, load the next older page. Not
  /// while searching — the filtered list is not the full history.
  /// The reversed list anchors on the newest message, so prepending
  /// older messages does not move what is on screen.
  void _onListScrolled() {
    if (!_scrollController.hasClients) return;
    if (_searchQuery.isNotEmpty) return;
    final ScrollPosition position = _scrollController.position;
    if (position.pixels >= position.maxScrollExtent - 200) {
      unawaited(
        ref
            .read(messagesProvider(_conversationId).notifier)
            .loadOlderMessages(),
      );
    }
  }

  /// Keeps the newest message visible when new content arrives or the
  /// viewport shrinks — but only while the user is already near it, so
  /// reading older history is never yanked away.
  void _scrollToBottomIfNear() {
    if (_isNearBottom()) _scrollToBottom();
  }

  /// Loads this conversation's saved draft into the composer (or an
  /// empty composer when there is none). Sets the text with the typing
  /// listener detached so restoring a draft never broadcasts a
  /// `typing: true` the user did not type.
  Future<void> _restoreDraft() async {
    final String? draft = await _draftStore.load(
      ComposerDraftStore.keyForConversation(_conversationId),
    );
    if (!mounted) return;
    _messageController.removeListener(_onComposerChanged);
    _messageController.value = TextEditingValue(
      text: draft ?? '',
      selection: TextSelection.collapsed(offset: (draft ?? '').length),
    );
    _messageController.addListener(_onComposerChanged);
  }

  @override
  void dispose() {
    routeObserver.unsubscribe(this);
    WidgetsBinding.instance.removeObserver(this);
    _roomJoinCheckTimer?.cancel();
    _scrollController.removeListener(_onListScrolled);
    _messageController.removeListener(_onComposerChanged);
    _composerFocusNode.removeListener(_onComposerFocusChanged);
    _composerFocusNode.dispose();
    _searchController.dispose();
    _draftSaveTimer?.cancel();
    // Leaving the screen keeps the unsent text for next time (a blank
    // composer removes the stored draft).
    unawaited(
      _draftStore.save(
        ComposerDraftStore.keyForConversation(_conversationId),
        _messageController.text,
      ),
    );
    PushNotificationService.clearOpenConversation(_conversationId);
    _realtimeChat.closeConversation(_conversationId);
    _recordTimer?.cancel();
    // A draft left unreviewed is discarded with its temp file.
    final String? draftPath = _draftVoicePath;
    if (draftPath != null) _deleteTempFile(draftPath);
    _recorder.dispose();
    _messageController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  String get _conversationId => widget.conversationId;

  bool get _isArabic => Localizations.localeOf(context).languageCode == 'ar';

  /// Reports composer typing to the socket (debounced inside the
  /// realtime service: `typing: true` on first keystroke, `false` after
  /// ~3 s idle). Not sent while editing — the text is prefilled then.
  /// Also saves the draft (debounced ~0.5 s) so leaving the screen by
  /// mistake never loses typed text; not saved while editing, since
  /// that text belongs to the message being edited, not a new draft.
  void _onComposerChanged() {
    // @AI suggestion: the word being typed (up to the cursor) decides.
    // Not while editing — an edit goes through editMessage, not send,
    // so it can never trigger an AI reply. setState only when the
    // visibility actually changes (the listener also fires on draft
    // restore and on send-clear).
    final bool showSuggestion = _editingMessage == null &&
        shouldShowAiMentionSuggestion(
          _messageController.text,
          _messageController.selection.extentOffset,
        );
    if (showSuggestion != _showAiMentionSuggestion) {
      _showAiMentionSuggestion = showSuggestion;
      if (mounted) setState(() {});
    }
    if (_editingMessage != null) return;
    _realtimeChat.onComposerChanged(
      _conversationId,
      _messageController.text,
    );
    _draftSaveTimer?.cancel();
    _draftSaveTimer = Timer(const Duration(milliseconds: 500), () {
      unawaited(
        _draftStore.save(
          ComposerDraftStore.keyForConversation(_conversationId),
          _messageController.text,
        ),
      );
    });
  }

  /// Tap the "@AI" suggestion: replace the "@..." word with "@AI ",
  /// hide the row, keep the keyboard up so the user types the question.
  void _insertAiMention() {
    _messageController.value = insertAiMention(_messageController.value);
    setState(() => _showAiMentionSuggestion = false);
    _composerFocusNode.requestFocus();
  }

  Future<void> _send() async {
    final String text = _messageController.text;
    if (text.trim().isEmpty) return;
    final String currentUserId = ref.read(authProvider).user?.id ?? '';
    final Message? editing = _editingMessage;
    final Message? replyTo = _replyTo;
    // Private group @AI (fix round, item 17): in a GROUP, an "@AI ..."
    // message is intercepted — it is answered privately (local-only)
    // instead of being posted for the whole group to see. DMs and the
    // AI chat keep the normal mention flow; an edit never triggers it.
    final String? privatePrompt = editing == null
        ? _privateAiPromptFor(text)
        : null;
    _realtimeChat.sendTyping(_conversationId, false);
    _messageController.clear();
    // Sent: the draft is gone (a blank save removes the stored key)
    // and the timer is cancelled so no stale save resurrects it.
    _draftSaveTimer?.cancel();
    unawaited(
      _draftStore.clear(
        ComposerDraftStore.keyForConversation(_conversationId),
      ),
    );
    setState(() {
      _replyTo = null;
      _editingMessage = null;
      _showAiMentionSuggestion = false;
    });
    // The user's own message goes to the bottom: show it even when the
    // user had scrolled up to read history.
    WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToBottom());
    try {
      if (editing != null) {
        await ref
            .read(messagesProvider(_conversationId).notifier)
            .editMessage(messageId: editing.id, text: text);
      } else if (privatePrompt != null) {
        await _askAiPrivately(privatePrompt);
      } else {
        await ref
            .read(messagesProvider(_conversationId).notifier)
            .sendText(text, replyToId: replyTo?.id, senderId: currentUserId);
      }
    } on AppException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Message failed to send: ${e.message}')),
      );
    }
  }

  /// Returns the private-AI prompt for [text], or null when the
  /// message must send normally: only GROUP conversations intercept
  /// "@AI ..." (see [extractPrivateAiPrompt]); DMs keep the normal
  /// mention flow, where the question + answer are real messages.
  String? _privateAiPromptFor(String text) {
    final Conversation? conversation =
        ref.read(conversationsProvider).valueOrNull?.where(
              (Conversation c) => c.id == _conversationId,
            ).firstOrNull;
    if (conversation == null || !conversation.isGroup) return null;
    return extractPrivateAiPrompt(text);
  }

  /// Asks the AI privately in a group (fix round, item 17): the
  /// question appears as a local-only bubble, then the answer (with
  /// its citations) as a local-only AI bubble. Neither is ever posted
  /// to the server, so nobody else in the group sees either. On
  /// failure the question bubble is removed again — no half Q&A is
  /// left behind — and the error is reported honestly.
  Future<void> _askAiPrivately(String prompt) async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final String currentUserId = ref.read(authProvider).user?.id ?? '';
    final String stamp = DateTime.now().microsecondsSinceEpoch.toString();
    // The conversation this ask belongs to: a late answer must never
    // land (and be persisted) under a different chat the user switched
    // to while it was in flight.
    final String askedInConversationId = _conversationId;
    final Message question = Message(
      id: 'local-qa-q-$stamp',
      conversationId: _conversationId,
      senderId: currentUserId,
      type: MessageType.text,
      text: prompt,
      createdAt: DateTime.now(),
      status: MessageStatus.sent,
      localOnly: true,
    );
    setState(() {
      _privateAiQa = <Message>[..._privateAiQa, question];
      _privateAiLoading = true;
    });
    // Persist the question at once (fix round 2, item 4): if the
    // answer never comes back, the question is still there on re-open.
    _persistPrivateAiQa();
    WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToBottom());
    try {
      final PrivateAiAnswer answer = await ref
          .read(messagesProvider(_conversationId).notifier)
          .askAiPrivate(prompt);
      if (!mounted || _conversationId != askedInConversationId) return;
      final Message reply = Message(
        id: 'local-qa-a-$stamp',
        conversationId: _conversationId,
        senderId: 'ai@blablax.local',
        type: MessageType.text,
        text: answer.reply,
        createdAt: DateTime.now(),
        status: MessageStatus.sent,
        isAiReply: true,
        citations: answer.citations,
        localOnly: true,
      );
      setState(() {
        _privateAiQa = <Message>[..._privateAiQa, reply];
        _privateAiLoading = false;
      });
      _persistPrivateAiQa();
      WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToBottom());
    } on AppException catch (e) {
      if (!mounted || _conversationId != askedInConversationId) return;
      setState(() {
        _privateAiQa =
            _privateAiQa.where((Message m) => m.id != question.id).toList();
        _privateAiLoading = false;
      });
      // The removed question must not stay saved either.
      _persistPrivateAiQa();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            e.code == 'ask_ai_unavailable'
                ? l10n.chat_askAiPrivateUnavailable
                : l10n.chat_askAiPrivateFailed,
          ),
        ),
      );
    }
  }

  /// Attach flow (batch B): the sheet offers gallery photo / gallery
  /// video / camera photo / camera video; the pick is uploaded via the
  /// shared uploader and sent as an image/video message, with whatever
  /// is typed in the composer as its caption. The upload progress bar
  /// shows above the composer while the file uploads. Failures are
  /// honest snackbars (pick denied, file over 100 MB, upload failed) —
  /// nothing is ever shown as sent when it was not.
  Future<void> _attach() async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final AttachChoice? choice = await showAttachSheet(context);
    if (choice == null || !mounted) return;
    final ImagePicker picker = ImagePicker();
    XFile? picked;
    try {
      switch (choice) {
        case AttachChoice.galleryPhoto:
          picked = await picker.pickImage(source: ImageSource.gallery);
        case AttachChoice.galleryVideo:
          picked = await picker.pickVideo(source: ImageSource.gallery);
        case AttachChoice.cameraPhoto:
          picked = await picker.pickImage(source: ImageSource.camera);
        case AttachChoice.cameraVideo:
          picked = await picker.pickVideo(source: ImageSource.camera);
      }
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.pickFailed)),
      );
      return;
    }
    if (picked == null || !mounted) return;
    final File file = File(picked.path);
    int size;
    try {
      size = await file.length();
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.pickFailed)),
      );
      return;
    }
    if (size > kMaxMediaBytes) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.fileTooLarge)),
      );
      return;
    }
    final bool isVideo = choice == AttachChoice.galleryVideo ||
        choice == AttachChoice.cameraVideo;
    // Photo quality (Round 1): a picked PHOTO offers Original vs
    // Compressed before the upload starts; the sheet pre-marks the
    // persisted default (`blablax_image_quality`, compressed when
    // absent). Dismissing the sheet cancels the send. Video gets no
    // sheet — video is never compressed, so there is no choice.
    ImageQuality quality = ImageQuality.compressed;
    if (!isVideo) {
      final ImageQuality defaultQuality = await loadDefaultImageQuality();
      if (!mounted) return;
      final ImageQuality? pickedQuality = await showImageQualitySheet(
        context,
        fileSizeBytes: size,
        defaultQuality: defaultQuality,
      );
      if (pickedQuality == null || !mounted) return;
      quality = pickedQuality;
    }
    final String caption = _messageController.text.trim();
    final String currentUserId = ref.read(authProvider).user?.id ?? '';
    setState(() {
      _uploading = true;
      _uploadProgress = 0;
    });
    try {
      await ref.read(messagesProvider(_conversationId).notifier).sendMedia(
            file: file,
            type: isVideo ? MessageType.video : MessageType.image,
            caption: caption.isEmpty ? null : caption,
            senderId: currentUserId,
            replyToId: _replyTo?.id,
            // Original skips the client-side compression entirely;
            // compressed is the default.
            compressImage: quality == ImageQuality.compressed,
            onProgress: (int sent, int total) {
              if (!mounted) return;
              setState(() {
                _uploadProgress = total > 0 ? sent / total : null;
              });
            },
          );
      if (!mounted) return;
      _messageController.clear();
      setState(() => _replyTo = null);
      WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToBottom());
    } on AppException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.message)),
      );
    } finally {
      if (mounted) {
        setState(() {
          _uploading = false;
          _uploadProgress = null;
        });
      }
    }
  }

  /// Tap the mic to start recording; tap again to stop and review.
  /// Stopping never sends: the recording becomes a draft with playback,
  /// Send and Delete. Short recordings (< 1 s) are discarded.
  /// Microphone denial and recorder errors surface as a snackbar —
  /// recording never pretends to have captured audio it did not.
  Future<void> _toggleRecording() async {
    if (_isRecording) {
      await _stopRecording();
      return;
    }
    try {
      if (!await _recorder.hasPermission()) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Microphone permission is needed to record.'),
          ),
        );
        return;
      }
      final String path =
          '${Directory.systemTemp.path}/blablax_voice_${DateTime.now().millisecondsSinceEpoch}.m4a';
      await _recorder.start(
        const RecordConfig(
          encoder: AudioEncoder.aacLc,
          sampleRate: 16000,
          numChannels: 1,
        ),
        path: path,
      );
      setState(() {
        _isRecording = true;
        _recordSeconds = 0;
      });
      _recordTimer?.cancel();
      _recordTimer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted) setState(() => _recordSeconds++);
      });
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not start recording: $e')),
      );
    }
  }

  /// Stops the recorder and parks the file as a review draft. Nothing
  /// is sent here — the user sends explicitly from the review bar, or
  /// deletes the draft. A too-short recording is discarded (file
  /// deleted) instead of becoming a draft.
  Future<void> _stopRecording() async {
    _recordTimer?.cancel();
    final int seconds = _recordSeconds;
    setState(() => _isRecording = false);
    final String? path = await _recorder.stop();
    if (path == null || path.isEmpty) return;
    if (seconds < 1) {
      _deleteTempFile(path);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Recording too short — discarded.'),
        ),
      );
      return;
    }
    setState(() {
      _draftVoicePath = path;
      _draftVoiceSeconds = seconds;
      _isReviewPlaying = false;
      // The review bar replaces the composer and hides the picker
      // panel: clear the flag too, so Back is never gated on a panel
      // that is no longer on screen (round-4 regression path).
      _emojiPickerVisible = false;
    });
  }

  /// Sends the reviewed draft. The draft clears immediately (the
  /// optimistic bubble appears in the chat); a send failure leaves the
  /// failed bubble with its own Retry button, so the draft is not kept
  /// around to be sent twice.
  Future<void> _sendDraftVoice() async {
    final String? path = _draftVoicePath;
    final int seconds = _draftVoiceSeconds;
    if (path == null || path.isEmpty) return;
    setState(() {
      _draftVoicePath = null;
      _draftVoiceSeconds = 0;
      _isReviewPlaying = false;
    });
    try {
      final String currentUserId = ref.read(authProvider).user?.id ?? '';
      await ref.read(messagesProvider(_conversationId).notifier).sendVoice(
            filePath: path,
            durationSeconds: seconds,
            senderId: currentUserId,
          );
    } on AppException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Voice note failed to send: ${e.message}')),
      );
    }
  }

  /// Discards the review draft and deletes its temp file.
  void _discardDraftVoice() {
    final String? path = _draftVoicePath;
    setState(() {
      _draftVoicePath = null;
      _draftVoiceSeconds = 0;
      _isReviewPlaying = false;
    });
    if (path != null && path.isNotEmpty) _deleteTempFile(path);
  }

  /// Best-effort delete of a temp recording; failures are ignored —
  /// the file lives in the system temp dir and the OS reclaims it.
  void _deleteTempFile(String path) {
    unawaited(File(path).delete().catchError((Object _) => File(path)));
  }

  /// Fetch a transcript for a voice note via POST /ai/transcribe, in
  /// the user's chosen dialect/language and output style (Settings).
  Future<void> _transcribe(Message message) async {
    final String? audioPath = message.mediaUrl;
    if (audioPath == null || audioPath.isEmpty) return;
    if (_transcribingIds.contains(message.id)) return;
    setState(() => _transcribingIds.add(message.id));
    try {
      final TranscriptionResult result =
          await TranscriptionService().transcribe(
        audioPath: audioPath,
        languageId: ref.read(transcribeLocaleProvider),
        outputStyle: ref.read(transcribeStyleProvider),
      );
      if (!mounted) return;
      setState(() => _transcripts[message.id] = result);
    } on AppException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Transcription failed: ${e.message}')),
      );
    } finally {
      if (mounted) setState(() => _transcribingIds.remove(message.id));
    }
  }

  // ---- Phase 1 batch A: reactions / reply / edit / delete ----

  Future<void> _toggleReaction(Message message, String emoji) async {
    final String currentUserId = ref.read(authProvider).user?.id ?? '';
    try {
      await ref.read(messagesProvider(_conversationId).notifier).toggleReaction(
            messageId: message.id,
            emoji: emoji,
            userId: currentUserId,
          );
    } on AppException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.message)),
      );
    }
  }

  /// Star / unstar a message. The notifier flips the flag
  /// optimistically (same pattern as reactions) and rolls back on
  /// failure; the error is reported, never swallowed.
  Future<void> _toggleStar(Message message) async {
    try {
      await ref
          .read(messagesProvider(_conversationId).notifier)
          .toggleStar(message.id);
    } on AppException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.message)),
      );
    }
  }

  /// Copies a message's text to the clipboard and confirms.
  Future<void> _copyMessageText(String text) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(_isArabic ? 'تم النسخ' : 'Copied'),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  /// Forwards [message] into another conversation (item 58): picks the
  /// target with the shared conversation picker, then sends a copy
  /// there via [ChatNotifier.forwardMessage] (text / dolphin / a voice
  /// note whose file is still on this device). The forwarded id is
  /// recorded locally so the "Forwarded" label survives a reload on
  /// this device.
  Future<void> _forwardMessage(Message message) async {
    final Conversation? target = await ConversationPickerSheet.show(
      context,
      mode: ConversationPickerMode.forward,
    );
    if (target == null || !mounted) return;
    final String currentUserId = ref.read(authProvider).user?.id ?? '';
    try {
      final bool forwarded = await ref
          .read(messagesProvider(target.id).notifier)
          .forwardMessage(message, senderId: currentUserId);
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
          _forwardedIds.add(sent.id);
          unawaited(_forwardedStore.record(sent.id));
        }
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(_isArabic ? 'تمت إعادة التوجيه' : 'Forwarded'),
          duration: const Duration(seconds: 2),
        ),
      );
    } on AppException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.message)),
      );
    }
  }

  /// Long-press actions sheet: emoji picker on top, then Reply for any
  /// message and Edit / Delete for the user's own messages only.
  Future<void> _showMessageActions(Message message, bool isMine) async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    await showModalBottomSheet<void>(
      context: context,
      builder: (BuildContext sheetContext) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: kReactionEmojis
                      .map(
                        (String emoji) => InkWell(
                          onTap: () {
                            Navigator.of(sheetContext).pop();
                            _toggleReaction(message, emoji);
                          },
                          borderRadius: BorderRadius.circular(24),
                          child: Padding(
                            padding: const EdgeInsets.all(6),
                            child: Text(
                              emoji,
                              style: const TextStyle(fontSize: 28),
                            ),
                          ),
                        ),
                      )
                      .toList(),
                ),
              ),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(Icons.reply),
                title: Text(l10n.reply),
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
                  unawaited(_forwardMessage(message));
                },
              ),
              if ((message.text ?? '').isNotEmpty)
                ListTile(
                  leading: const Icon(Icons.copy_outlined),
                  title: Text(_isArabic ? 'نسخ' : 'Copy'),
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    unawaited(_copyMessageText(message.text!));
                  },
                ),
              ListTile(
                leading: Icon(
                  message.starredByMe ? Icons.star : Icons.star_border_outlined,
                  color: message.starredByMe ? BlablaXColors.starGold : null,
                ),
                title: Text(
                  message.starredByMe ? l10n.unstar : l10n.star,
                ),
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  unawaited(_toggleStar(message));
                },
              ),
              if (isMine && message.type == MessageType.text) ...<Widget>[
                ListTile(
                  leading: const Icon(Icons.edit_outlined),
                  title: Text(l10n.edit),
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    setState(() {
                      _replyTo = null;
                      _editingMessage = message;
                      _messageController.text = message.text ?? '';
                    });
                  },
                ),
              ],
              // Delete covers the user's own messages of ANY type
              // (text, image, video, voice, dolphin — round 1): the
              // backend silent-deletes them all the same way. Edit
              // stays text-only above.
              if (isMine)
                ListTile(
                  leading: Icon(
                    Icons.delete_outline,
                    color: Theme.of(context).colorScheme.error,
                  ),
                  title: Text(
                    l10n.delete,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    _confirmDelete(message);
                  },
                ),
            ],
          ),
        );
      },
    );
  }

  /// Silent delete: after confirmation the message disappears from the
  /// list immediately (see [ChatNotifier.deleteMessage]) — no placeholder
  /// is ever shown, to anyone.
  Future<void> _confirmDelete(Message message) async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) {
        return AlertDialog(
          content: Text(l10n.deleteMessageConfirm),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(l10n.cancel),
            ),
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: Text(
                l10n.delete,
                style: TextStyle(
                  color: Theme.of(context).colorScheme.error,
                ),
              ),
            ),
          ],
        );
      },
    );
    if (confirmed != true) return;
    try {
      await ref
          .read(messagesProvider(_conversationId).notifier)
          .deleteMessage(message.id);
    } on AppException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.message)),
      );
    }
  }

  /// Scrolls/jumps to the quoted original message in the list.
  /// When the target is not rendered yet (older than the loaded page,
  /// e.g. an @AI citation pointing at an old message), the jump is
  /// parked in [_pendingJumpId] and older pages keep loading until it
  /// appears — the data branch below then runs the jump. Same
  /// mechanism as the Starred-hub deep link.
  void _jumpToMessage(String messageId) {
    final BuildContext? targetContext = _messageKeys[messageId]?.currentContext;
    if (targetContext == null) {
      _pendingJumpId = messageId;
      final ChatNotifier notifier =
          ref.read(messagesProvider(_conversationId).notifier);
      if (notifier.hasMoreOlder && !notifier.isLoadingOlder) {
        unawaited(notifier.loadOlderMessages());
      }
      return;
    }
    Scrollable.ensureVisible(
      targetContext,
      duration: const Duration(milliseconds: 300),
      alignment: 0.5,
    );
  }

  // ---- Phase 1 batch A #5: disappearing messages ----

  String _disappearingLabel(int? seconds, AppLocalizations l10n) {
    switch (seconds) {
      case 86400:
        return l10n.disappearing24h;
      case 604800:
        return l10n.disappearing7d;
      case 7776000:
        return l10n.disappearing90d;
      default:
        return l10n.disappearingOff;
    }
  }

  String _disappearingActiveLabel(int seconds, AppLocalizations l10n) {
    switch (seconds) {
      case 86400:
        return l10n.disappearingActive24h;
      case 604800:
        return l10n.disappearingActive7d;
      case 7776000:
        return l10n.disappearingActive90d;
      default:
        return l10n.disappearingActive24h;
    }
  }

  Future<void> _showDisappearingDialog(
    Conversation conversation,
  ) async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final int? current = conversation.disappearingSeconds;
    final int? selected = await showDialog<int?>(
      context: context,
      builder: (BuildContext dialogContext) {
        int? choice = current;
        return StatefulBuilder(
          builder: (BuildContext context, StateSetter setDialogState) {
            return AlertDialog(
              title: Text(l10n.disappearingMessages),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: kDisappearingOptions
                    .map(
                      (int? seconds) => RadioListTile<int?>(
                        value: seconds,
                        groupValue: choice,
                        title: Text(_disappearingLabel(seconds, l10n)),
                        onChanged: (int? value) {
                          setDialogState(() => choice = value);
                        },
                      ),
                    )
                    .toList(),
              ),
              actions: <Widget>[
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(),
                  child: Text(l10n.cancel),
                ),
                FilledButton(
                  onPressed: () => Navigator.of(dialogContext).pop(choice),
                  child: Text(l10n.save),
                ),
              ],
            );
          },
        );
      },
    );
    if (selected == current) return;
    try {
      await ref
          .read(conversationsProvider.notifier)
          .setDisappearing(_conversationId, selected);
    } on AppException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.message)),
      );
    }
  }

  String _timeLabel(DateTime at) => formatTimeOfDay(at);

  @override
  Widget build(BuildContext context) {
    final AsyncValue<List<Message>> messagesAsync =
        ref.watch(messagesProvider(_conversationId));
    // A new message arrives (live or offline-drained): keep the newest
    // visible when the user is already near it. Reading older history
    // is never yanked away — only a longer list scrolls, and only from
    // near the bottom.
    ref.listen<AsyncValue<List<Message>>>(
      messagesProvider(_conversationId),
      (AsyncValue<List<Message>>? previous, AsyncValue<List<Message>> next) {
        final int previousCount = previous?.valueOrNull?.length ?? 0;
        final int nextCount = next.valueOrNull?.length ?? 0;
        // While searching, the filtered list must not jump: the user
        // is reading matches, not following the live stream.
        if (nextCount > previousCount && _searchQuery.isEmpty) {
          WidgetsBinding.instance.addPostFrameCallback(
            (_) => _scrollToBottomIfNear(),
          );
        }
      },
    );
    final AsyncValue<List<Conversation>> conversationsAsync =
        ref.watch(conversationsProvider);
    final AppLocalizations l10n = AppLocalizations.of(context);
    final String currentUserId = ref.watch(authProvider).user?.id ?? '';

    final Conversation? conversation = conversationsAsync.valueOrNull
        ?.where((Conversation c) => c.id == _conversationId)
        .firstOrNull;
    final String title =
        conversation?.title.isEmpty ?? true ? 'Chat' : conversation!.title;

    // The signed-in user may only become known after the realtime service
    // was opened (session restore); re-open so own typing events are
    // filtered out.
    if (currentUserId.isNotEmpty && currentUserId != _realtimeUserId) {
      _realtimeUserId = currentUserId;
      unawaited(
        _realtimeChat.openConversation(
          _conversationId,
          currentUserId: currentUserId,
        ),
      );
    }

    // The other participant in a DM, for presence + typing display names.
    final String? otherUserId = (conversation != null && !conversation.isGroup)
        ? conversation.participantIds
            .where((String id) => id != currentUserId)
            .firstOrNull
        : null;
    if (otherUserId != null && !_presenceFetchedFor.contains(otherUserId)) {
      _presenceFetchedFor.add(otherUserId);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _realtimeChat.fetchPresenceIfNeeded(otherUserId);
      });
    }

    // Typing display names: the DM partner's id maps to the conversation
    // title; group members fall back to their id until a user-name lookup
    // exists (see typingNamesProvider).
    final Set<String> typingIds =
        ref.watch(typingUsersProvider(_conversationId));
    final List<String> typingNames =
        typingIds.map((String id) => id == otherUserId ? title : id).toList();

    // Presence is only shown as certain while the socket is connected.
    final bool socketConnected = ref.watch(socketConnectedProvider);
    final UserPresence? presence =
        otherUserId == null ? null : ref.watch(presenceProvider(otherUserId));
    final String? subtitle;
    if (typingNames.isNotEmpty) {
      subtitle = _isArabic ? 'يكتب الآن…' : 'typing…';
    } else if (socketConnected && presence != null) {
      if (presence.online) {
        subtitle = l10n.online;
      } else if (presence.lastSeenAt != null) {
        subtitle = l10n.lastSeen(_timeLabel(presence.lastSeenAt!));
      } else {
        subtitle = null;
      }
    } else {
      subtitle = null;
    }

    final int? disappearingSeconds = conversation?.disappearingSeconds;
    final bool isDark = Theme.of(context).brightness == Brightness.dark;

    // Back closes the emoji picker first (WhatsApp behaviour) instead
    // of leaving the chat while it is open. `canPop` reads whether
    // the panel is actually on screen (see [_isEmojiPickerOpen]), not
    // the raw flag: gating on the flag alone swallowed the first Back
    // press whenever the panel was hidden for another reason (a
    // voice-note review draft) while the flag stayed true.
    return PopScope(
      canPop: !_isEmojiPickerOpen,
      onPopInvokedWithResult: (bool didPop, Object? result) {
        if (!didPop && _isEmojiPickerOpen) {
          _closeEmojiPicker(focusComposer: false);
        }
      },
      child: Scaffold(
        // Item 44 reference: the chat sits on a dark blue-black
        // background in dark mode (slightly lighter than the app
        // scaffold); light mode keeps the clean light background.
        backgroundColor: isDark ? BlablaXColors.chatBackgroundDark : null,
        // Nav restructure (note 18/19): the bottom nav used to vanish
        // inside a chat. It stays here — the same 6 tabs as the home
        // shell, tapping one goes DIRECTLY to that tab. The shared
        // tab notifier switches the shell's tab first (fix round
        // 2026-12-09, item 12 — `go('/?tab=$i')` alone re-used the
        // shell route under the chat with its previous tab, so the
        // user landed back on the Chats list instead of the tapped
        // tab); the `go` then only pops the chat back to the shell,
        // which already shows the tapped tab. The selected tab is
        // Chats for a DM and Groups for a group chat.
        bottomNavigationBar: NavigationBar(
          selectedIndex: conversation?.isGroup ?? false ? 1 : 0,
          onDestinationSelected: (int i) {
            homeTabNotifier.value = i;
            context.go('/?tab=$i');
          },
          destinations: <NavigationDestination>[
            NavigationDestination(
              icon: const Icon(Icons.chat_bubble_outline_rounded),
              selectedIcon: const Icon(Icons.chat_bubble_rounded),
              label: l10n.chats,
            ),
            NavigationDestination(
              icon: const Icon(Icons.group_outlined),
              selectedIcon: const Icon(Icons.group_rounded),
              label: l10n.groups,
            ),
            NavigationDestination(
              icon: const Icon(Icons.auto_awesome_outlined),
              selectedIcon: const Icon(Icons.auto_awesome_rounded),
              label: l10n.blabaxAi,
            ),
            NavigationDestination(
              icon: const Icon(Icons.collections_outlined),
              selectedIcon: const Icon(Icons.collections_rounded),
              label: l10n.myBlablaX,
            ),
            NavigationDestination(
              icon: const Icon(Icons.person_outline_rounded),
              selectedIcon: const Icon(Icons.person_rounded),
              label: l10n.profile,
            ),
            NavigationDestination(
              icon: const Icon(Icons.settings_outlined),
              selectedIcon: const Icon(Icons.settings_rounded),
              label: l10n.settings,
            ),
          ],
        ),
        body: Stack(
          children: <Widget>[
            Column(
              children: <Widget>[
                _ChatHeader(
                  title: title,
                  subtitle: subtitle,
                  avatarUrl: conversation?.avatarUrl,
                  searching: _searching,
                  searchController: _searchController,
                  onToggleSearch: () {
                    setState(() {
                      _searching = !_searching;
                      if (!_searching) {
                        _searchQuery = '';
                        _searchController.clear();
                      }
                    });
                  },
                  onSearchChanged: (String query) {
                    setState(() => _searchQuery = query);
                  },
                  onDisappearing: conversation == null
                      ? null
                      : () => _showDisappearingDialog(conversation),
                ),
                const ConnectionStatusBanner(),
                OfflineBanner(isOffline: _isOffline),
                if (disappearingSeconds != null)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: BlablaXSpace.md,
                      vertical: BlablaXSpace.xs,
                    ),
                    color: Theme.of(context)
                        .colorScheme
                        .surfaceContainerHighest
                        .withOpacity(0.6),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        const Icon(Icons.timer_outlined, size: 16),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            _disappearingActiveLabel(disappearingSeconds, l10n),
                            style: Theme.of(context).textTheme.bodySmall,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),
                Expanded(
                  child: messagesAsync.when(
                    loading: () => Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          const CircularProgressIndicator(),
                          const SizedBox(height: BlablaXSpace.lg),
                          Text(l10n.loading),
                        ],
                      ),
                    ),
                    error: (Object error, StackTrace stackTrace) => Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          Text('Could not load messages.\n${error.toString()}'),
                          const SizedBox(height: 16),
                          FilledButton(
                            onPressed: () => ref
                                .read(
                                    messagesProvider(_conversationId).notifier)
                                .refresh(),
                            child: const Text('Retry'),
                          ),
                        ],
                      ),
                    ),
                    data: (List<Message> messages) {
                      // A conversation with no real messages but saved
                      // private @AI Q&A still shows the Q&A (fix round
                      // 2, item 4) — the empty state is only for a chat
                      // with nothing at all.
                      if (messages.isEmpty && _privateAiQa.isEmpty) {
                        return DolphinEmptyState(
                          title: l10n.emptyMessages,
                          subtitle: l10n.emptyMessagesHint,
                        );
                      }
                      // Private group @AI Q&A (fix round, item 17):
                      // local-only bubbles live in screen state, never
                      // in the provider list — merged here for display
                      // only, so a refresh can never wipe them and they
                      // can never leak to the server. They sit at the
                      // newest end, after the real messages.
                      final List<Message> allMessages =
                          <Message>[...messages, ..._privateAiQa];
                      // In-chat search: filter the loaded messages by text
                      // (case-insensitive). A dolphin has no text, so it
                      // never matches — the same rule as the backend search.
                      final String query = _searchQuery.trim().toLowerCase();
                      final List<Message> visible = query.isEmpty
                          ? allMessages
                          : allMessages
                              .where(
                                (Message m) => (m.text ?? '')
                                    .toLowerCase()
                                    .contains(query),
                              )
                              .toList();
                      if (visible.isEmpty) {
                        return Center(
                          child: Text(l10n.searchNoMatches),
                        );
                      }
                      // Starred-hub deep link: once the target message is
                      // rendered, scroll it into view (once only — see
                      // [_jumpedToTarget]). Checked here, not in a listener,
                      // so it also fires when the messages were already
                      // cached before this screen built.
                      final String? targetMessageId = widget.targetMessageId;
                      if (targetMessageId != null &&
                          !_jumpedToTarget &&
                          messages
                              .any((Message m) => m.id == targetMessageId)) {
                        _jumpedToTarget = true;
                        WidgetsBinding.instance.addPostFrameCallback(
                          (_) => _jumpToMessage(targetMessageId),
                        );
                      } else if (targetMessageId != null && !_jumpedToTarget) {
                        // Starred-hub deep link to an older message: the
                        // initial page only holds the latest 50, so keep
                        // loading older pages until the target is in the
                        // list — or history runs out, and the chat stays
                        // at the newest message. Guarded by
                        // isLoadingOlder so one page loads at a time.
                        final notifier = ref.read(
                          messagesProvider(_conversationId).notifier,
                        );
                        if (notifier.hasMoreOlder && !notifier.isLoadingOlder) {
                          WidgetsBinding.instance.addPostFrameCallback((_) {
                            if (mounted) {
                              unawaited(notifier.loadOlderMessages());
                            }
                          });
                        } else if (!notifier.hasMoreOlder) {
                          _jumpedToTarget = true;
                        }
                      }
                      // Citation / quote jump to an older message (fix
                      // round, item 16): same paging as the deep link
                      // above — keep loading until the target appears,
                      // then jump; give up when history runs out.
                      final String? pendingJumpId = _pendingJumpId;
                      if (pendingJumpId != null &&
                          messages.any(
                              (Message m) => m.id == pendingJumpId)) {
                        _pendingJumpId = null;
                        WidgetsBinding.instance.addPostFrameCallback(
                          (_) => _jumpToMessage(pendingJumpId),
                        );
                      } else if (pendingJumpId != null) {
                        final notifier = ref.read(
                          messagesProvider(_conversationId).notifier,
                        );
                        if (notifier.hasMoreOlder && !notifier.isLoadingOlder) {
                          WidgetsBinding.instance.addPostFrameCallback((_) {
                            if (mounted) {
                              unawaited(notifier.loadOlderMessages());
                            }
                          });
                        } else if (!notifier.hasMoreOlder) {
                          _pendingJumpId = null;
                        }
                      }
                      // Open at the LAST message (fix round, item 11):
                      // on the first data load, jump to the newest
                      // message once (unless a deep link is jumping
                      // elsewhere). The reversed list normally anchors
                      // there already; this guarantees it even when the
                      // first frame laid out before the data arrived.
                      if (!_jumpedToBottomOnOpen &&
                          targetMessageId == null &&
                          pendingJumpId == null &&
                          messages.isNotEmpty) {
                        _jumpedToBottomOnOpen = true;
                        WidgetsBinding.instance.addPostFrameCallback(
                          (_) => _scrollToBottom(),
                        );
                      }
                      // Newest at the bottom: the list is reversed so the input
                      // bar stays anchored and new messages appear above it.
                      // While searching, the filtered list is shown instead.
                      final List<Message> reversed = visible.reversed.toList();
                      // An older page loading shows a small spinner at the
                      // far (oldest) end of the reversed list.
                      final bool loadingOlder = ref
                          .read(messagesProvider(_conversationId).notifier)
                          .isLoadingOlder;
                      return ListView.builder(
                        controller: _scrollController,
                        reverse: true,
                        itemCount: reversed.length + (loadingOlder ? 1 : 0),
                        itemBuilder: (BuildContext context, int index) {
                          if (index == reversed.length) {
                            return const Padding(
                              padding: EdgeInsets.symmetric(vertical: 12),
                              child: Center(
                                child: SizedBox(
                                  width: 20,
                                  height: 20,
                                  child:
                                      CircularProgressIndicator(strokeWidth: 2),
                                ),
                              ),
                            );
                          }
                          final Message rawMessage = reversed[index];
                          // The "Forwarded" label (item 58): the backend
                          // stores no flag, so a reloaded message gets it
                          // from the local forwarded-ids set.
                          final Message message = rawMessage.forwarded ||
                                  _forwardedIds.contains(rawMessage.id)
                              ? rawMessage.copyWith(forwarded: true)
                              : rawMessage;
                          final bool isMine = message.senderId.isNotEmpty &&
                              message.senderId == currentUserId;
                          final String? replySenderName =
                              message.replyTo == null
                                  ? null
                                  : message.replyTo!.senderId == currentUserId
                                      ? (_isArabic ? 'أنت' : 'You')
                                      : message.replyTo!.senderId == otherUserId
                                          ? title
                                          : message.replyTo!.senderId;
                          return MessageBubble(
                            key: _messageKeys.putIfAbsent(
                              message.id,
                              () => GlobalKey(),
                            ),
                            message: message,
                            isMine: isMine,
                            onLongPress: () =>
                                _showMessageActions(message, isMine),
                            onToggleReaction: (String emoji) =>
                                _toggleReaction(message, emoji),
                            onQuoteTap: _jumpToMessage,
                            // @AI citations (fix round, item 16): a
                            // "Source" chip under an AI reply scrolls to
                            // the source message (paging older history
                            // when it is not loaded yet — see
                            // [_jumpToMessage]).
                            onCitationTap: _jumpToMessage,
                            replySenderName: replySenderName,
                            onRetry: message.status == MessageStatus.failed
                                ? () {
                                    // TODO: retry re-sends as a new message until
                                    // the backend adds an idempotency key (see
                                    // ChatNotifier.retryMessage).
                                    ref
                                        .read(messagesProvider(_conversationId)
                                            .notifier)
                                        .retryMessage(message);
                                  }
                                : null,
                            isVoiceNotePlaying:
                                _playingVoiceMessageId == message.id,
                            onPlayVoiceNote: message.type == MessageType.voice
                                ? () {
                                    // Real playback lives in VoiceNoteBubble
                                    // (just_audio); this only tracks which bubble
                                    // is playing so one note plays at a time.
                                    setState(() {
                                      _playingVoiceMessageId =
                                          _playingVoiceMessageId == message.id
                                              ? null
                                              : message.id;
                                    });
                                  }
                                : null,
                            transcript: _transcripts[message.id],
                            transcriptLocaleLabel: _transcripts[message.id] ==
                                    null
                                ? null
                                : findTranscriptionLocale(
                                    _transcripts[message.id]!.requestedLocale,
                                  ).label,
                            isTranscribing:
                                _transcribingIds.contains(message.id),
                            onTranscribe: message.type == MessageType.voice &&
                                    message.mediaUrl != null
                                ? () => _transcribe(message)
                                : null,
                          );
                        },
                      );
                    },
                  ),
                ),
                TypingIndicator(usernames: typingNames),
                // Upload progress (batch B): shown while an attachment
                // uploads, above the composer.
                if (_uploading)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      BlablaXSpace.md,
                      BlablaXSpace.xs,
                      BlablaXSpace.md,
                      0,
                    ),
                    child: Row(
                      children: <Widget>[
                        Expanded(
                          child: LinearProgressIndicator(
                            value: _uploadProgress,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          l10n.uploading,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                // Private group @AI answer in flight (fix round,
                // item 17): a thin progress line above the composer
                // while the (local-only) answer is fetched.
                if (_privateAiLoading)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      BlablaXSpace.md,
                      BlablaXSpace.xs,
                      BlablaXSpace.md,
                      0,
                    ),
                    child: Row(
                      children: <Widget>[
                        const Expanded(
                          child: LinearProgressIndicator(),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          l10n.chat_askAiPrivateThinking,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                if (_editingMessage != null || _replyTo != null)
                  _ComposerPreview(
                    label: _editingMessage != null ? l10n.edit : l10n.reply,
                    senderName: _editingMessage != null
                        ? (_isArabic ? 'أنت' : 'You')
                        : (_replyTo!.senderId == currentUserId
                            ? (_isArabic ? 'أنت' : 'You')
                            : _replyTo!.senderId == otherUserId
                                ? title
                                : _replyTo!.senderId),
                    text: _editingMessage?.text ?? _replyTo?.text ?? '',
                    onCancel: () {
                      // Cancelling an edit clears the prefilled composer text;
                      // cancelling a reply keeps whatever was typed.
                      final bool wasEditing = _editingMessage != null;
                      setState(() {
                        _replyTo = null;
                        _editingMessage = null;
                        if (wasEditing) _messageController.clear();
                      });
                    },
                  ),
                // @AI suggestion row (AI round, part 1): above the
                // composer, only while the word being typed starts
                // with "@" (see [_onComposerChanged]). Tapping inserts
                // "@AI " so the user can type the question. Hidden
                // while a voice draft is being reviewed.
                if (_showAiMentionSuggestion && _draftVoicePath == null)
                  _AiMentionSuggestionRow(onTap: _insertAiMention),
                // A finished recording replaces the composer with a review
                // bar (listen / Send / Delete) until it is sent or discarded.
                if (_draftVoicePath != null)
                  VoiceReviewBar(
                    audioPath: _draftVoicePath!,
                    durationSeconds: _draftVoiceSeconds,
                    isPlaying: _isReviewPlaying,
                    onPlay: () =>
                        setState(() => _isReviewPlaying = !_isReviewPlaying),
                    onSend: _sendDraftVoice,
                    onDelete: _discardDraftVoice,
                  )
                else
                  _InputBar(
                    controller: _messageController,
                    focusNode: _composerFocusNode,
                    isRecording: _isRecording,
                    recordSeconds: _recordSeconds,
                    onToggleEmoji: _toggleEmojiPicker,
                    emojiPickerOpen: _emojiPickerVisible,
                    onSend: _send,
                    onAttach: _attach,
                    onToggleRecording: _toggleRecording,
                  ),
                // Emoji / sticker picker panel (WhatsApp-style), below the
                // composer. Hidden while a voice draft is being reviewed.
                if (_isEmojiPickerOpen)
                  EmojiPickerPanel(
                    controller: _messageController,
                    onClose: _closeEmojiPicker,
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Rounded header bar (item 44 reference): a floating rounded bar —
/// back, avatar, title + presence/typing subtitle, search, menu —
/// instead of a full-width AppBar. The search button swaps the title
/// for a real in-chat search field (client-side filter over the loaded
/// messages); the menu carries the existing actions (disappearing
/// messages). Voice / video call entries were removed (reliability
/// round, item 9): LiveKit is not configured and the call screen is a
/// local-only mock, so no button may lead to it. The back button is a
/// real [BackButton] (tooltip "Back") so the system-back behaviour and
/// the existing back-button tests keep working.
class _ChatHeader extends StatelessWidget {
  const _ChatHeader({
    required this.title,
    required this.subtitle,
    required this.avatarUrl,
    required this.searching,
    required this.searchController,
    required this.onToggleSearch,
    required this.onSearchChanged,
    required this.onDisappearing,
  });

  final String title;
  final String? subtitle;
  final String? avatarUrl;
  final bool searching;
  final TextEditingController searchController;
  final VoidCallback onToggleSearch;
  final ValueChanged<String> onSearchChanged;
  final VoidCallback? onDisappearing;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    return SafeArea(
      bottom: false,
      child: Container(
        margin: const EdgeInsets.fromLTRB(
          BlablaXSpace.md,
          BlablaXSpace.md,
          BlablaXSpace.md,
          BlablaXSpace.sm,
        ),
        padding: const EdgeInsets.symmetric(
          horizontal: BlablaXSpace.xs,
          vertical: BlablaXSpace.xs,
        ),
        decoration: BoxDecoration(
          color: isDark
              ? BlablaXColors.surfaceElevatedDark
              : BlablaXColors.surfaceLight,
          borderRadius: BorderRadius.circular(BlablaXRadius.card),
          border: Border.all(
            color: Theme.of(context).colorScheme.outlineVariant,
          ),
          boxShadow: BlablaXShadows.card(isDark: isDark),
        ),
        child: Row(
          children: <Widget>[
            const BackButton(),
            PremiumAvatar(
              label: title,
              imageUrl: avatarUrl,
              radius: 20,
            ),
            const SizedBox(width: BlablaXSpace.sm),
            Expanded(
              child: searching
                  ? TextField(
                      key: const Key('chat-search-field'),
                      controller: searchController,
                      autofocus: true,
                      onChanged: onSearchChanged,
                      // Explicit theme text colour (bug 51), like the
                      // composer field below.
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.onSurface,
                      ),
                      decoration: InputDecoration(
                        hintText: l10n.searchInChat,
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        filled: false,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: BlablaXSpace.sm,
                        ),
                      ),
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Text(
                          title,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context)
                              .textTheme
                              .titleMedium
                              ?.copyWith(
                                fontWeight: FontWeight.w700,
                                // Explicit theme colour (fix round
                                // 2026-12-09, item 5): the chat/group
                                // name must stay readable in light
                                // mode — never inherit a colour from
                                // an ancestor (bug 51 pattern).
                                color: Theme.of(context)
                                    .colorScheme
                                    .onSurface,
                              ),
                        ),
                        if (subtitle != null)
                          Text(
                            subtitle!,
                            style: Theme.of(context)
                                .textTheme
                                .bodySmall
                                ?.copyWith(color: BlablaXColors.teal),
                          ),
                      ],
                    ),
            ),
            IconButton(
              icon: Icon(
                searching ? Icons.close : Icons.search,
              ),
              tooltip: searching ? l10n.cancel : l10n.searchInChat,
              onPressed: onToggleSearch,
            ),
            PopupMenuButton<String>(
              icon: const Icon(Icons.more_vert),
              tooltip: 'Menu',
              onSelected: (String value) {
                switch (value) {
                  case 'disappearing':
                    onDisappearing?.call();
                }
              },
              itemBuilder: (BuildContext context) => <PopupMenuEntry<String>>[
                PopupMenuItem<String>(
                  value: 'disappearing',
                  enabled: onDisappearing != null,
                  child: Row(
                    children: <Widget>[
                      const Icon(Icons.timer_outlined, size: 20),
                      const SizedBox(width: 12),
                      Flexible(
                        child: Text(
                          l10n.disappearingMessages,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Quote/edit preview strip above the composer while replying or editing.
class _ComposerPreview extends StatelessWidget {
  const _ComposerPreview({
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
      color: Theme.of(context)
          .colorScheme
          .surfaceContainerHighest
          .withOpacity(0.6),
      child: Row(
        children: <Widget>[
          const Icon(Icons.reply, size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Text(
                  '$label · $senderName',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: BlablaXColors.teal,
                      ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                // Previewed text in its own direction (first strong
                // character), so an English reply in an Arabic-locale app
                // reads left-to-right.
                Directionality(
                  textDirection:
                      detectTextDirection(text) ?? Directionality.of(context),
                  child: Text(
                    text,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            icon: const Icon(Icons.close, size: 20),
            onPressed: onCancel,
          ),
        ],
      ),
    );
  }
}

/// "@AI" suggestion row above the composer (AI round, part 1).
/// Tapping inserts "@AI " into the composer. The subtitle is a
/// hardcoded bilingual literal (same pattern as the forwarded label
/// in message_bubble.dart) — no new l10n strings in this round.
class _AiMentionSuggestionRow extends StatelessWidget {
  const _AiMentionSuggestionRow({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final bool isArabic = Localizations.localeOf(context).languageCode == 'ar';
    return Material(
      color: Theme.of(context).colorScheme.surfaceContainerHighest.withOpacity(0.6),
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: BlablaXSpace.md,
            vertical: BlablaXSpace.sm,
          ),
          child: Row(
            children: <Widget>[
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.secondaryContainer,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.auto_awesome,
                  size: 16,
                  color: Theme.of(context).colorScheme.onSecondaryContainer,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Text(
                      '@AI',
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                    ),
                    Text(
                      isArabic ? 'اسأل مساعد الذكاء' : 'Ask the AI assistant',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: Theme.of(context).colorScheme.onSurfaceVariant,
                          ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Composer input bar. Stateful so the [TextField] direction follows what
/// the user is typing: the first strong character decides (Latin => LTR,
/// Arabic/Hebrew => RTL), so English typing starts from the left even in
/// an Arabic-locale app. While empty it follows the ambient direction.
///
/// Layout (2026-12-03, Ibrahim: "make the writing bar exactly like the
/// one here" — the white template mockup, in the BLUE theme's
/// colours): ONE single pill, full width with small margins. LEFT end
/// of the pill: a blue "+" (the attach entry point). CENTER: the text
/// field (placeholder `l10n.typeMessage` — "اكتب رسالة..." in Arabic).
/// RIGHT end, INSIDE the same pill: a blue paperclip (attach, same
/// honest action as "+"), a blue mic (record / stop), and the send
/// button at the far right — the gradient send arrow (fix round
/// 2026-12-09, item 4: the dolphin quick-reaction button that used
/// to sit here while the field was empty is gone; Send is always
/// shown). The inner [Row] lays out left-to-right explicitly so
/// the mockup's order holds in every locale (an Arabic RTL ambient
/// would otherwise mirror + to the right); the text field keeps its
/// own per-content direction.
///
/// The mockup has NO camera button in the bar, so it left the bar
/// (flagged for Ibrahim's confirmation): the camera returns via attach
/// (batch B: the attach sheet offers camera photo / camera video). The
/// emoji button is BACK (round 1): it sits inside the pill between the
/// text field and the paperclip, and opens the existing picker panel
/// below the composer.
/// The pill keeps a FIXED 28 px radius ([BlablaXRadius.composerRadius])
/// at every height with [Clip.antiAlias] — a height-growing stadium
/// radius made the text block's corners sit at a different distance
/// from the edge at every height as the text grew.
///
/// While recording (fix round, item 13) the pill collapses to a
/// compact one-line recording box (red dot + timer + Stop) instead of
/// the full two-line composer — it stays small and only the review bar
/// after stopping (and a transcript, once "Show text" is tapped)
/// enlarges anything.
class _InputBar extends StatefulWidget {
  const _InputBar({
    required this.controller,
    required this.focusNode,
    required this.isRecording,
    required this.recordSeconds,
    required this.onToggleEmoji,
    required this.emojiPickerOpen,
    required this.onSend,
    required this.onAttach,
    required this.onToggleRecording,
  });

  final TextEditingController controller;

  /// Focus of the composer field, owned by the chat screen: tapping the
  /// field closes the emoji picker and shows the keyboard again.
  final FocusNode focusNode;
  final bool isRecording;
  final int recordSeconds;

  /// Opens/closes the emoji picker panel below the composer.
  final VoidCallback onToggleEmoji;

  /// True while the picker panel is open (the button shows the
  /// keyboard icon then, so tapping it again brings the keyboard back).
  final bool emojiPickerOpen;

  final VoidCallback onSend;

  /// Attach action, shared by the "+" and the paperclip (both invoke
  /// the same honest attach action — no dead buttons).
  final VoidCallback onAttach;
  final VoidCallback onToggleRecording;

  @override
  State<_InputBar> createState() => _InputBarState();
}

class _InputBarState extends State<_InputBar> {
  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onTextChanged);
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onTextChanged);
    super.dispose();
  }

  void _onTextChanged() => setState(() {});

  @override
  Widget build(BuildContext context) {
    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    final AppLocalizations l10n = AppLocalizations.of(context);
    if (widget.isRecording) {
      // Compact recording box (fix round, item 13): while recording
      // the composer collapses to ONE line — a red dot, the timer,
      // and Stop. The two-line text field, attach, emoji and send stay
      // hidden until recording stops; the review bar (VoiceReviewBar)
      // is what enlarges after stopping, and a transcript only enlarges
      // a voice bubble when "Show text" is tapped.
      final int minutes = widget.recordSeconds ~/ 60;
      final int seconds = widget.recordSeconds % 60;
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            BlablaXSpace.xs,
            BlablaXSpace.xs,
            BlablaXSpace.xs,
            BlablaXSpace.sm,
          ),
          child: Container(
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
            child: Row(
              textDirection: TextDirection.ltr,
              children: <Widget>[
                Padding(
                  padding: const EdgeInsets.only(left: BlablaXSpace.md),
                  child: Icon(
                    Icons.fiber_manual_record,
                    size: 12,
                    color: Theme.of(context).colorScheme.error,
                  ),
                ),
                const SizedBox(width: BlablaXSpace.sm),
                Expanded(
                  child: Text(
                    '$minutes:${seconds.toString().padLeft(2, '0')} · ${l10n.chat_recordingTapToStop}',
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onSurface,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                _ComposerIconButton(
                  icon: Icons.stop,
                  tooltip: 'Stop recording',
                  color: Theme.of(context).colorScheme.error,
                  onPressed: widget.onToggleRecording,
                ),
                const SizedBox(width: BlablaXSpace.xs),
              ],
            ),
          ),
        ),
      );
    }
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          BlablaXSpace.xs,
          BlablaXSpace.xs,
          BlablaXSpace.xs,
          BlablaXSpace.sm,
        ),
        // ONE pill (white mockup, blue colours): white pill on the
        // clean light-blue-white background, full width with small margins.
        child: Container(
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
          // Explicit left-to-right order: "+" at the left end,
          // paperclip / mic / send at the right end, in
          // every locale. (The text field keeps its own direction —
          // see its textDirection below — this only fixes the button
          // order, which an RTL ambient would otherwise mirror.)
          child: Row(
            textDirection: TextDirection.ltr,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: <Widget>[
              _ComposerIconButton(
                icon: Icons.add,
                tooltip: 'Attach file',
                onPressed: widget.onAttach,
              ),
              Expanded(
                child: TextField(
                  controller: widget.controller,
                  focusNode: widget.focusNode,
                  // Explicit theme text colour (bug 51): the
                  // typed text must never inherit a colour from
                  // an ancestor — dark on the light pill, light
                  // on the dark pill, in both themes.
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurface,
                  ),
                  textDirection: detectTextDirection(widget.controller.text) ??
                      Directionality.of(context),
                  // Roomier composer (item 47): two lines tall by
                  // default instead of one, growing to 10 lines
                  // before scrolling internally; Enter inserts a
                  // newline and sending stays on the send button.
                  minLines: 2,
                  maxLines: 10,
                  keyboardType: TextInputType.multiline,
                  textInputAction: TextInputAction.newline,
                  textAlignVertical: TextAlignVertical.center,
                  decoration: InputDecoration(
                    hintText: l10n.typeMessage,
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: BlablaXSpace.sm,
                      vertical: BlablaXSpace.md,
                    ),
                  ),
                ),
              ),
              // Emoji button (round 1 restore): inside the pill
              // between the field and the paperclip — the least
              // disruptive spot; "+" stays left, mic/send stay right.
              // Open state shows the keyboard icon, so the same button
              // closes the panel and brings the keyboard back.
              _ComposerIconButton(
                key: const Key('composerEmojiButton'),
                icon: widget.emojiPickerOpen
                    ? Icons.keyboard_outlined
                    : Icons.emoji_emotions_outlined,
                tooltip: l10n.emoji,
                onPressed: widget.onToggleEmoji,
              ),
              // Paperclip: the same attach action as "+" (mockup
              // shows both; neither is dead).
              _ComposerIconButton(
                icon: Icons.attach_file_outlined,
                tooltip: 'Attach file',
                onPressed: widget.onAttach,
              ),
              _ComposerIconButton(
                icon: widget.isRecording ? Icons.stop : Icons.mic_outlined,
                tooltip:
                    widget.isRecording ? 'Stop recording' : 'Record voice note',
                color: widget.isRecording
                    ? Theme.of(context).colorScheme.error
                    : null,
                onPressed: widget.onToggleRecording,
              ),
              // The action button lives INSIDE the pill at its far
              // right end: the gradient send arrow (fix round
              // 2026-12-09, item 4 — the dolphin quick-reaction that
              // used to show while the field was empty is gone).
              Padding(
                padding: const EdgeInsets.only(
                  right: BlablaXSpace.sm,
                  bottom: BlablaXSpace.xs,
                  top: BlablaXSpace.xs,
                ),
                child: BubbleMarkButton(
                  size: 44,
                  tooltip: l10n.send,
                  onPressed: widget.onSend,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// One of the composer's in-pill icon buttons ("+", paperclip, mic):
/// a compact 40 px tap target, a BARE blue icon with no disc behind
/// it — the white mockup's icons sit directly on the pill. The
/// default 48 px [IconButton] would eat the width the pill is meant
/// to give the text field. Recording keeps the error-red mic.
class _ComposerIconButton extends StatelessWidget {
  const _ComposerIconButton({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.color,
    super.key,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      icon: Icon(icon, color: color ?? BlablaXColors.blue),
      tooltip: tooltip,
      onPressed: onPressed,
      padding: const EdgeInsets.all(BlablaXSpace.sm),
      constraints: const BoxConstraints.tightFor(width: 40, height: 40),
      style: IconButton.styleFrom(
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
    );
  }
}

/// Review bar for a finished voice recording, shown in place of the
/// composer until the draft is sent or deleted. Playback reuses
/// [VoiceNoteBubble] (same player/progress as a sent voice note); the
/// parent owns the playing flag so only one note plays at a time.
/// Public (not private like [_InputBar]) so widget tests can pump it.
class VoiceReviewBar extends StatelessWidget {
  const VoiceReviewBar({
    required this.audioPath,
    required this.durationSeconds,
    required this.isPlaying,
    required this.onPlay,
    required this.onSend,
    required this.onDelete,
    super.key,
  });

  final String audioPath;
  final int durationSeconds;
  final bool isPlaying;
  final VoidCallback onPlay;
  final VoidCallback onSend;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          BlablaXSpace.xs,
          BlablaXSpace.xs,
          BlablaXSpace.xs,
          BlablaXSpace.sm,
        ),
        child: Row(
          children: <Widget>[
            Expanded(
              child: Container(
                // Same fixed composer radius + clipping as the input bar:
                // the review bar replaces the composer while a voice
                // draft is being reviewed.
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
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: BlablaXSpace.sm,
                    vertical: BlablaXSpace.xs,
                  ),
                  child: VoiceNoteBubble(
                    durationSeconds: durationSeconds,
                    isPlaying: isPlaying,
                    onPlay: onPlay,
                    audioSource: audioPath,
                  ),
                ),
              ),
            ),
            const SizedBox(width: BlablaXSpace.sm),
            IconButton(
              icon: Icon(
                Icons.delete_outline,
                color: Theme.of(context).colorScheme.error,
              ),
              tooltip: 'Delete voice note',
              onPressed: onDelete,
            ),
            const SizedBox(width: BlablaXSpace.xs),
            GradientActionButton(
              icon: Icons.send_rounded,
              tooltip: 'Send voice note',
              size: 52,
              onPressed: onSend,
            ),
          ],
        ),
      ),
    );
  }
}
