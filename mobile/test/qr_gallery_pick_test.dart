import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:blablax/features/qr/presentation/screens/qr_scanner_screen.dart';
import 'package:blablax/l10n/gen/app_localizations.dart';

// Fix round 2026-12-09, item 14: the QR scanner only scanned live
// from a second device's screen. It now also offers a gallery pick
// (choose a saved QR image and decode it). The decode itself runs
// on a real phone (mobile_scanner); these tests pin the UI entry
// point and the cancel path, which are testable without a camera.

void main() {
  group('QR scanner gallery pick (fix round 2026-12-09, item 14)', () {
    Future<void> pumpScanner(WidgetTester tester) async {
      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            locale: Locale('en'),
            home: QrScannerScreen(),
          ),
        ),
      );
      await tester.pump();
    }

    testWidgets('a gallery button is offered under the scan hint',
        (WidgetTester tester) async {
      await pumpScanner(tester);

      final Finder button = find.byKey(const Key('qrGalleryButton'));
      expect(button, findsOneWidget);
      expect(find.text('Choose from gallery'), findsOneWidget);
      // The live camera hint is still there too — gallery is an
      // addition, not a replacement for live scanning.
      expect(find.text('Point your camera at a BlablaX QR code'),
          findsOneWidget);
    });

    testWidgets('cancelling the picker leaves the scanner untouched',
        (WidgetTester tester) async {
      // The gallery picker returns null on cancel (no photo chosen).
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/image_picker'),
        (MethodCall call) async => null,
      );
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/image_picker'),
          null,
        );
      });

      await pumpScanner(tester);

      await tester.tap(find.byKey(const Key('qrGalleryButton')));
      await tester.pump();

      // No notice, no crash, still scanning: the cancel is silent.
      expect(find.byKey(const Key('qrScannerNotice')), findsNothing);
      expect(find.byKey(const Key('qrGalleryButton')), findsOneWidget);
    });
  });
}
