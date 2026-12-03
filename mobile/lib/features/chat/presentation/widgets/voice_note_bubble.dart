import 'dart:async';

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
/// Converted-to-MSA text is always labelled and the verbatim original
/// is shown underneath — converted text is never presented as verbatim.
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
    super.key,
  });

  final int durationSeconds;
  final bool isPlaying;
  final VoidCallback onPlay;

  /// Local file path or remote URL of the audio. Null = no audio yet.
  final String? audioSource;

  final TranscriptionResult? transcript;
  final String? transcriptLocaleLabel;
  final bool isTranscribing;
  final VoidCallback? onTranscribe;

  @override
  State<VoiceNoteBubble> createState() => _VoiceNoteBubbleState();
}

class _VoiceNoteBubbleState extends State<VoiceNoteBubble> {
  final AudioPlayer _player = AudioPlayer();
  StreamSubscription<Duration>? _positionSub;
  StreamSubscription<PlayerState>? _playerStateSub;
  Duration _position = Duration.zero;
  Duration? _audioDuration;
  String? _playbackError;
  bool _sourceLoaded = false;

  @override
  void initState() {
    super.initState();
    _playerStateSub = _player.playerStateStream.listen((PlayerState state) {
      if (state.processingState == ProcessingState.completed) {
        // Playback finished: tell the parent so its "playing" flag clears.
        if (widget.isPlaying) widget.onPlay();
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
      }
      setState(() => _playbackError = null);
      await _player.play();
    } catch (e) {
      if (mounted) {
        setState(() => _playbackError = 'Could not play this voice note.');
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
                    _formatDuration(_position) == '0:00'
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
                      style: const TextStyle(fontSize: 11),
                    ),
                    visualDensity: VisualDensity.compact,
                  ),
                // Transcript text in its own direction (same
                // first-strong-character rule as message bubbles).
                Directionality(
                  textDirection: detectTextDirection(transcript.text) ??
                      Directionality.of(context),
                  child: Text(transcript.text),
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
                    transcript.originalText != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      'Original: ${transcript.originalText}',
                      style: Theme.of(context).textTheme.bodySmall,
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
