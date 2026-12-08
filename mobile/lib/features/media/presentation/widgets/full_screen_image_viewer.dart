import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:blablax/core/theme/design_tokens.dart';
import 'package:blablax/l10n/gen/app_localizations.dart';

/// Full-screen image viewer: pinch-to-zoom via [InteractiveViewer],
/// a close button, and the optional caption. Opened by tapping an
/// image message. [imageUrl] is a remote URL or a local file path
/// (an optimistic message still uploading).
class FullScreenImageViewer extends StatelessWidget {
  const FullScreenImageViewer({
    required this.imageUrl,
    this.caption,
    super.key,
  });

  final String imageUrl;
  final String? caption;

  static Future<void> open(
    BuildContext context, {
    required String imageUrl,
    String? caption,
  }) {
    return Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (BuildContext context) => FullScreenImageViewer(
          imageUrl: imageUrl,
          caption: caption,
        ),
      ),
    );
  }

  bool get _isLocal =>
      !imageUrl.startsWith('http://') && !imageUrl.startsWith('https://');

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    // Downsample to the screen width (capped): an original-quality
    // phone photo (e.g. 4032x3024) decoded at full resolution exhausts
    // texture/memory headroom and blacks out the whole Flutter surface
    // on the phone — photo shows briefly, then black, Back dead.
    // 1440px is the most this viewer can ever display (screen width x
    // device pixel ratio). memCacheWidth caps the decoded image in
    // memory; maxWidthDiskCache caps what is stored on disk.
    final int maxWidth = (MediaQuery.of(context).size.width *
            MediaQuery.of(context).devicePixelRatio)
        .round()
        .clamp(1, 1440);
    final Widget image = _isLocal
        ? Image.file(
            File(imageUrl),
            fit: BoxFit.contain,
            errorBuilder: (BuildContext context, Object error,
                StackTrace? stackTrace) {
              return Center(child: Text(l10n.imageFailedToLoad));
            },
          )
        : CachedNetworkImage(
            imageUrl: imageUrl,
            fit: BoxFit.contain,
            memCacheWidth: maxWidth,
            maxWidthDiskCache: maxWidth,
            placeholder: (BuildContext context, String url) =>
                const Center(child: CircularProgressIndicator()),
            errorWidget: (BuildContext context, String url, Object error) =>
                Center(child: Text(l10n.imageFailedToLoad)),
          );
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        iconTheme: const IconThemeData(color: Colors.white),
        title: Text(
          l10n.viewPhoto,
          style: const TextStyle(color: Colors.white),
        ),
      ),
      body: Column(
        children: <Widget>[
          Expanded(
            child: InteractiveViewer(
              minScale: 0.5,
              maxScale: 4,
              child: Center(child: image),
            ),
          ),
          if (caption != null && caption!.isNotEmpty)
            Padding(
              padding: const EdgeInsets.all(BlablaXSpace.md),
              child: Text(
                caption!,
                style: const TextStyle(color: Colors.white),
                textAlign: TextAlign.center,
              ),
            ),
        ],
      ),
    );
  }
}
