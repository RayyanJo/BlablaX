import 'package:flutter/material.dart';
import 'package:blablax/core/theme/design_tokens.dart';
import 'package:blablax/features/media/data/image_quality.dart';
import 'package:blablax/l10n/gen/app_localizations.dart';

/// What the user picked from an attach / photo sheet. The sheet itself
/// never touches the camera or gallery — it only reports the choice,
/// so the caller owns picking (and its errors) in one place.
enum AttachChoice { galleryPhoto, galleryVideo, cameraPhoto, cameraVideo }

enum PhotoChoice { gallery, camera }

/// Bottom sheet for the photo-quality choice (Round 1, "Original
/// quality"): shown after the user picks a PHOTO (gallery or camera),
/// before the upload starts. Two options:
///
/// * Original — the picked file's size ("Original — 4.2 MB"), full
///   resolution, no client-side compression.
/// * Compressed — the batch B default (max 1920 px, quality 85),
///   smaller and faster to send.
///
/// The option matching [defaultQuality] (the persisted
/// `blablax_image_quality` default, compressed when absent) is marked
/// "Default". Returns the chosen quality, or null when the sheet is
/// dismissed — dismissing cancels the send, it never sends silently
/// at a quality the user did not pick.
///
/// Video never gets this sheet: video is not compressed today, so
/// there is no choice to offer.
Future<ImageQuality?> showImageQualitySheet(
  BuildContext context, {
  required int fileSizeBytes,
  required ImageQuality defaultQuality,
}) {
  final AppLocalizations l10n = AppLocalizations.of(context);
  return showModalBottomSheet<ImageQuality>(
    context: context,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(
        top: Radius.circular(BlablaXRadius.card),
      ),
    ),
    builder: (BuildContext context) {
      return SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
              child: Text(
                l10n.imageQualityTitle,
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            _QualityOption(
              icon: Icons.hd_outlined,
              title: l10n.imageQualityOriginal(formatFileSize(fileSizeBytes)),
              subtitle: l10n.imageQualityOriginalHint,
              isDefault: defaultQuality == ImageQuality.original,
              defaultLabel: l10n.imageQualityDefault,
              onTap: () =>
                  Navigator.of(context).pop(ImageQuality.original),
            ),
            _QualityOption(
              icon: Icons.compress_outlined,
              title: l10n.imageQualityCompressed,
              subtitle: l10n.imageQualityCompressedHint,
              isDefault: defaultQuality == ImageQuality.compressed,
              defaultLabel: l10n.imageQualityDefault,
              onTap: () =>
                  Navigator.of(context).pop(ImageQuality.compressed),
            ),
            const SizedBox(height: 8),
          ],
        ),
      );
    },
  );
}

/// One quality option: icon, title, subtitle, and a "Default" chip
/// when this is the persisted default.
class _QualityOption extends StatelessWidget {
  const _QualityOption({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.isDefault,
    required this.defaultLabel,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool isDefault;
  final String defaultLabel;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: CircleAvatar(
        backgroundColor: BlablaXColors.blue.withOpacity(0.15),
        child: Icon(icon, color: BlablaXColors.blue),
      ),
      title: Row(
        children: <Widget>[
          Flexible(child: Text(title)),
          if (isDefault) ...<Widget>[
            const SizedBox(width: 8),
            Container(
              padding:
                  const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: BlablaXColors.blue.withOpacity(0.15),
                borderRadius: BorderRadius.circular(BlablaXRadius.sm),
              ),
              child: Text(
                defaultLabel,
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: BlablaXColors.blue,
                    ),
              ),
            ),
          ],
        ],
      ),
      subtitle: Text(subtitle),
      onTap: onTap,
    );
  }
}

/// Bottom sheet for the chat composer's "+" / paperclip: gallery photo,
/// gallery video, camera photo, camera video. Returns the choice, or
/// null when dismissed. The camera returns via this sheet — the
/// composer has no separate camera button by design (mockup-exact).
Future<AttachChoice?> showAttachSheet(BuildContext context) {
  final AppLocalizations l10n = AppLocalizations.of(context);
  return showModalBottomSheet<AttachChoice>(
    context: context,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(
        top: Radius.circular(BlablaXRadius.card),
      ),
    ),
    builder: (BuildContext context) {
      return SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            _SheetOption(
              icon: Icons.photo_outlined,
              label: l10n.attachPhoto,
              onTap: () =>
                  Navigator.of(context).pop(AttachChoice.galleryPhoto),
            ),
            _SheetOption(
              icon: Icons.video_library_outlined,
              label: l10n.attachVideo,
              onTap: () =>
                  Navigator.of(context).pop(AttachChoice.galleryVideo),
            ),
            _SheetOption(
              icon: Icons.photo_camera_outlined,
              label: l10n.takePhoto,
              onTap: () =>
                  Navigator.of(context).pop(AttachChoice.cameraPhoto),
            ),
            _SheetOption(
              icon: Icons.videocam_outlined,
              label: l10n.recordVideo,
              onTap: () =>
                  Navigator.of(context).pop(AttachChoice.cameraVideo),
            ),
            const SizedBox(height: 8),
          ],
        ),
      );
    },
  );
}

/// Bottom sheet for a profile / group picture: gallery or camera.
/// Returns the choice, or null when dismissed.
Future<PhotoChoice?> showPhotoSheet(BuildContext context) {
  final AppLocalizations l10n = AppLocalizations.of(context);
  return showModalBottomSheet<PhotoChoice>(
    context: context,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(
        top: Radius.circular(BlablaXRadius.card),
      ),
    ),
    builder: (BuildContext context) {
      return SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            _SheetOption(
              icon: Icons.photo_outlined,
              label: l10n.attachPhoto,
              onTap: () => Navigator.of(context).pop(PhotoChoice.gallery),
            ),
            _SheetOption(
              icon: Icons.photo_camera_outlined,
              label: l10n.takePhoto,
              onTap: () => Navigator.of(context).pop(PhotoChoice.camera),
            ),
            const SizedBox(height: 8),
          ],
        ),
      );
    },
  );
}

class _SheetOption extends StatelessWidget {
  const _SheetOption({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: CircleAvatar(
        backgroundColor: BlablaXColors.blue.withOpacity(0.15),
        child: Icon(icon, color: BlablaXColors.blue),
      ),
      title: Text(label),
      onTap: onTap,
    );
  }
}
