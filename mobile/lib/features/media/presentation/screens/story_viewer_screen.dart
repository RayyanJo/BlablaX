import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:video_player/video_player.dart';
import 'package:blablax/core/theme/design_tokens.dart';
import 'package:blablax/l10n/gen/app_localizations.dart';
import '../../data/stories_repository.dart';
import '../providers/media_providers.dart';

/// Full-screen story viewer: one story at a time, progress bars on
/// top, tap right to advance / left to go back, auto-advance after 5
/// seconds per photo (videos play through their own player and advance
/// when finished, or after 15 s at most). The 24h expiry is enforced
/// server-side — the feed never contains an expired story, and a story
/// that expires mid-view simply ends the viewer.
///
/// Own stories show a delete button. Deleting refreshes the feed and
/// closes the viewer when the last story of the last group is gone.
class StoryViewerScreen extends ConsumerStatefulWidget {
  const StoryViewerScreen({
    required this.groups,
    required this.startGroupIndex,
    this.currentUserId,
    super.key,
  });

  final List<StoryFeedGroup> groups;
  final int startGroupIndex;
  final String? currentUserId;

  static Future<void> open(
    BuildContext context, {
    required List<StoryFeedGroup> groups,
    required int startGroupIndex,
    String? currentUserId,
  }) {
    return Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (BuildContext context) => StoryViewerScreen(
          groups: groups,
          startGroupIndex: startGroupIndex,
          currentUserId: currentUserId,
        ),
      ),
    );
  }

  @override
  ConsumerState<StoryViewerScreen> createState() => _StoryViewerScreenState();
}

class _StoryViewerScreenState extends ConsumerState<StoryViewerScreen> {
  late int _groupIndex;
  late int _storyIndex;
  Timer? _timer;
  VideoPlayerController? _videoController;
  bool _deleting = false;

  List<StoryFeedGroup> get _groups => widget.groups;
  StoryFeedGroup get _group => _groups[_groupIndex];
  Story get _story => _group.stories[_storyIndex];
  bool get _isOwn =>
      widget.currentUserId != null && _group.userId == widget.currentUserId;

  @override
  void initState() {
    super.initState();
    _groupIndex = widget.startGroupIndex.clamp(0, widget.groups.length - 1);
    _storyIndex = 0;
    _startCurrent();
  }

  void _startCurrent() {
    _timer?.cancel();
    _videoController?.dispose();
    _videoController = null;
    final Story story = _story;
    if (story.isVideo) {
      final VideoPlayerController controller =
          VideoPlayerController.networkUrl(Uri.parse(story.mediaUrl));
      _videoController = controller;
      unawaited(controller.initialize().then((_) {
        if (!mounted) return;
        setState(() {});
        unawaited(controller.play());
        // Advance when the video ends (capped at 15 s so a long or
        // broken duration never parks the viewer on one story).
        final int ms = controller.value.duration.inMilliseconds;
        final int capped = ms <= 0 ? 15000 : (ms > 15000 ? 15000 : ms);
        _timer?.cancel();
        _timer = Timer(Duration(milliseconds: capped), _next);
      }).catchError((Object _) {
        if (mounted) _next();
      }));
      // Fallback timer in case initialisation hangs: the 15 s cap.
      // [_next] cancels the timer first, so whichever fires first
      // wins and the other never double-advances.
      _timer = Timer(const Duration(seconds: 15), _next);
    } else {
      _timer = Timer(const Duration(seconds: 5), _next);
    }
  }

  void _next() {
    _timer?.cancel();
    if (!mounted) return;
    if (_storyIndex + 1 < _group.stories.length) {
      setState(() => _storyIndex++);
      _startCurrent();
      return;
    }
    if (_groupIndex + 1 < _groups.length) {
      setState(() {
        _groupIndex++;
        _storyIndex = 0;
      });
      _startCurrent();
      return;
    }
    Navigator.of(context).pop();
  }

  void _previous() {
    _timer?.cancel();
    if (!mounted) return;
    if (_storyIndex > 0) {
      setState(() => _storyIndex--);
      _startCurrent();
      return;
    }
    if (_groupIndex > 0) {
      setState(() {
        _groupIndex--;
        _storyIndex = _group.stories.length - 1;
      });
      _startCurrent();
    }
  }

