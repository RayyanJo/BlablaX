import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:zxing2/qrcode.dart';
import 'package:blablax/core/errors/app_exceptions.dart';
import 'package:blablax/core/theme/design_tokens.dart';
import 'package:blablax/features/contacts/data/added_contacts_store.dart';
import 'package:blablax/features/contacts/data/models/public_profile.dart';
import 'package:blablax/features/contacts/presentation/providers/contacts_provider.dart';
import 'package:blablax/l10n/gen/app_localizations.dart';
import '../qr_scan_handler.dart';
import '../widgets/scanned_user_sheet.dart';

/// Decodes a QR code from raw image bytes with a pure-Dart decoder
/// (zxing2 — a ZXing port, no native code, no camera, no network).
///
/// This is the gallery fallback (fix round 2, item 4): ML Kit's
/// `MobileScannerController.analyzeImage` is tried first, but on some
/// phones / photos it returns nothing for a perfectly readable code
/// (Ibrahim's phone test: the gallery option existed yet could not
/// read the QR from a picked image). A pure-Dart decode of the same
/// file bytes runs anywhere — including widget tests — so a readable
/// QR is never lost to a native quirk. Returns the decoded text, or
/// null when no QR code is in the image. Never throws: every failure
/// (not an image, no code, undecodable) is "no code", and the caller
/// shows the honest "no QR code in this image" notice.
Future<String?> decodeQrCodeFromBytes(Uint8List bytes) async {
  try {
    final ui.Codec codec = await ui.instantiateImageCodec(bytes);
    final ui.FrameInfo frame = await codec.getNextFrame();
    final ui.Image image = frame.image;
    final ByteData? data =
        await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    if (data == null) return null;
    final Uint8List rgba = data.buffer.asUint8List();
    final int count = image.width * image.height;
    final Int32List pixels = Int32List(count);
    for (int i = 0; i < count; i++) {
      // RGBLuminanceSource wants ARGB ints; the bytes are RGBA.
      pixels[i] = 0xff000000 |
          (rgba[i * 4] << 16) |
          (rgba[i * 4 + 1] << 8) |
          rgba[i * 4 + 2];
    }
    final LuminanceSource source =
        RGBLuminanceSource(image.width, image.height, pixels);
    // Black-on-white first (every BlablaX code), then the inverted
    // image — a photo of a dark-mode screen can carry a white-on-black
    // code, and the inversion costs one extra decode attempt.
    for (final LuminanceSource attempt in <LuminanceSource>[
      source,
      InvertedLuminanceSource(source),
    ]) {
      try {
        final Result result = QRCodeReader().decode(
          BinaryBitmap(HybridBinarizer(attempt)),
        );
        if (result.text.isNotEmpty) return result.text;
      } on ReaderException {
        // Not found in this orientation — try the next one.
        continue;
      }
    }
    return null;
  } catch (_) {
    return null;
  }
}

/// Full-screen QR scanner (mobile_scanner 6.x).
///
/// - A framed scan area (the scan window) + a hint + a cancel button.
/// - On a valid BlablaX code: resolves the user, records them as an
///   explicitly added contact, and shows their profile sheet; "Start
///   chat" creates (or returns) the DM and navigates to `/chat/:id`.
/// - On a non-BlablaX code or an unknown user id: shows an honest
///   inline message and keeps scanning — never a crash, never a fake
///   result. The same code is ignored while its message is showing, so
///   the sheet/message does not fire repeatedly.
/// - A denied camera permission (or any camera failure) shows an
///   honest message instead of a dead black screen.
///
/// Camera scanning itself can only be proven on a real phone; the
/// resolution logic ([QrScanHandler]) is unit-tested without a camera.
class QrScannerScreen extends ConsumerStatefulWidget {
  const QrScannerScreen({super.key});

  /// Pushes the scanner as a plain route (used from the Profile
  /// screen, the conversation picker and the Contacts screen, where
  /// no GoRouter route is needed — the scanner navigates to the chat
  /// itself on success).
  static Future<void> open(BuildContext context) {
    return Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (BuildContext context) => const QrScannerScreen(),
      ),
    );
  }

  @override
  ConsumerState<QrScannerScreen> createState() => _QrScannerScreenState();
}

class _QrScannerScreenState extends ConsumerState<QrScannerScreen> {
  final MobileScannerController _controller = MobileScannerController();
  bool _handling = false;
  String? _notice;
  bool _isNotBlablaX = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _onDetect(BarcodeCapture capture) async {
    if (_handling) return;
    _handling = true;
    try {
      await _resolveCapture(capture);
    } finally {
      // Pause briefly after a notice so the same code does not retrigger
      // every frame, then resume scanning. After a found profile the
      // sheet's dismissal also resumes via the same path.
      await _resetHandling();
    }
  }

