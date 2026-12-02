import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:blablax/core/errors/app_exceptions.dart';
import 'package:blablax/core/theme/design_tokens.dart';
import 'package:blablax/l10n/gen/app_localizations.dart';
import 'package:blablax/shared/widgets/premium_widgets.dart';
import 'package:record/record.dart';
import '../../../ai/data/transcription_locales.dart';
import '../../../ai/data/transcription_service.dart';
import '../../../settings/presentation/transcription_settings.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../data/models/message.dart';
import '../providers/chat_provider.dart';
import '../providers/realtime_chat.dart';
import '../widgets/message_bubble.dart';
import '../widgets/offline_banner.dart';
import '../widgets/typing_indicator.dart';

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

class ChatScreen extends ConsumerStatefulWidget {
  const ChatScreen({required this.conversationId, super.key});

  final String conversationId;

  @override
  ConsumerState<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends ConsumerState<ChatScreen> {
  final _messageController = TextEditingController();
  final _scrollController = ScrollController();
  bool _isRecording = false;
  String? _playingVoiceMessageId;

  /// Voice recording (Council proposal 3, prerequisite step): `record`
  /// captures to a temp file on this device; playback uses `just_audio`
  /// (see VoiceNoteBubble). The file is sent as the message's media
  /// reference — see ChatNotifier.sendVoice for the cross-device limit.
  final AudioRecorder _recorder = AudioRecorder();
  Timer? _recordTimer;
  int _recordSeconds = 0;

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

  /// Keys per message id, so tapping a quote can scroll to the original.
  final Map<String, GlobalKey> _messageKeys = <String, GlobalKey>{};

  /// User ids whose presence has already been fetched for this screen.
  final Set<String> _presenceFetchedFor = <String>{};

  /// User id the realtime service was last opened with (for its own-typing
  /// filter); re-opened when the signed-in user becomes known.
  String _realtimeUserId = '';

  @override
  void initState() {
    super.initState();
    _messageController.addListener(_onComposerChanged);
    final String currentUserId = ref.read(authProvider).user?.id ?? '';
    _realtimeUserId = currentUserId;
    // Connects the socket and registers the realtime handlers (typing,
    // presence, message:new/edited/deleted/reaction). Idempotent.
    unawaited(
      ref.read(realtimeChatProvider).openConversation(
            _conversationId,
            currentUserId: currentUserId,
          ),
    );
  }

  @override
  void dispose() {
    _messageController.removeListener(_onComposerChanged);
    ref.read(realtimeChatProvider).closeConversation(_conversationId);
    _recordTimer?.cancel();
    _recorder.dispose();
    _messageController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  String get _conversationId => widget.conversationId;

  bool get _isArabic =>
      Localizations.localeOf(context).languageCode == 'ar';

  /// Reports composer typing to the socket (debounced inside the
  /// realtime service: `typing: true` on first keystroke, `false` after
  /// ~3 s idle). Not sent while editing — the text is prefilled then.
  void _onComposerChanged() {
    if (_editingMessage != null) return;
    ref
        .read(realtimeChatProvider)
        .onComposerChanged(_conversationId, _messageController.text);
  }

  Future<void> _send() async {
    final String text = _messageController.text;
    if (text.trim().isEmpty) return;
    final String currentUserId =
        ref.read(authProvider).user?.id ?? '';
    final Message? editing = _editingMessage;
    final Message? replyTo = _replyTo;
    ref.read(realtimeChatProvider).sendTyping(_conversationId, false);
    _messageController.clear();
    setState(() {
      _replyTo = null;
      _editingMessage = null;
    });
    try {
      if (editing != null) {
        await ref
            .read(messagesProvider(_conversationId).notifier)
            .editMessage(messageId: editing.id, text: text);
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

  void _attach() {
    // TODO: attach flow (image picker + upload via ChatRepository.uploadMedia
    // with the S3 presigned flow) is not implemented yet.
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Not implemented yet')),
    );
  }

  void _openCamera() {
    // TODO: camera capture + upload is not implemented yet.
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Not implemented yet')),
    );
  }

  /// Tap the mic to start recording; tap again to stop and send.
  /// Short recordings (< 1 s) are discarded. Microphone denial and
  /// recorder errors surface as a snackbar — recording never pretends
  /// to have captured audio it did not.
  Future<void> _toggleRecording() async {
    if (_isRecording) {
      await _stopRecordingAndSend();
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

  Future<void> _stopRecordingAndSend() async {
    _recordTimer?.cancel();
    final int seconds = _recordSeconds;
    setState(() => _isRecording = false);
    try {
      final String? path = await _recorder.stop();
      if (path == null || path.isEmpty) return;
      if (seconds < 1) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Recording too short — discarded.'),
          ),
        );
        return;
      }
      final String currentUserId =
          ref.read(authProvider).user?.id ?? '';
      await ref
          .read(messagesProvider(_conversationId).notifier)
          .sendVoice(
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
    final String currentUserId =
        ref.read(authProvider).user?.id ?? '';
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
  void _jumpToMessage(String messageId) {
    final BuildContext? targetContext =
        _messageKeys[messageId]?.currentContext;
    if (targetContext == null) return;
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

  String _timeLabel(DateTime at) {
    return '${at.hour.toString().padLeft(2, '0')}:${at.minute.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final AsyncValue<List<Message>> messagesAsync =
        ref.watch(messagesProvider(_conversationId));
    final AsyncValue<List<Conversation>> conversationsAsync =
        ref.watch(conversationsProvider);
    final AppLocalizations l10n = AppLocalizations.of(context);
    final String currentUserId = ref.watch(authProvider).user?.id ?? '';

    final Conversation? conversation = conversationsAsync.valueOrNull
        ?.where((Conversation c) => c.id == _conversationId)
        .firstOrNull;
    final String title = conversation?.title.isEmpty ?? true
        ? 'Chat'
        : conversation!.title;

    // The signed-in user may only become known after the realtime service
    // was opened (session restore); re-open so own typing events are
    // filtered out.
    if (currentUserId.isNotEmpty && currentUserId != _realtimeUserId) {
      _realtimeUserId = currentUserId;
      unawaited(
        ref.read(realtimeChatProvider).openConversation(
              _conversationId,
              currentUserId: currentUserId,
            ),
      );
    }

    // The other participant in a DM, for presence + typing display names.
    final String? otherUserId =
        (conversation != null && !conversation.isGroup)
            ? conversation.participantIds
                .where((String id) => id != currentUserId)
                .firstOrNull
            : null;
    if (otherUserId != null &&
        !_presenceFetchedFor.contains(otherUserId)) {
      _presenceFetchedFor.add(otherUserId);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        ref.read(realtimeChatProvider).fetchPresenceIfNeeded(otherUserId);
      });
    }

    // Typing display names: the DM partner's id maps to the conversation
    // title; group members fall back to their id until a user-name lookup
    // exists (see typingNamesProvider).
    final Set<String> typingIds =
        ref.watch(typingUsersProvider(_conversationId));
    final List<String> typingNames = typingIds
        .map((String id) => id == otherUserId ? title : id)
        .toList();

    // Presence is only shown as certain while the socket is connected.
    final bool socketConnected = ref.watch(socketConnectedProvider);
    final UserPresence? presence = otherUserId == null
        ? null
        : ref.watch(presenceProvider(otherUserId));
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

    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: <Widget>[
            PremiumAvatar(
              label: title,
              imageUrl: conversation?.avatarUrl,
              radius: 20,
            ),
            const SizedBox(width: BlablaXSpace.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(title, overflow: TextOverflow.ellipsis),
                  if (subtitle != null)
                    Text(
                      subtitle,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: BlablaXColors.teal,
                          ),
                    ),
                ],
              ),
            ),
          ],
        ),
        actions: <Widget>[
          IconButton(
            icon: const Icon(Icons.timer_outlined),
            tooltip: l10n.disappearingMessages,
            onPressed: conversation == null
                ? null
                : () => _showDisappearingDialog(conversation),
          ),
          IconButton(
            icon: const Icon(Icons.videocam_outlined),
            tooltip: 'Video call',
            onPressed: () =>
                context.push('/call/$_conversationId?video=true'),
          ),
          IconButton(
            icon: const Icon(Icons.call_outlined),
            tooltip: 'Voice call',
            onPressed: () => context.push('/call/$_conversationId'),
          ),
        ],
      ),
      body: Column(
        children: <Widget>[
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
              loading: () => const Center(
                child: CircularProgressIndicator(),
              ),
              error: (Object error, StackTrace stackTrace) => Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Text('Could not load messages.\n${error.toString()}'),
                    const SizedBox(height: 16),
                    FilledButton(
                      onPressed: () => ref
                          .read(messagesProvider(_conversationId).notifier)
                          .refresh(),
                      child: const Text('Retry'),
                    ),
                  ],
                ),
              ),
              data: (List<Message> messages) {
                if (messages.isEmpty) {
                  return const Center(
                    child: Text('No messages yet. Say hello!'),
                  );
                }
                // Newest at the bottom: the list is reversed so the input
                // bar stays anchored and new messages appear above it.
                final List<Message> reversed =
                    messages.reversed.toList();
                return ListView.builder(
                  controller: _scrollController,
                  reverse: true,
                  itemCount: reversed.length,
                  itemBuilder: (BuildContext context, int index) {
                    final Message message = reversed[index];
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
                      onLongPress: () => _showMessageActions(message, isMine),
                      onToggleReaction: (String emoji) =>
                          _toggleReaction(message, emoji),
                      onQuoteTap: _jumpToMessage,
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
                      transcriptLocaleLabel:
                          _transcripts[message.id] == null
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
          if (_editingMessage != null || _replyTo != null)
            _ComposerPreview(
              label: _editingMessage != null
                  ? l10n.edit
                  : l10n.reply,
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
          _InputBar(
            controller: _messageController,
            isRecording: _isRecording,
            recordSeconds: _recordSeconds,
            onSend: _send,
            onAttach: _attach,
            onCamera: _openCamera,
            onToggleRecording: _toggleRecording,
          ),
        ],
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
                Text(
                  text,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall,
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

class _InputBar extends StatelessWidget {
  const _InputBar({
    required this.controller,
    required this.isRecording,
    required this.recordSeconds,
    required this.onSend,
    required this.onAttach,
    required this.onCamera,
    required this.onToggleRecording,
  });

  final TextEditingController controller;
  final bool isRecording;
  final int recordSeconds;
  final VoidCallback onSend;
  final VoidCallback onAttach;
  final VoidCallback onCamera;
  final VoidCallback onToggleRecording;

  String get _recordLabel {
    final int minutes = recordSeconds ~/ 60;
    final int seconds = recordSeconds % 60;
    return 'Recording $minutes:${seconds.toString().padLeft(2, '0')} — tap stop to send';
  }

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
          children: <Widget>[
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
                child: Row(
                  children: <Widget>[
                    IconButton(
                      icon: const Icon(Icons.attach_file),
                      tooltip: 'Attach file',
                      onPressed: onAttach,
                    ),
                    IconButton(
                      icon: const Icon(Icons.camera_alt_outlined),
                      tooltip: 'Take photo',
                      onPressed: onCamera,
                    ),
                    Expanded(
                      child: TextField(
                        controller: controller,
                        textInputAction: TextInputAction.send,
                        onSubmitted: (_) => onSend(),
                        decoration: InputDecoration(
                          hintText:
                              isRecording ? _recordLabel : 'Message',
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
                    IconButton(
                      icon: Icon(
                        isRecording ? Icons.stop : Icons.mic_outlined,
                        color: isRecording
                            ? Theme.of(context).colorScheme.error
                            : null,
                      ),
                      tooltip:
                          isRecording ? 'Stop recording' : 'Record voice note',
                      onPressed: onToggleRecording,
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: BlablaXSpace.sm),
            GradientActionButton(
              icon: Icons.send_rounded,
              tooltip: 'Send',
              size: 52,
              onPressed: onSend,
            ),
          ],
        ),
      ),
    );
  }
}
