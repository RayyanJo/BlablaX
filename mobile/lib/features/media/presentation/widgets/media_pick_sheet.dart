import 'package:flutter/material.dart';
import 'package:blablax/core/theme/design_tokens.dart';
import 'package:blablax/l10n/gen/app_localizations.dart';

/// What the user picked from an attach / photo sheet. The sheet itself
/// never touches the camera or gallery — it only reports the choice,
/// so the caller owns picking (and its errors) in one place.
enum AttachChoice { galleryPhoto, galleryVideo, cameraPhoto, cameraVideo }

enum PhotoChoice { gallery, camera }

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
