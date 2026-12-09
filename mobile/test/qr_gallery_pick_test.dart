import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:blablax/features/chat/data/models/message.dart';
import 'package:blablax/features/contacts/data/models/public_profile.dart';
import 'package:blablax/features/contacts/data/repositories/contacts_repository.dart';
import 'package:blablax/features/contacts/presentation/providers/contacts_provider.dart';
import 'package:blablax/features/qr/presentation/qr_scan_handler.dart';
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

  group('QR gallery decode (fix round 2, item 4)', () {
    setUp(() {
      SharedPreferences.setMockInitialValues(<String, Object>{});
    });

    /// The real QR image committed with this test: a genuine QR code
    /// (generated with the `qr` encoder) for
    /// `blablax://v1/user/11111111-2222-3333-4444-555555555555`.
    File testQrFile() {
      final File file = File('test/test_qr_blablax.png');
      expect(file.existsSync(), isTrue, reason: 'test QR asset missing');
      return file;
    }

    test('decodeQrCodeFromBytes reads the real test QR image', () async {
      final String? text =
          await decodeQrCodeFromBytes(testQrFile().readAsBytesSync());
      expect(
        text,
        'blablax://v1/user/11111111-2222-3333-4444-555555555555',
      );
    });

    test('decodeQrCodeFromBytes finds nothing in a blank image', () async {
      final ui.PictureRecorder recorder = ui.PictureRecorder();
      final Canvas canvas = Canvas(recorder);
      canvas.drawRect(
        const Rect.fromLTWH(0, 0, 200, 200),
        Paint()..color = const Color(0xFFFFFFFF),
      );
      final ui.Image image =
          await recorder.endRecording().toImage(200, 200);
      final ByteData? bytes =
          await image.toByteData(format: ui.ImageByteFormat.png);
      expect(
        await decodeQrCodeFromBytes(bytes!.buffer.asUint8List()),
        isNull,
      );
    });

    Future<void> pumpScannerWithHandler(
      WidgetTester tester,
      QrScanHandler handler,
    ) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: <Override>[
            qrScanHandlerProvider.overrideWithValue(handler),
          ],
          child: const MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            locale: Locale('en'),
            home: QrScannerScreen(),
          ),
        ),
      );
      await tester.pump();
    }

    /// Mocks the image picker to return [pickedPath], and the
    /// mobile_scanner channel so `analyzeImage` answers with
    /// [analyzeImageResult] (null = ML Kit found nothing). Returns the
    /// list of file paths `analyzeImage` was actually called with.
    List<String> mockPickers(
      String pickedPath,
      Map<Object?, Object?>? analyzeImageResult,
    ) {
      final List<String> analyzedPaths = <String>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/image_picker'),
        (MethodCall call) async {
          if (call.method == 'pickImage') return pickedPath;
          return null;
        },
      );
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
        const MethodChannel('dev.steenbakker.mobile_scanner/scanner/method'),
        (MethodCall call) async {
          if (call.method == 'analyzeImage') {
            analyzedPaths.add(call.arguments['filePath'] as String);
            return analyzeImageResult;
          }
          // Any other scanner call (e.g. camera start) answers null,
          // exactly like the unmocked channel: the permission check
          // then reads "denied" and the camera error UI shows.
          // (Throwing MissingPluginException here would escape the
          // widget's start() error handling and fail the test.)
          return null;
        },
      );
      // The live-scan event stream never emits in tests: without a
      // mock stream handler the widget's subscription throws
      // MissingPluginException on the event channel and fails the
      // test (an uncaught async error, unrelated to the gallery pick).
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockStreamHandler(
        const EventChannel('dev.steenbakker.mobile_scanner/scanner/event'),
        const MockStreamHandler.inline(onListen: _noBarcodeEvents),
      );
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/image_picker'),
          null,
        );
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(
          const MethodChannel(
              'dev.steenbakker.mobile_scanner/scanner/method'),
          null,
        );
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockStreamHandler(
          const EventChannel(
              'dev.steenbakker.mobile_scanner/scanner/event'),
          null,
        );
      });
      return analyzedPaths;
    }

    /// Bounded pumps (no pumpAndSettle: the scanner's reset timer and
    /// the bottom-sheet animation must not spin the test forever).
    Future<void> pumpFrames(WidgetTester tester) async {
      for (int i = 0; i < 8; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    testWidgets(
        'a picked QR photo is decoded and resolved even when ML Kit finds nothing',
        (WidgetTester tester) async {
      final QrScanHandler handler = QrScanHandler(_FakeContactsRepository());
      final List<String> analyzed = mockPickers(
        testQrFile().absolute.path,
        null, // ML Kit finds nothing in the photo.
      );

      await pumpScannerWithHandler(tester, handler);

      await tester.tap(find.byKey(const Key('qrGalleryButton')));
      // The pure-Dart fallback decodes via the engine image codec —
      // a REAL async operation that plain pumps never complete in
      // widget tests (same sandbox quirk as async dart:io): give it
      // real time in the real async zone, then render the result.
      await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(seconds: 2));
      });
      await tester.pump();

      // The picked file really reached the native decoder…
      expect(analyzed, <String>[testQrFile().absolute.path]);
      // …and the pure-Dart fallback decoded the REAL QR image, so the
      // found user's profile sheet opens exactly like a live scan.
      expect(find.text('Test User'), findsOneWidget);
      expect(find.byKey(const Key('qrScannerNotice')), findsNothing);
    });

    testWidgets('the ML Kit path still works when it does find the code',
        (WidgetTester tester) async {
      final QrScanHandler handler = QrScanHandler(_FakeContactsRepository());
      mockPickers(
        testQrFile().absolute.path,
        <Object?, Object?>{
          'name': 'barcode',
          'data': <Object?>[
            <Object?, Object?>{
              'rawValue':
                  'blablax://v1/user/11111111-2222-3333-4444-555555555555',
              'format': 8,
            },
          ],
        },
      );

      await pumpScannerWithHandler(tester, handler);

      await tester.tap(find.byKey(const Key('qrGalleryButton')));
      await pumpFrames(tester);

      expect(find.text('Test User'), findsOneWidget);
    });

    testWidgets('a photo with no QR code reports it honestly',
        (WidgetTester tester) async {
      // A 1x1 white PNG in a temp file (sync APIs only): a real image
      // with no QR code in it. (Generating a blank image with dart:ui
      // PictureRecorder in this test leaves the next tester.pump()
      // hanging in this sandbox — the embedded bytes avoid that.)
      const String blankPngBase64 =
          'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==';
      final Directory temp =
          Directory.systemTemp.createTempSync('blablax-qr-test-');
      addTearDown(() {
        if (temp.existsSync()) temp.deleteSync(recursive: true);
      });
      final File blank = File('${temp.path}/blank.png')
        ..writeAsBytesSync(base64Decode(blankPngBase64));

      final QrScanHandler handler = QrScanHandler(_FakeContactsRepository());
      mockPickers(blank.absolute.path, null);

      await pumpScannerWithHandler(tester, handler);

      await tester.tap(find.byKey(const Key('qrGalleryButton')));
      // The blank photo still runs through the pure-Dart decoder
      // (engine codec — needs real async time, see above), then the
      // honest notice renders. Assert BEFORE the 2 s reset clears it:
      // a bare pump renders without advancing the fake clock.
      await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(seconds: 2));
      });
      await tester.pump();
      expect(find.byKey(const Key('qrScannerNotice')), findsOneWidget);
      expect(
        find.text('No QR code found in that image. Try another photo.'),
        findsOneWidget,
      );
      // Let the screen's 2 s reset timer finish so no timer is still
      // pending when the test ends (flutter_test fails the test for a
      // pending timer after the tree is disposed).
      await tester.pump(const Duration(seconds: 3));
    });
  });
}

/// The live-scan event stream never emits in tests (see mockPickers).
void _noBarcodeEvents(
  Object? arguments,
  MockStreamHandlerEventSink events,
) {}

/// Resolves the test QR uuid to a profile; anything else is "not found".
class _FakeContactsRepository implements ContactsRepository {
  @override
  Future<PublicProfile> getPublicProfile(String userId) async {
    if (userId == '11111111-2222-3333-4444-555555555555') {
      return const PublicProfile(
        id: '11111111-2222-3333-4444-555555555555',
        displayName: 'Test User',
      );
    }
    throw const ContactNotFoundException('No such user.');
  }

  @override
  Future<Conversation> createDm(String userId) =>
      throw UnimplementedError();
}