  /// Resolves one captured code (live scan or a photo from the
  /// gallery — the same path, so a saved QR behaves exactly like a
  /// scanned one). Never throws: every failure is an honest inline
  /// notice and scanning continues.
  Future<void> _resolveCapture(BarcodeCapture capture) async {
    final String? raw = capture.barcodes.isEmpty
        ? null
        : capture.barcodes.first.rawValue;
    if (raw == null || raw.isEmpty) return;
    try {
      final QrScanResult result =
          await ref.read(qrScanHandlerProvider).resolve(raw);
      if (!mounted) return;
      switch (result) {
        case QrScanNotBlablaX():
          setState(() {
            _notice = AppLocalizations.of(context).qrNotBlablaX;
            _isNotBlablaX = true;
          });
        case QrScanUserNotFound():
          setState(() {
            _notice = AppLocalizations.of(context).qrUserNotFound;
            _isNotBlablaX = false;
          });
        case QrScanFound(:final PublicProfile profile):
          setState(() {
            _notice = null;
            _isNotBlablaX = false;
          });
          await _showProfile(profile);
      }
    } on AppException catch (e) {
      if (!mounted) return;
      setState(() {
        _notice = e.message;
        _isNotBlablaX = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _notice = AppLocalizations.of(context).qrScanFailed;
        _isNotBlablaX = false;
      });
    }
  }

  /// Pause, then clear the notice and resume handling. Shared by the
  /// live scan and the gallery pick so both behave the same.
  Future<void> _resetHandling() async {
    await Future<void>.delayed(const Duration(seconds: 2));
    if (mounted) {
      setState(() {
        _handling = false;
        _notice = null;
        _isNotBlablaX = false;
      });
    } else {
      _handling = false;
    }
  }

