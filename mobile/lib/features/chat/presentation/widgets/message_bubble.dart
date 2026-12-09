import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:blablax/core/theme/design_tokens.dart';
import 'package:blablax/core/utils/text_direction.dart';
import 'package:blablax/core/utils/time_format.dart';
import 'package:blablax/features/media/presentation/widgets/full_screen_image_viewer.dart';
import 'package:blablax/features/media/presentation/widgets/video_message_bubble.dart';
import 'package:blablax/l10n/gen/app_localizations.dart';
import '../../../ai/data/transcription_service.dart';
import '../../data/models/message.dart';
import 'dolphin_widgets.dart';
import 'tailed_bubble.dart';
import 'voice_note_bubble.dart';

/// A single message bubble. Renders text, image, video, file and voice
/// messages, shows delivery-status ticks for the sender's own messages,
/// a timestamp, and a retry affordance for failed messages.
///
/// Image rendering uses [CachedNetworkImage] (placeholder + error
/// tile); tapping an image opens the full-screen viewer. Video
/// messages render inline via [VideoMessageBubble] (lazy player,
/// play/pause + progress). A `mediaUrl` that is a local file path is
/// an optimistic / unsent message and renders from disk.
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
    this.onLongPress,
    this.onToggleReaction,
    this.onQuoteTap,
    this.onCitationTap,
    this.replySenderName,
    super.key,
  });

  final Message message;
  final bool isMine;

  /// Called on long-press: the chat screen opens the actions sheet
  /// (emoji picker + Reply / Edit / Delete). Null disables long-press.
  final VoidCallback? onLongPress;

  /// Called when a reaction chip is tapped (toggles that emoji for the
  /// signed-in user). Null hides the tap affordance.
  final ValueChanged<String>? onToggleReaction;

  /// Called with the quoted message's id when the quote above the bubble
  /// is tapped, so the chat screen can scroll to the original.
  final ValueChanged<String>? onQuoteTap;

  /// Called with a citation's message id when a "Source" chip under an
  /// @AI reply is tapped, so the chat screen can scroll to the source
  /// message. Null hides the tap affordance (chips still render).
  final ValueChanged<String>? onCitationTap;

  /// Display name of the quoted message's sender ("You" / conversation
  /// title in a DM). Falls back to the sender id when null.
  final String? replySenderName;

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

  String _timeLabel(DateTime createdAt) => formatTimeOfDay(createdAt);

  Widget _statusIcon(BuildContext context, {bool onBareBackground = false}) {
    if (!isMine) return const SizedBox.shrink();
    // Read receipts are teal on plain surfaces; on the gradient own
    // bubble they are white so they stay legible. On the BARE chat
    // background (dolphin messages, no bubble) white is invisible in
    // light mode — there the ticks use the theme's secondary text
    // colour, which reads on the clean light base and on dark blue-black alike.
    final bool useWhite = isMine && !onBareBackground;
    final Color color = message.status == MessageStatus.read
        ? (useWhite ? Colors.white : BlablaXColors.readReceipt)
        : (useWhite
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

  /// The quoted original above a reply bubble. Rendered only when
  /// [Message.replyTo] is non-null — when the original was deleted the
  /// backend sends `replyTo: null` and no quote (and no placeholder) is
  /// shown at all.
  Widget _quote(BuildContext context) {
    final QuotedMessage quoted = message.replyTo!;
    final String senderName = replySenderName ?? quoted.senderId;
    final String content = (quoted.content == null || quoted.content!.isEmpty)
        ? ''
        : quoted.content!;
    return InkWell(
      onTap: onQuoteTap == null ? null : () => onQuoteTap!(quoted.id),
      borderRadius: BorderRadius.circular(BlablaXRadius.sm),
      child: Container(
        margin: const EdgeInsets.only(bottom: 6),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color:
              (isMine ? Colors.white : Theme.of(context).colorScheme.onSurface)
                  .withOpacity(0.12),
          borderRadius: BorderRadius.circular(BlablaXRadius.sm),
          border: BorderDirectional(
            start: BorderSide(
              color:
                  isMine ? Colors.white.withOpacity(0.7) : BlablaXColors.teal,
              width: 3,
            ),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text(
              senderName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: isMine ? Colors.white : BlablaXColors.teal,
                  ),
            ),
            if (content.isNotEmpty)
              // Per-message direction: an English quote in an Arabic-locale
              // app reads left-to-right, an Arabic one right-to-left.
              Directionality(
                textDirection:
                    detectTextDirection(content) ?? Directionality.of(context),
                child: Text(
                  content,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: isMine
                            ? Colors.white.withOpacity(0.85)
                            : Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  /// Reaction chips under the bubble (emoji + count). A chip the user
  /// reacted with is highlighted; tapping any chip toggles that emoji.
  /// [onBareBackground] (dolphin messages, no bubble chrome): the
  /// count is theme text, not white — white is invisible on the light
  /// chat background.
  Widget _reactions(BuildContext context, {bool onBareBackground = false}) {
    if (message.reactions.isEmpty) return const SizedBox.shrink();
    final bool useWhite = isMine && !onBareBackground;
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Wrap(
        spacing: 4,
        runSpacing: 4,
        children: message.reactions.map((MessageReaction reaction) {
          final bool mine = reaction.reactedByMe;
          return InkWell(
            onTap: onToggleReaction == null
                ? null
                : () => onToggleReaction!(reaction.emoji),
            borderRadius: BorderRadius.circular(BlablaXRadius.pill),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
              decoration: BoxDecoration(
                color: mine
                    ? BlablaXColors.teal.withOpacity(0.35)
                    : (useWhite
                            ? Colors.black
                            : Theme.of(context).colorScheme.onSurface)
                        .withOpacity(0.12),
                borderRadius: BorderRadius.circular(BlablaXRadius.pill),
                border: mine
                    ? Border.all(color: BlablaXColors.teal, width: 1)
                    : null,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text(reaction.emoji, style: const TextStyle(fontSize: 13)),
                  const SizedBox(width: 3),
                  Text(
                    '${reaction.count}',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: useWhite
                              ? Colors.white
                              : Theme.of(context).colorScheme.onSurface,
                        ),
                  ),
                ],
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _content(BuildContext context) {
    switch (message.type) {
      case MessageType.image:
        if (message.mediaUrl == null) {
          return Text(AppLocalizations.of(context).imageFailedToLoad);
        }
        final String url = message.mediaUrl!;
        final bool isLocal =
            !url.startsWith('http://') && !url.startsWith('https://');
        final Widget image = isLocal
            ? Image.file(
                File(url),
                width: 200,
                fit: BoxFit.cover,
                errorBuilder: (BuildContext context, Object error,
                    StackTrace? stackTrace) {
                  return const SizedBox(
                    width: 200,
                    height: 120,
                    child: Center(child: Icon(Icons.broken_image_outlined)),
                  );
                },
              )
            : CachedNetworkImage(
                imageUrl: url,
                width: 200,
                fit: BoxFit.cover,
                // Downsample: the bubble is 200 logical px wide, so 600px
                // (x dpr 3) is plenty. Without this, an original-quality
                // photo is decoded at full resolution here AND again in
                // the full-screen viewer — enough to black out the
                // whole Flutter surface on the phone.
                memCacheWidth: 600,
                maxWidthDiskCache: 600,
                placeholder: (BuildContext context, String url) =>
                    const SizedBox(
                  width: 200,
                  height: 120,
                  child: Center(child: CircularProgressIndicator()),
                ),
                errorWidget:
                    (BuildContext context, String url, Object error) =>
                        const SizedBox(
                  width: 200,
                  height: 120,
                  child: Center(child: Icon(Icons.broken_image_outlined)),
                ),
              );
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            ClipRRect(
              borderRadius: BorderRadius.circular(BlablaXRadius.md),
              child: InkWell(
                onTap: () => FullScreenImageViewer.open(
                  context,
                  imageUrl: url,
                  caption: message.text,
                ),
                child: image,
              ),
            ),
            if (message.text != null && message.text!.isNotEmpty) ...<Widget>[
              const SizedBox(height: 6),
              _DirectionalText(message.text!),
            ],
          ],
        );
      case MessageType.video:
        if (message.mediaUrl == null) {
          return Text(AppLocalizations.of(context).videoFailedToLoad);
        }
        return VideoMessageBubble(
          videoUrl: message.mediaUrl!,
          caption: message.text,
        );
      case MessageType.file:
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            const Icon(Icons.insert_drive_file_outlined),
            const SizedBox(width: 8),
            Flexible(
              child: _DirectionalText(message.text ?? 'File attachment'),
            ),
          ],
        );
      case MessageType.voice:
        // Fixed width (bug 49): the voice content used to size itself
        // from its children's intrinsic widths (a min-sized Row with
        // a Flexible progress bar), so its width — and whether the
        // progress bar laid out at all — depended on the intrinsic
        // pass at build time, which differs for items built
        // off-screen during a fast scroll. A fixed width makes the
        // bubble lay out identically on first paint, every time.
        // Fix round 2, item 3: the SENT bubble (light-green) was as
        // wide as a received one — it is narrower now (and compact
        // inside). Received bubbles keep the old width. The recording
        // review bar is a different widget (chat_screen.dart) and is
        // untouched.
        final double voiceWidth = isMine
            ? (MediaQuery.of(context).size.width * 0.42)
                .clamp(150.0, 200.0)
            : (MediaQuery.of(context).size.width * 0.55)
                .clamp(200.0, 260.0);
        return SizedBox(
          width: voiceWidth,
          child: VoiceNoteBubble(
            compact: isMine,
            durationSeconds: message.durationSeconds ?? 0,
            isPlaying: isVoiceNotePlaying,
            onPlay: onPlayVoiceNote ?? () {},
            audioSource: message.mediaUrl,
            transcript: transcript,
            transcriptLocaleLabel: transcriptLocaleLabel,
            isTranscribing: isTranscribing,
            onTranscribe: onTranscribe,
          ),
        );
      case MessageType.system:
        return Text(
          message.text ?? '',
          style: Theme.of(context).textTheme.bodySmall,
          textAlign: TextAlign.center,
        );
      case MessageType.dolphin:
        // Rendered by the dedicated branch in [build] (no bubble
        // chrome, no static image — item 62: the history entry is a
        // minimal static chip, never a sticker); this keeps the switch
        // exhaustive for any other caller.
        return const DolphinMessageChip();
      case MessageType.text:
        return _DirectionalText(message.text ?? '');
    }
  }

  /// The time + ticks (+ starred / edited markers) in their subtle
  /// pill at the bubble's bottom-end corner. Shared by the tailed
  /// bubbles and the dolphin branch below. [onBareBackground] (dolphin
  /// messages, no bubble chrome): every colour is a theme colour, not
  /// white — white text on the bare light chat background is invisible
  /// in light mode (bug 51).
  Widget _statusCorner(BuildContext context, {bool onBareBackground = false}) {
    final bool useWhite = isMine && !onBareBackground;
    return Align(
      alignment: AlignmentDirectional.bottomEnd,
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: 6,
          vertical: 2,
        ),
        decoration: BoxDecoration(
          color: (useWhite
                  ? Colors.black
                  : Theme.of(context).colorScheme.onSurface)
              .withOpacity(0.12),
          borderRadius: BorderRadius.circular(BlablaXRadius.pill),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            // Starred marker: a small gold star at the start
            // of the status corner, next to the time. Subtle
            // (12 px) so the bubble layout and directionality
            // are untouched — it sits inside the existing
            // bottom-end status pill.
            if (message.starredByMe)
              const Padding(
                padding: EdgeInsets.only(right: 4),
                child: Icon(
                  Icons.star,
                  size: 12,
                  color: BlablaXColors.starGold,
                ),
              ),
            if (message.editedAt != null)
              Padding(
                padding: const EdgeInsets.only(right: 4),
                child: Text(
                  AppLocalizations.of(context).edited,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: useWhite
                            ? Colors.white.withOpacity(0.85)
                            : Theme.of(context).colorScheme.onSurface,
                        fontSize: 11,
                        fontStyle: FontStyle.italic,
                      ),
                ),
              ),
            Text(
              _timeLabel(message.createdAt),
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: useWhite
                        ? Colors.white.withOpacity(0.95)
                        : Theme.of(context).colorScheme.onSurface,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
            ),
            const SizedBox(width: 4),
            _statusIcon(context, onBareBackground: onBareBackground),
          ],
        ),
      ),
    );
  }

  /// Small "Forwarded" label above a forwarded message (item 58).
  /// [onBareBackground] (dolphin messages, no bubble chrome): theme
  /// colours, not white — same light-mode rule as the status corner.
  Widget _forwardedLabel(BuildContext context,
      {bool onBareBackground = false}) {
    if (!message.forwarded) return const SizedBox.shrink();
    final bool isArabic = Localizations.localeOf(context).languageCode == 'ar';
    final bool useWhite = isMine && !onBareBackground;
    final Color color = useWhite
        ? Colors.white.withOpacity(0.85)
        : Theme.of(context).colorScheme.onSurfaceVariant;
    return Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(Icons.forward, size: 12, color: color),
          const SizedBox(width: 2),
          Text(
            isArabic ? 'أُعيد توجيهها' : 'Forwarded',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  fontSize: 11,
                  fontStyle: FontStyle.italic,
                  color: color,
                ),
          ),
        ],
      ),
    );
  }

  /// Small "AI" badge above an AI assistant reply (@AI round, part 1):
  /// the reply must never be mistaken for a human's words. Shown only
  /// when [Message.isAiReply] is set by the backend; plain text "AI"
  /// (no localisation needed — the same in both languages).
  Widget _aiBadge(BuildContext context) {
    if (!message.isAiReply) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.secondaryContainer,
          borderRadius: BorderRadius.circular(BlablaXRadius.pill),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(
              Icons.auto_awesome,
              size: 12,
              color: Theme.of(context).colorScheme.onSecondaryContainer,
            ),
            const SizedBox(width: 3),
            Text(
              'AI',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: Theme.of(context).colorScheme.onSecondaryContainer,
                  ),
            ),
          ],
        ),
      ),
    );
  }

  /// Source chips under an @AI reply (fix round, item 16): one
  /// tappable chip per citation — "المصدر" + a short excerpt — that
  /// scrolls to the source message via [onCitationTap]. Rendered only
  /// when the backend attached citations to the reply; nothing when
  /// absent (the common case for human messages and older payloads).
  Widget _citations(BuildContext context) {
    if (!message.isAiReply || message.citations.isEmpty) {
      return const SizedBox.shrink();
    }
    final AppLocalizations l10n = AppLocalizations.of(context);
    final bool useWhite = isMine;
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Wrap(
        spacing: 4,
        runSpacing: 4,
        children: message.citations.map((MessageCitation citation) {
          final String excerpt = (citation.content ?? '').trim();
          final String shortExcerpt = excerpt.length > 40
              ? '${excerpt.substring(0, 40)}…'
              : excerpt;
          final String label = shortExcerpt.isEmpty
              ? l10n.chat_source
              : '${l10n.chat_source}: $shortExcerpt';
          return InkWell(
            key: ValueKey<String>('citation-${citation.messageId}'),
            onTap: onCitationTap == null
                ? null
                : () => onCitationTap!(citation.messageId),
            borderRadius: BorderRadius.circular(BlablaXRadius.pill),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
              decoration: BoxDecoration(
                color: (useWhite
                        ? Colors.white
                        : Theme.of(context).colorScheme.onSurface)
                    .withOpacity(0.12),
                borderRadius: BorderRadius.circular(BlablaXRadius.pill),
                border: Border.all(
                  color: BlablaXColors.teal.withOpacity(0.5),
                  width: 1,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Icon(
                    Icons.link,
                    size: 12,
                    color: useWhite
                        ? Colors.white
                        : Theme.of(context).colorScheme.onSurface,
                  ),
                  const SizedBox(width: 3),
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: useWhite
                              ? Colors.white
                              : Theme.of(context).colorScheme.onSurface,
                        ),
                  ),
                ],
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  /// "Only you can see this" marker for a local-only message (fix
  /// round, item 17 — private group @AI Q&A): the bubble exists solely
  /// on this device, so it is labelled as such and never mistaken for
  /// a message the group can see.
  Widget _localOnlyLabel(BuildContext context) {
    if (!message.localOnly) return const SizedBox.shrink();
    final AppLocalizations l10n = AppLocalizations.of(context);
    final bool useWhite = isMine;
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(
            Icons.lock_outline,
            size: 12,
            color: useWhite
                ? Colors.white.withOpacity(0.85)
                : Theme.of(context).colorScheme.onSurfaceVariant,
          ),
          const SizedBox(width: 3),
          Text(
            l10n.chat_onlyYouCanSee,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  fontSize: 11,
                  fontStyle: FontStyle.italic,
                  color: useWhite
                      ? Colors.white.withOpacity(0.85)
                      : Theme.of(context).colorScheme.onSurfaceVariant,
                ),
          ),
        ],
      ),
    );
  }

  /// The bubble's inner column: quote, content, reactions, status.
  /// Used by the tailed bubble; the dolphin branch reuses the
  /// reactions + status pieces without the bubble chrome.
  Widget _bubbleColumn(BuildContext context) {
    return Column(
      crossAxisAlignment:
          isMine ? CrossAxisAlignment.end : CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        _aiBadge(context),
        _forwardedLabel(context),
        if (message.replyTo != null) _quote(context),
        _content(context),
        _citations(context),
        _localOnlyLabel(context),
        _reactions(context),
        const SizedBox(height: 4),
        // Status corner: FIXED bottom-end position, high contrast,
        // no animation (Council proposal 2). The time + ticks sit in
        // a subtle pill so they stay legible on any bubble fill.
        _statusCorner(context),
        if (message.status == MessageStatus.failed && onRetry != null)
          TextButton.icon(
            onPressed: onRetry,
            icon: const Icon(Icons.refresh, size: 16),
            label: const Text('Retry'),
          ),
      ],
    );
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
    final Alignment alignment =
        isMine ? Alignment.centerRight : Alignment.centerLeft;

    // Dolphin messages (item 42, restyled item 62): no bubble chrome
    // and NO static dolphin image — the list entry is a minimal
    // static chip. Fix round 2026-12-09, item 4: the chip has no tap
    // affordance any more (the swim is gone). Long-press still opens
    // the same action menu (reply / star / delete) as any message.
    // The status corner + reactions use theme colours here
    // (bug 51): white text has no bubble behind it, so in light mode it
    // would be white-on-light and invisible.
    if (message.type == MessageType.dolphin) {
      return Align(
        alignment: alignment,
        child: GestureDetector(
          onLongPress: onLongPress,
          child: Container(
            margin: const EdgeInsets.symmetric(
              vertical: BlablaXSpace.xs,
              horizontal: BlablaXSpace.md,
            ),
            child: Column(
              crossAxisAlignment:
                  isMine ? CrossAxisAlignment.end : CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                _forwardedLabel(context, onBareBackground: true),
                const DolphinMessageChip(),
                _reactions(context, onBareBackground: true),
                const SizedBox(height: 4),
                _statusCorner(context, onBareBackground: true),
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

    // Fixed bubble fill by message type (Council proposal 2): text own
    // bubbles use the blue chat gradient, voice notes use the
    // fixed teal gradient, incoming bubbles use a fixed surface.
    // Colours never change with time of day or message age.
    final ({LinearGradient? gradient, Color? color}) fill =
        BlablaXColors.bubbleFillFor(
      isMine: isMine,
      isVoice: message.type == MessageType.voice,
      isDark: isDark,
    );

    return Align(
      alignment: alignment,
      child: GestureDetector(
        onLongPress: onLongPress,
        child: Container(
          constraints: BoxConstraints(
            maxWidth: MediaQuery.of(context).size.width * 0.78,
          ),
          margin: const EdgeInsets.symmetric(
            vertical: BlablaXSpace.xs,
            horizontal: BlablaXSpace.md,
          ),
          child: TailedBubble(
            isMine: isMine,
            gradient: fill.gradient,
            color: fill.color,
            borderColor: fill.gradient == null
                ? Theme.of(context).colorScheme.outlineVariant
                : null,
            child: DefaultTextStyle(
              style: TextStyle(
                color: isMine
                    ? Colors.white
                    : Theme.of(context).colorScheme.onSurface,
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  vertical: BlablaXSpace.sm + 2,
                  horizontal: BlablaXSpace.lg,
                ),
                child: _bubbleColumn(context),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Message text in its own direction: the first strong character decides
/// (Latin => LTR, Arabic/Hebrew => RTL), so an English message in an
/// Arabic-locale app reads left-to-right instead of inheriting RTL.
/// Falls back to the ambient direction when the text has no strong
/// character (empty, digits only, emoji only).
class _DirectionalText extends StatelessWidget {
  const _DirectionalText(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: detectTextDirection(text) ?? Directionality.of(context),
      child: Text(text),
    );
  }
}
