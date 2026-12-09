import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';

import 'package:blablax/core/utils/text_direction.dart';
import '../../../ai/data/transcription_service.dart';

/// Voice-note bubble: play/pause with real audio playback, a progress
/// bar, the duration, and an optional transcript (Council proposal 3).
///
/// Playback is owned by this widget (`just_audio`); the parent owns
/// *which* bubble is playing ([isPlaying]/[onPlay]) so only one voice
/// note plays at a time. The audio source is [audioSource]: a local
/// file path (recorded on this device) or a remote URL. When there is
/// no source the play button is disabled instead of pretending to play.
///
/// Transcript: the parent passes [transcript] once
/// `POST /ai/transcribe` returns, plus [onTranscribe] to fetch it.
/// Verbatim-first (fix round, item 18): when the backend converted to
/// MSA, the verbatim original is the main text and the conversion is
/// shown below it with its label — converted text is never presented
/// as what was said.
class VoiceNoteBubble extends StatefulWidget {
  const VoiceNoteBubble({
    required this.durationSeconds,
    required this.isPlaying,
    required this.onPlay,
    this.audioSource,
    this.transcript,
    this.transcriptLocaleLabel,
    this.isTranscribing = false,
    this.onTranscribe,
    this.compact = false,
    super.key,
  });

  final int durationSeconds;
  final bool isPlaying;
  final VoidCallback onPlay;

  /// Compact layout (fix round 2, item 3): tighter icon + gaps for a
  /// SENT voice-note bubble, which must read smaller than a received
  /// one. Defaults to false — the recording review bar
  /// (chat_screen.dart) and received bubbles keep the roomy layout
  /// Ibrahim approved.
  final bool compact;

  /// Local file path or remote URL of the audio. Null = no audio yet.
  final String? audioSource;

  final TranscriptionResult? transcript;
  final String? transcriptLocaleLabel;
  final bool isTranscribing;
  final VoidCallback? onTranscribe;

  @override
  State<VoiceNoteBubble> createState() => _VoiceNoteBubbleState();
}

/// The transcript text to show first (fix round, item 18): the
/// verbatim original whenever the backend converted to MSA, so
/// converted text is never presented as what was said. Verbatim
/// transcripts (the default) show as-is. Pure, so it is unit-testable.
String displayTranscriptText(TranscriptionResult result) {
  if (result.convertedToMsa &&
      result.originalText != null &&
      result.originalText!.isNotEmpty) {
    return result.originalText!;
  }
  return result.text;
}

class _VoiceNoteBubbleState extends State<VoiceNoteBubble> {
  final AudioPlayer _player = AudioPlayer();
  StreamSubscription<Duration>? _positionSub;
  StreamSubscription<PlayerState>? _playerStateSub;
  Duration _position = Duration.zero;
  Duration? _audioDuration;
  String? _playbackError;
  bool _sourceLoaded = false;
  // Last processing state seen: just_audio re-broadcasts its current
  // event when play() is called, so without this a stale `completed`
  // event from the finished play would fire again on replay and
  // toggle the parent back to "not playing". Only a fresh transition
  // into `completed` counts as the note finishing.
  ProcessingState? _lastProcessingState;

  @override
  void initState() {
    super.initState();
    _playerStateSub = _player.playerStateStream.listen((PlayerState state) {
      final bool newlyCompleted =
          state.processingState == ProcessingState.completed &&
              _lastProcessingState != ProcessingState.completed;
      _lastProcessingState = state.processingState;
      if (newlyCompleted) {
        // Playback finished: tell the parent so its "playing" flag
        // clears, and REWIND (item 48). just_audio stays in
        // `completed` at the end of the file — calling play() again
        // from there is a no-op until the player is seeked back, so
        // without this the second tap on play did nothing. Seeking
        // here (rather than only at the next play) also resets the
        // progress bar to 0:00 right away.
        if (widget.isPlaying) widget.onPlay();
        unawaited(_player.seek(Duration.zero));
        if (mounted) setState(() => _position = Duration.zero);
      }
    });
    _positionSub = _player.positionStream.listen((Duration position) {
      if (mounted) setState(() => _position = position);
    });
  }