  Future<void> _deleteCurrent() async {
    if (_deleting) return;
    setState(() => _deleting = true);
    try {
      await ref.read(storiesFeedProvider.notifier).deleteStory(_story.id);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(AppLocalizations.of(context).storyDeleted),
        ),
      );
      Navigator.of(context).pop();
    } catch (e) {
      if (!mounted) return;
      setState(() => _deleting = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString())),
      );
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _videoController?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final Story story = _story;
    final VideoPlayerController? videoController = _videoController;
    final Widget media;
    if (story.isVideo) {
      if (videoController != null && videoController.value.isInitialized) {
        media = Center(
          child: AspectRatio(
            aspectRatio: videoController.value.aspectRatio,
            child: VideoPlayer(videoController),
          ),
        );
      } else {
        media = const Center(
          child: CircularProgressIndicator(color: Colors.white),
        );
      }
    } else {
      media = CachedNetworkImage(
        imageUrl: story.mediaUrl,
        fit: BoxFit.contain,
        placeholder: (BuildContext context, String url) =>
            const Center(child: CircularProgressIndicator(color: Colors.white)),
        errorWidget: (BuildContext context, String url, Object error) =>
            Center(child: Text(l10n.imageFailedToLoad)),
      );
    }
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapUp: (TapUpDetails details) {
            final double x = details.globalPosition.dx;
            final double width = MediaQuery.of(context).size.width;
            if (x > width * 0.7) {
              _next();
            } else if (x < width * 0.3) {
              _previous();
            }
          },
          child: Stack(
            children: <Widget>[
              Positioned.fill(child: media),
              // Progress bars.
              Positioned(
                top: 8,
                left: 8,
                right: 8,
                child: Row(
                  children: <Widget>[
                    for (int i = 0; i < _group.stories.length; i++)
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 2),
                          child: Container(
                            height: 3,
                            decoration: BoxDecoration(
                              color: i < _storyIndex
                                  ? Colors.white
                                  : i == _storyIndex
                                      ? Colors.white70
                                      : Colors.white38,
                              borderRadius: BorderRadius.circular(2),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              // Header: avatar + name + time left + close.
              Positioned(
                top: 20,
                left: 12,
                right: 12,
                child: Row(
                  children: <Widget>[
                    CircleAvatar(
                      radius: 18,
                      backgroundColor: BlablaXColors.blue.withOpacity(0.2),
                      backgroundImage: _group.avatarUrl != null &&
                              _group.avatarUrl!.isNotEmpty
                          ? CachedNetworkImageProvider(_group.avatarUrl!)
                          : null,
                      child: _group.avatarUrl == null ||
                              _group.avatarUrl!.isEmpty
                          ? Text(
                              _group.displayName.isEmpty
                                  ? '?'
                                  : _group.displayName[0].toUpperCase(),
                              style: const TextStyle(color: Colors.white),
                            )
                          : null,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          Text(
                            _group.displayName,
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Text(
                            _remainingLabel(story),
                            style: const TextStyle(
                              color: Colors.white70,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (_isOwn)
                      IconButton(
                        icon: _deleting
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Icon(Icons.delete_outline),
                        color: Colors.white,
                        tooltip: l10n.deleteStory,
                        onPressed: _deleting ? null : _deleteCurrent,
                      ),
                    IconButton(
                      icon: const Icon(Icons.close),
                      color: Colors.white,
                      tooltip: l10n.cancel,
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ],
                ),
              ),
              // Caption.
              if (story.caption != null && story.caption!.isNotEmpty)
                Positioned(
                  left: 16,
                  right: 16,
                  bottom: 24,
                  child: Text(
                    story.caption!,
                    style: const TextStyle(color: Colors.white, fontSize: 16),
                    textAlign: TextAlign.center,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  String _remainingLabel(Story story) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final Duration left = story.remaining;
    if (left.inHours >= 1) return l10n.storyHoursLeft(left.inHours);
    if (left.inMinutes >= 1) return l10n.storyMinutesLeft(left.inMinutes);
    return l10n.storyLessThanMinute;
  }
}