  /// Pick a saved QR image from the gallery and decode it (fix round
  /// 2026-12-09, item 14 — Ibrahim: the scanner only worked live
  /// from a second device's screen). The decoded code is resolved
  /// exactly like a live scan; a photo with no code shows an honest
  /// inline notice and the camera keeps scanning.
  Future<void> _pickFromGallery() async {
    if (_handling) return;
    final AppLocalizations l10n = AppLocalizations.of(context);
    final XFile? file;
    try {
      file = await ImagePicker().pickImage(source: ImageSource.gallery);
    } catch (_) {
      // A denied photo permission (or no gallery) is an honest
      // inline message, not a crash — and the camera keeps scanning.
      if (!mounted) return;
      _handling = true;
      setState(() {
        _notice = l10n.qrScanFailed;
        _isNotBlablaX = false;
      });
      await _resetHandling();
      return;
    }
    if (file == null) return; // The user cancelled the picker.
    _handling = true;
    try {
      // First try: the native ML Kit decode (fast, hardware-backed).
      final BarcodeCapture? capture =
          await _controller.analyzeImage(file.path);
      if (!mounted) return;
      if (capture != null && capture.barcodes.isNotEmpty) {
        await _resolveCapture(capture);
        return;
      }
      // Fallback (fix round 2, item 4): ML Kit found nothing in the
      // photo, but the code may still be perfectly readable — decode
      // the same file with the pure-Dart decoder instead of giving up.
      // Only when BOTH engines find nothing is the photo honestly
      // reported as having no QR code. Sync read on purpose: the
      // picked photo is small, and an async dart:io read is also the
      // call that widget tests can never complete.
      final String? fallbackText = await decodeQrCodeFromBytes(
        File(file.path).readAsBytesSync(),
      );
      if (!mounted) return;
      if (fallbackText != null && fallbackText.isNotEmpty) {
        await _resolveCapture(
          BarcodeCapture(
            barcodes: <Barcode>[Barcode(rawValue: fallbackText)],
          ),
        );
        return;
      }
      setState(() {
        _notice = l10n.qrNoCodeInImage;
        _isNotBlablaX = false;
      });
      return;
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _notice = l10n.qrScanFailed;
        _isNotBlablaX = false;
      });
    } finally {
      await _resetHandling();
    }
  }

  Future<void> _showProfile(PublicProfile profile) async {
    // Remember the contact even before a chat is started: the user
    // explicitly added this person by scanning them.
    try {
      final AddedContactsStore store =
          await ref.read(addedContactsStoreProvider.future);
      await store.add(profile.id);
      ref.invalidate(contactsProvider);
    } catch (_) {
      // Local persistence failing must not block the chat.
    }
    if (!mounted) return;
    final String? conversationId = await ScannedUserSheet.show(
      context,
      profile: profile,
      onStartChat: () async {
        final String id = (await ref
                .read(contactsRepositoryProvider)
                .createDm(profile.id))
            .id;
        return id;
      },
    );
    if (conversationId != null && mounted) {
      context.push('/chat/$conversationId');
    }
  }

  Widget _cameraError(
    BuildContext context,
    MobileScannerException error,
    Widget? child,
  ) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final bool denied =
        error.errorCode == MobileScannerErrorCode.permissionDenied;
    return ColoredBox(
      color: Theme.of(context).colorScheme.surface,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(BlablaXSpace.screenPadding),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              const Icon(Icons.no_photography_outlined, size: 48),
              const SizedBox(height: BlablaXSpace.md),
              Text(
                denied ? l10n.qrCameraDenied : l10n.qrCameraError,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: BlablaXSpace.xxl),
              FilledButton(
                onPressed: () => Navigator.of(context).pop(),
                child: Text(l10n.cancel),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.scanQrCode),
        leading: IconButton(
          key: const Key('qrScannerCancelButton'),
          icon: const Icon(Icons.close),
          tooltip: l10n.cancel,
          onPressed: () => Navigator.of(context).pop(),
        ),
      ),
      // SizedBox.expand: the camera layer fills the body even before
      // the camera texture exists (startup / permission states) —
      // without it the Stack sized to the texture (0 px in tests,
      // and briefly 0 on a slow camera start) and the gallery
      // button below slid off-screen.
      body: SizedBox.expand(
        child: Stack(
          children: <Widget>[
            LayoutBuilder(
              builder: (BuildContext context, BoxConstraints constraints) {
                final Size layoutSize = constraints.biggest;
                final double side = layoutSize.width * 0.7;
                final Rect scanWindow = Rect.fromCenter(
                  center: layoutSize.center(Offset.zero),
                  width: side,
                  height: side,
                );
                return MobileScanner(
                  controller: _controller,
                  onDetect: _onDetect,
                  scanWindow: scanWindow,
                  errorBuilder: _cameraError,
                  overlayBuilder:
                      (BuildContext context, BoxConstraints constraints) {
                    return _ScanFrame(scanWindow: scanWindow);
                  },
                );
              },
            ),
            Positioned(
              left: BlablaXSpace.screenPadding,
              right: BlablaXSpace.screenPadding,
              bottom: BlablaXSpace.xxxl,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  if (_notice != null)
                    Container(
                      key: const Key('qrScannerNotice'),
                      padding: const EdgeInsets.symmetric(
                        horizontal: BlablaXSpace.md,
                        vertical: BlablaXSpace.sm,
                      ),
                      decoration: BoxDecoration(
                        color: _isNotBlablaX
                            ? Theme.of(context).colorScheme.errorContainer
                            : Theme.of(context)
                                .colorScheme
                                .surfaceContainerHigh,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        _notice!,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: _isNotBlablaX
                              ? Theme.of(context).colorScheme.onErrorContainer
                              : Theme.of(context).colorScheme.onSurface,
                        ),
                      ),
                    ),
                  if (_notice != null) const SizedBox(height: BlablaXSpace.md),
                  // Gallery pick (fix round 2026-12-09, item 14): decode
                  // a saved QR photo instead of scanning live. A filled
                  // button so it stays legible over the camera preview.
                  FilledButton.icon(
                    key: const Key('qrGalleryButton'),
                    onPressed: _pickFromGallery,
                    icon: const Icon(Icons.photo_library_outlined),
                    label: Text(l10n.qrPickFromGallery),
                  ),
                  const SizedBox(height: BlablaXSpace.md),
                  Text(
                    l10n.qrScanHint,
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.white),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Framed scan area: a blue rounded outline over a dimmed surround,
/// built from four plain panels around the scan window (no blend
/// modes, so it renders the same on every device).
class _ScanFrame extends StatelessWidget {
  const _ScanFrame({required this.scanWindow});

  final Rect scanWindow;

  @override
  Widget build(BuildContext context) {
    const Color dim = Colors.black54;
    return Stack(
      children: <Widget>[
        Positioned(
          left: 0,
          right: 0,
          top: 0,
          height: scanWindow.top,
          child: const ColoredBox(color: dim),
        ),
        Positioned(
          left: 0,
          right: 0,
          top: scanWindow.bottom,
          bottom: 0,
          child: const ColoredBox(color: dim),
        ),
        Positioned(
          left: 0,
          top: scanWindow.top,
          width: scanWindow.left,
          height: scanWindow.height,
          child: const ColoredBox(color: dim),
        ),
        Positioned(
          left: scanWindow.right,
          top: scanWindow.top,
          right: 0,
          height: scanWindow.height,
          child: const ColoredBox(color: dim),
        ),
        Positioned.fromRect(
          rect: scanWindow,
          child: Container(
            decoration: BoxDecoration(
              border: Border.all(color: BlablaXColors.blue, width: 2),
              borderRadius: BorderRadius.circular(16),
            ),
          ),
        ),
      ],
    );
  }
}
