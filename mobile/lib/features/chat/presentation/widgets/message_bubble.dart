import 'package:flutter/material.dart';
import 'package:blablax/core/theme/design_tokens.dart';
import '../../../ai/data/transcription_service.dart';
import '../../data/models/message.dart';
import 'voice_note_bubble.dart';

/// A single message bubble. Renders text, image, file and voice messages,
/// shows delivery-status ticks for the sender's own messages, a timestamp,
/// and a retry affordance for failed messages.
///
/// Image rendering uses [Image.network] directly: `cached_network_image`
/// is not assumed to be in pubspec (another agent owns it), so there is no
/// import of it here.
/// TODO: switch the image branch to `CachedNetworkImage` with a placeholder
/// and error widget once the dependency is confirmed in pubspec.yaml.
class MessageBubble extends StatelessWidget {
  const MessageBubble({
    required this.message,
    required this.isMine,
    this.onRetry,
    this.onPlayVoiceNote,
    this.isVoiceNotePlaying = false,
    this.transcript,
    this.transcriptLocaleLabel,
    this.isTranscribing = false,
    this.onTranscribe,
    super.key,
  });

  final Message message;
  final bool isMine;

  /// Called when the user taps retry on a failed message. If null, the
  /// retry affordance is not shown.
  final VoidCallback? onRetry;

  /// Called when the user taps play on a voice note. Playback itself is
  /// not wired yet — see [VoiceNoteBubble].
  final VoidCallback? onPlayVoiceNote;
  final bool isVoiceNotePlaying;

  /// Voice-note transcript (Council proposal 3), when one was fetched.
  final TranscriptionResult? transcript;

  /// Human label for the transcript's language/dialect, e.g. "ar-JO".
  final String? transcriptLocaleLabel;

  /// True while a transcription request is in flight.
  final bool isTranscribing;

  /// Called when the user taps "Show text" on a voice note. Null hides
  /// the action (e.g. when there is no audio source to transcribe).
  final VoidCallback? onTranscribe;

  String _timeLabel(DateTime createdAt) {
    final int hour = createdAt.hour;
    final int minute = createdAt.minute;
    return '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';
  }

  Widget _statusIcon(BuildContext context) {
    if (!isMine) return const SizedBox.shrink();
    // Read receipts are teal on plain surfaces; on the gradient own
    // bubble they are white so they stay legible.
    final Color color = message.status == MessageStatus.read
        ? (isMine ? Colors.white : BlablaXColors.readReceipt)
        : (isMine
            ? Colors.white.withOpacity(0.75)
            : Theme.of(context).colorScheme.onSurfaceVariant);
    switch (message.status) {
      case MessageStatus.sending:
        return Icon(Icons.schedule, size: 16, color: color);
      case MessageStatus.sent:
        return Icon(Icons.check, size: 16, color: color);
      case MessageStatus.delivered:
        return Icon(Icons.done_all, size: 16, color: color);
      case MessageStatus.read:
        return Icon(Icons.done_all, size: 16, color: color);
      case MessageStatus.failed:
        return const Icon(Icons.error_outline, size: 16, color: Colors.red);
    }
  }