  @override
  void didUpdateWidget(VoiceNoteBubble oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isPlaying != oldWidget.isPlaying) {
      if (widget.isPlaying) {
        _play();
      } else {
        _player.pause();
      }
    }
  }

  Future<void> _play() async {
    final String? source = widget.audioSource;
    if (source == null || source.isEmpty) {
      setState(() => _playbackError = 'No audio file for this voice note.');
      return;
    }
    try {
      if (!_sourceLoaded) {
        if (source.startsWith('http')) {
          await _player.setUrl(source);
        } else {
          await _player.setFilePath(source);
        }
        _audioDuration = _player.duration;
        _sourceLoaded = true;
        // The real duration is only known once the source loads
        // (the server never stores one — bug 49): rebuild so the
        // duration label shows it right away instead of waiting for
        // the next position tick.
        if (mounted) setState(() {});
      }
      setState(() => _playbackError = null);
      // Defensive rewind: if the player finished a previous play and
      // the completion handler has not seeked yet (or the widget was
      // rebuilt), play() from `completed` does nothing — seek first.
      if (_player.processingState == ProcessingState.completed) {
        await _player.seek(Duration.zero);
      }
      await _player.play();
    } catch (e) {
      // First-press failure (item 57, re-opens fix 48 — which only
      // covered REPLAY after a finished note): before this fix a
      // failed load left the parent thinking playback was running —
      // pause icon, no sound, no progress — and the only way out was
      // tapping "pause" on silence. A failed play now (a) clears the
      // loaded flag so a retry reloads instead of replaying a broken
      // source, (b) tells the parent playback stopped so the play
      // icon comes back and the user CAN retry, and (c) says WHY:
      // recordings live in the app cache dir, which Android may clear
      // — a missing local file is the common case for an old note and
      // gets its own message instead of the generic one.
      _sourceLoaded = false;
      if (mounted) {
        final bool missingFile =
            !source.startsWith('http') && !File(source).existsSync();
        setState(() {
          _playbackError = missingFile
              ? 'Audio file not found on this device — it may have been cleared.'
              : 'Could not play this voice note.';
        });
        if (widget.isPlaying) widget.onPlay();
      }
    }
  }

  @override
  void dispose() {
    _positionSub?.cancel();
    _playerStateSub?.cancel();
    _player.dispose();
    super.dispose();
  }

  String _formatDuration(Duration d) {
    final int minutes = d.inMinutes;
    final int seconds = d.inSeconds % 60;
    return '$minutes:${seconds.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final Duration total =
        _audioDuration ?? Duration(seconds: widget.durationSeconds);
    final double progress = total.inMilliseconds > 0
        ? (_position.inMilliseconds / total.inMilliseconds).clamp(0.0, 1.0)
        : 0.0;
    // The server never stores a voice duration (bug 49), so an
    // unknown duration is 0 — never print the misleading "0:00".
    // The slot stays (empty text keeps the line height) until the
    // real duration is known after the first play.
    final bool hasDuration = total.inMilliseconds > 0;
    final bool hasAudio =
        widget.audioSource != null && widget.audioSource!.isNotEmpty;
    final TranscriptionResult? transcript = widget.transcript;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            IconButton(
              icon: Icon(widget.isPlaying ? Icons.pause : Icons.play_arrow),
              onPressed: hasAudio ? widget.onPlay : null,
              tooltip: hasAudio
                  ? (widget.isPlaying ? 'Pause' : 'Play voice note')
                  : 'No audio file',
              // Compact sent bubbles get a smaller tap target + no
              // default 8 px padding, so the row reads visibly tighter.
              padding: widget.compact ? EdgeInsets.zero : null,
              constraints: widget.compact
                  ? const BoxConstraints.tightFor(width: 36, height: 36)
                  : null,
            ),
            Flexible(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  LinearProgressIndicator(
                    value: progress,
                    minHeight: 4,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    !hasDuration
                        ? ''
                        : _formatDuration(_position) == '0:00'
                            ? _formatDuration(total)
                            : '${_formatDuration(_position)} / ${_formatDuration(total)}',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
          ],
        ),
        if (_playbackError != null)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              _playbackError!,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.error,
                  ),
            ),
          ),
        if (widget.isTranscribing)
          const Padding(
            padding: EdgeInsets.only(top: 8),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
                SizedBox(width: 8),
                Text('Transcribing…'),
              ],
            ),
          )
        else if (transcript != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                if (widget.transcriptLocaleLabel != null)
                  Chip(
                    label: Text(
                      widget.transcriptLocaleLabel!,
                      // Explicit theme colour (bug 51): the label
                      // inherits the bubble's DefaultTextStyle, which
                      // is WHITE for the sender's own voice note — but
                      // the chip itself is a pale surface in light
                      // mode, so white-on-pale was invisible.
                      style: TextStyle(
                        fontSize: 11,
                        color: Theme.of(context).colorScheme.onSurface,
                      ),
                    ),
                    visualDensity: VisualDensity.compact,
                  ),
                // Transcript text in its own direction (same
                // first-strong-character rule as message bubbles).
                // Verbatim-first (fix round, item 18): when the
                // backend converted the transcript to MSA, the
                // VERBATIM original is the main text — converted text
                // is never shown as if it were what was said. The
                // conversion follows below, with its label.
                Directionality(
                  textDirection: detectTextDirection(
                        displayTranscriptText(transcript),
                      ) ??
                      Directionality.of(context),
                  child: Text(displayTranscriptText(transcript)),
                ),
                // Low-confidence transcript (diagnosed 2026-12-09):
                // Whisper hallucinated on recordings that are mostly
                // handling rumble instead of speech. The text is still
                // shown — it is never hidden — but it must not be
                // presented as what was said: warn, and say what to do
                // (re-record close to the microphone).
                if (transcript.lowConfidence)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Icon(
                          Icons.warning_amber_rounded,
                          size: 16,
                          color: Theme.of(context).colorScheme.error,
                        ),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            'Unclear recording — this text may be wrong. Try speaking closer to the microphone.',
                            style: Theme.of(context)
                                .textTheme
                                .bodySmall
                                ?.copyWith(
                                  color:
                                      Theme.of(context).colorScheme.error,
                                ),
                          ),
                        ),
                      ],
                    ),
                  ),
                if (transcript.convertedToMsa &&
                    transcript.convertedLabel != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      transcript.convertedLabel!,
                      style: Theme.of(context)
                          .textTheme
                          .bodySmall
                          ?.copyWith(fontStyle: FontStyle.italic),
                    ),
                  ),
                if (transcript.convertedToMsa &&
                    transcript.originalText != null &&
                    transcript.originalText!.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Directionality(
                      textDirection: detectTextDirection(transcript.text) ??
                          Directionality.of(context),
                      child: Text(
                        transcript.text,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ),
                  ),
              ],
            ),
          )
        else if (widget.onTranscribe != null && hasAudio)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: TextButton.icon(
              onPressed: widget.onTranscribe,
              icon: const Icon(Icons.text_fields, size: 16),
              label: const Text('Show text'),
            ),
          ),
      ],
    );
  }
}
