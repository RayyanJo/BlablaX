import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';
import 'package:blablax/core/qr/qr_payload.dart';
import 'package:blablax/core/theme/design_tokens.dart';
import 'package:blablax/l10n/gen/app_localizations.dart';
import 'package:blablax/shared/widgets/premium_widgets.dart';

/// "My QR code" card for the Profile tab.
///
/// Renders the signed-in user's `blablax://v1/user/<uuid>` payload as
/// a blue-on-white QR code (modules [BlablaXColors.blueDeep] #2563EB)
/// with the blue dolphin logo embedded in the centre, plus the display
/// name underneath. The Share button shares the QR as a PNG image via
/// the system share sheet (captured from the rendered widget, so the
/// shared image is exactly what the user sees, dolphin included).
/// There is deliberately no save-to-gallery button — that would need
/// new storage permissions.
class MyQrCard extends StatefulWidget {
  const MyQrCard({required this.userId, required this.displayName, super.key});

  final String userId;
  final String displayName;

  @override
  State<MyQrCard> createState() => _MyQrCardState();
}

class _MyQrCardState extends State<MyQrCard> {
  final GlobalKey _qrBoundaryKey = GlobalKey();
  bool _sharing = false;

  Future<void> _shareQr() async {
    if (_sharing) return;
    setState(() => _sharing = true);
    try {
      final RenderRepaintBoundary? boundary = _qrBoundaryKey.currentContext
          ?.findRenderObject() as RenderRepaintBoundary?;
      if (boundary == null) return;
      final ui.Image image = await boundary.toImage(pixelRatio: 3);
      final ByteData? bytes =
          await image.toByteData(format: ui.ImageByteFormat.png);
      final Uint8List? png = bytes?.buffer.asUint8List();
      if (png == null || !mounted) return;
      final AppLocalizations l10n = AppLocalizations.of(context);
      await Share.shareXFiles(
        <XFile>[
          XFile.fromData(
            png,
            name: l10n.qrShareFileName,
            mimeType: 'image/png',
          ),
        ],
        text: l10n.inviteText(QrPayload.encode(widget.userId)),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AppLocalizations.of(context).error)),
      );
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              const Icon(Icons.qr_code_2, color: BlablaXColors.blue),
              const SizedBox(width: BlablaXSpace.sm),
              Expanded(
                child: Text(
                  l10n.myQrCode,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                ),
              ),
            ],
          ),
          const SizedBox(height: BlablaXSpace.md),
          Center(
            child: RepaintBoundary(
              key: _qrBoundaryKey,
              child: Container(
                color: Colors.white,
                padding: const EdgeInsets.all(BlablaXSpace.md),
                child: QrImageView(
                  key: const Key('myQrCodeImage'),
                  data: QrPayload.encode(widget.userId),
                  version: QrVersions.auto,
                  size: 220,
                  backgroundColor: Colors.white,
                  eyeStyle: const QrEyeStyle(
                    eyeShape: QrEyeShape.square,
                    color: BlablaXColors.blueDeep,
                  ),
                  dataModuleStyle: const QrDataModuleStyle(
                    dataModuleShape: QrDataModuleShape.square,
                    color: BlablaXColors.blueDeep,
                  ),
                  embeddedImage: const AssetImage(
                    // Rebrand 2026-12-09: the new B logo (blue B on
                    // the white QR card).
                    'assets/images/blablax-logo-b-dolphin.png',
                  ),
                  embeddedImageStyle: const QrEmbeddedImageStyle(
                    size: Size(48, 48),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: BlablaXSpace.sm),
          Text(
            widget.displayName,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
          ),
          const SizedBox(height: BlablaXSpace.md),
          OutlinedButton.icon(
            key: const Key('shareQrButton'),
            onPressed: _sharing ? null : _shareQr,
            icon: const Icon(Icons.share),
            label: Text(l10n.shareQrCode),
          ),
        ],
      ),
    );
  }
}
