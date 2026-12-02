import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:blablax/core/errors/app_exceptions.dart';
import 'package:blablax/core/theme/design_tokens.dart';
import 'package:blablax/shared/widgets/premium_widgets.dart';
import 'package:record/record.dart';
import '../../../ai/data/transcription_locales.dart';
import '../../../ai/data/transcription_service.dart';
import '../../../settings/presentation/transcription_settings.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../data/models/message.dart';
import '../providers/chat_provider.dart';
import '../widgets/message_bubble.dart';
import '../widgets/offline_banner.dart';
import '../widgets/typing_indicator.dart';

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

  @override
  void dispose() {
    _recordTimer?.cancel();
    _recorder.dispose();
    _messageController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  String get _conversationId => widget.conversationId;

  Future<void> _send() async {
    final String text = _messageController.text;
    if (text.trim().isEmpty) return;
    final String currentUserId =
        ref.read(authProvider).user?.id ?? '';
    _messageController.clear();
    try {
      await ref
          .read(messagesProvider(_conversationId).notifier)
          .sendText(text, senderId: currentUserId);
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

  @override
  Widget build(BuildContext context) {
    final AsyncValue<List<Message>> messagesAsync =
        ref.watch(messagesProvider(_conversationId));
    final AsyncValue<List<Conversation>> conversationsAsync =
        ref.watch(conversationsProvider);
    final List<String> typingNames =
        ref.watch(typingNamesProvider(_conversationId));
    final String currentUserId = ref.watch(authProvider).user?.id ?? '';

    final Conversation? conversation = conversationsAsync.valueOrNull
        ?.where((Conversation c) => c.id == _conversationId)
        .firstOrNull;
    final String title = conversation?.title.isEmpty ?? true
        ? 'Chat'
        : conversation!.title;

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
                  if (typingNames.isNotEmpty)
                    Text(
                      'typing…',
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
                    return MessageBubble(
                      message: message,
                      isMine: isMine,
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