  Widget _content(BuildContext context) {
    switch (message.type) {
      case MessageType.image:
        if (message.mediaUrl == null) {
          return const Text('[Image unavailable]');
        }
        return ClipRRect(
          borderRadius: BorderRadius.circular(BlablaXRadius.md),
          child: Image.network(
            message.mediaUrl!,
            width: 200,
            fit: BoxFit.cover,
            errorBuilder:
                (BuildContext context, Object error, StackTrace? stackTrace) {
              return const SizedBox(
                width: 200,
                height: 120,
                child: Center(child: Icon(Icons.broken_image_outlined)),
              );
            },
          ),
        );
      case MessageType.video:
        // TODO: video playback is not wired; show a placeholder tile with
        // the file name instead of pretending the video plays.
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            const Icon(Icons.play_circle_outline),
            const SizedBox(width: 8),
            Flexible(
              child: Text(message.text ?? 'Video message'),
            ),
          ],
        );
      case MessageType.file:
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            const Icon(Icons.insert_drive_file_outlined),
            const SizedBox(width: 8),
            Flexible(
              child: Text(message.text ?? 'File attachment'),
            ),
          ],
        );
      case MessageType.voice:
        return VoiceNoteBubble(
          durationSeconds: message.durationSeconds ?? 0,
          isPlaying: isVoiceNotePlaying,
          onPlay: onPlayVoiceNote ?? () {},
          audioSource: message.mediaUrl,
          transcript: transcript,
          transcriptLocaleLabel: transcriptLocaleLabel,
          isTranscribing: isTranscribing,
          onTranscribe: onTranscribe,
        );
      case MessageType.system:
        return Text(
          message.text ?? '',
          style: Theme.of(context).textTheme.bodySmall,
          textAlign: TextAlign.center,
        );
      case MessageType.text:
        return Text(message.text ?? '');
    }
  }

  @override
  Widget build(BuildContext context) {
    if (message.type == MessageType.system) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 32),
        child: Center(child: _content(context)),
      );
    }

    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    // Fixed bubble fill by message type (Council proposal 2): text own
    // bubbles use the brand gradient, voice notes use the fixed teal
    // gradient, incoming bubbles use a fixed surface. Colours never
    // change with time of day or message age.
    final ({LinearGradient? gradient, Color? color}) fill =
        BlablaXColors.bubbleFillFor(
      isMine: isMine,
      isVoice: message.type == MessageType.voice,
      isDark: isDark,
    );
    final Alignment alignment =
        isMine ? Alignment.centerRight : Alignment.centerLeft;

    return Align(
      alignment: alignment,
      child: Container(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.of(context).size.width * 0.78,
        ),
        margin: const EdgeInsets.symmetric(
          vertical: BlablaXSpace.xs,
          horizontal: BlablaXSpace.md,
        ),
        padding: const EdgeInsets.symmetric(
          vertical: BlablaXSpace.sm + 2,
          horizontal: BlablaXSpace.lg,
        ),
        decoration: BoxDecoration(
          gradient: fill.gradient,
          color: fill.color,
          borderRadius: BlablaXRadius.bubbleRadius(isMine: isMine),
          boxShadow: BlablaXShadows.card(isDark: isDark),
          border: fill.gradient == null
              ? Border.all(
                  color: Theme.of(context).colorScheme.outlineVariant,
                )
              : null,
        ),
        child: DefaultTextStyle(
          style: TextStyle(
            color: isMine
                ? Colors.white
                : Theme.of(context).colorScheme.onSurface,
          ),
          child: Column(
            crossAxisAlignment:
                isMine ? CrossAxisAlignment.end : CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              _content(context),
              const SizedBox(height: 4),
              // Status corner: FIXED bottom-end position, high contrast,
              // no animation (Council proposal 2). The time + ticks sit in
              // a subtle pill so they stay legible on any bubble fill.
              Align(
                alignment: AlignmentDirectional.bottomEnd,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: (isMine
                            ? Colors.black
                            : Theme.of(context).colorScheme.onSurface)
                        .withOpacity(0.12),
                    borderRadius: BorderRadius.circular(BlablaXRadius.pill),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Text(
                        _timeLabel(message.createdAt),
                        style:
                            Theme.of(context).textTheme.bodySmall?.copyWith(
                                  color: isMine
                                      ? Colors.white.withOpacity(0.95)
                                      : Theme.of(context)
                                          .colorScheme
                                          .onSurface,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                ),
                      ),
                      const SizedBox(width: 4),
                      _statusIcon(context),
                    ],
                  ),
                ),
              ),
              if (message.status == MessageStatus.failed && onRetry != null)
                TextButton.icon(
                  onPressed: onRetry,
                  icon: const Icon(Icons.refresh, size: 16),
                  label: const Text('Retry'),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
