import 'dart:io';

import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';
import 'package:blablax/core/theme/design_tokens.dart';
import 'package:blablax/l10n/gen/app_localizations.dart';

/// Inline video message: the first frame as a thumbnail with a play
/// button; tapping loads the video and plays it inline with play/pause
/// and a progress bar. The controller is created lazily (a chat list
/// full of videos must not initialise a player per message) and
/// disposed with the widget, so scrolling away never leaks a player.
///
/// [videoUrl] is a remote presigned URL or a local file path
/// (optimistic message while uploading). A video that fails to load
/// shows an honest error tile instead of a spinner that never ends.
class VideoMessageBubble extends StatefulWidget {
  const VideoMessageBubble({
    required this.videoUrl,
    this.caption,
    super.key,
  });

  final String videoUrl;
  final String? caption;

  @override
  State<VideoMessageBubble> createState() => _VideoMessageBubbleState();
}

class _VideoMessageBubbleState extends State<VideoMessageBubble> {
  VideoPlayerController? _controller;
  bool _initialising = false;
  bool _failed = false;

  bool get _isLocal =>
      !widget.videoUrl.startsWith('http://') &&
      !widget.videoUrl.startsWith('https://');

  Future<void> _initialiseAndPlay() async {
    if (_initialising || _controller != null) return;
    setState(() {
      _initialising = true;
      _failed = false;
    });
    try {
      final VideoPlayerController controller = _isLocal
          ? VideoPlayerController.file(File(widget.videoUrl))
          : VideoPlayerController.networkUrl(Uri.parse(widget.videoUrl));
      await controller.initialize();
      if (!mounted) {
        await controller.dispose();
        return;
      }
      controller.addListener(() {
        if (mounted) setState(() {});
      });
      setState(() => _controller = controller);
      await controller.play();
    } catch (_) {
      if (mounted) {
        setState(() {
          _failed = true;
          _initialising = false;
        });
      }
      return;
    }
    if (mounted) setState(() => _initialising = false);
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final VideoPlayerController? controller = _controller;
    final Widget media;
    if (_failed) {
      media = SizedBox(
        width: 200,
        height: 120,
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              const Icon(Icons.videocam_off_outlined),
              const SizedBox(height: 4),
              Text(
                l10n.videoFailedToLoad,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
        ),
      );
    } else if (controller != null && controller.value.isInitialized) {
      final double aspect = controller.value.aspectRatio;
      media = Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          AspectRatio(
            aspectRatio: aspect,
            child: VideoPlayer(controller),
          ),
          const SizedBox(height: 4),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              IconButton(
                icon: Icon(
                  controller.value.isPlaying
                      ? Icons.pause
                      : Icons.play_arrow,
                ),
                onPressed: () {
                  if (controller.value.isPlaying) {
                    controller.pause();
                  } else {
                    controller.play();
                  }
                },
              ),
              Expanded(
                child: VideoProgressIndicator(
                  controller,
                  allowScrubbing: true,
                  colors: const VideoProgressColors(
                    playedColor: BlablaXColors.blue,
                    backgroundColor: Colors.white54,
                    bufferedColor: Colors.white38,
                  ),
                ),
              ),
            ],
          ),
        ],
      );
    } else {
      // Thumbnail state: no player yet — a dark tile with a play
      // button. The real first frame only exists once the player
      // initialises, so this never pretends to be a preview image.
      media = InkWell(
        onTap: _initialising ? null : _initialiseAndPlay,
        borderRadius: BorderRadius.circular(BlablaXRadius.md),
        child: Container(
          width: 200,
          height: 120,
          decoration: BoxDecoration(
            color: Colors.black87,
            borderRadius: BorderRadius.circular(BlablaXRadius.md),
          ),
          child: Center(
            child: _initialising
                ? const CircularProgressIndicator(color: Colors.white)
                : Column(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      const Icon(
                        Icons.play_circle_filled,
                        size: 44,
                        color: Colors.white,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        l10n.tapToPlayVideo,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
          ),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        ClipRRect(
          borderRadius: BorderRadius.circular(BlablaXRadius.md),
          child: media,
        ),
        if (widget.caption != null && widget.caption!.isNotEmpty) ...<Widget>[
          const SizedBox(height: 6),
          Text(widget.caption!),
        ],
      ],
    );
  }
}
