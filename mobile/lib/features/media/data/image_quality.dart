import 'package:shared_preferences/shared_preferences.dart';

/// Image send quality (Round 1, "Original quality").
///
/// Batch B compresses every picked photo client-side (max 1920 px,
/// quality 85) before upload. The user can now choose per send —
/// "Original quality" skips that compression entirely and uploads the
/// original file bytes — or set a persisted default in Settings.
///
/// The persisted default lives under [kImageQualityPrefsKey] with
/// values `'compressed'` | `'original'`; absent (or anything
/// unrecognised) means `'compressed'`. This file only READS the key —
/// the Settings UI that writes it is owned elsewhere.
///
/// Video is never compressed today ([MediaUploader.uploadFile] only
/// compresses `image/*`), so the quality choice applies to photos
/// only; there is no redundant choice for video.
enum ImageQuality { compressed, original }

/// SharedPreferences key for the persisted default image quality.
/// Written by the Settings screen, read by the attach flow.
const String kImageQualityPrefsKey = 'blablax_image_quality';

/// Parses a stored [kImageQualityPrefsKey] value. Anything that is
/// not exactly `'original'` — including null (key absent) and
/// unrecognised values — means compressed, the safe default.
ImageQuality imageQualityFromPrefsValue(String? value) =>
    value == 'original' ? ImageQuality.original : ImageQuality.compressed;

/// The user's persisted default image quality, or
/// [ImageQuality.compressed] when nothing is stored yet. A storage
/// failure also falls back to compressed — a prefs error must never
/// block sending a photo.
Future<ImageQuality> loadDefaultImageQuality() async {
  try {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    return imageQualityFromPrefsValue(prefs.getString(kImageQualityPrefsKey));
  } catch (_) {
    return ImageQuality.compressed;
  }
}

/// Human-readable file size for the quality sheet ("Original — 4.2
/// MB"), so the user knows what they are sending. One decimal for
/// MB/KB, whole bytes below 1 KB.
String formatFileSize(int bytes) {
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) {
    return '${(bytes / 1024).toStringAsFixed(1)} KB';
  }
  return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
}
