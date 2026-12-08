import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:blablax/features/media/data/image_quality.dart';
import 'package:blablax/features/media/presentation/widgets/media_pick_sheet.dart';
import 'package:blablax/l10n/gen/app_localizations.dart';

void main() {
  group('imageQualityFromPrefsValue', () {
    test('absent key means compressed (the default)', () {
      expect(imageQualityFromPrefsValue(null), ImageQuality.compressed);
    });

    test("'original' means original", () {
      expect(imageQualityFromPrefsValue('original'), ImageQuality.original);
    });

    test("'compressed' means compressed", () {
      expect(imageQualityFromPrefsValue('compressed'),
          ImageQuality.compressed);
    });

    test('unrecognised values fall back to compressed', () {
      expect(imageQualityFromPrefsValue('ORIGINAL'), ImageQuality.compressed);
      expect(imageQualityFromPrefsValue(''), ImageQuality.compressed);
      expect(imageQualityFromPrefsValue('banana'), ImageQuality.compressed);
    });
  });

  group('loadDefaultImageQuality (persisted default)', () {
    test('absent key reads as compressed', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      expect(await loadDefaultImageQuality(), ImageQuality.compressed);
    });

    test("stored 'original' is respected", () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        kImageQualityPrefsKey: 'original',
      });
      expect(await loadDefaultImageQuality(), ImageQuality.original);
    });

    test("stored 'compressed' is respected", () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        kImageQualityPrefsKey: 'compressed',
      });
      expect(await loadDefaultImageQuality(), ImageQuality.compressed);
    });
  });

  group('formatFileSize', () {
    test('bytes, KB and MB', () {
      expect(formatFileSize(0), '0 B');
      expect(formatFileSize(900), '900 B');
      expect(formatFileSize(1024), '1.0 KB');
      expect(formatFileSize(1536), '1.5 KB');
      expect(formatFileSize(4404019), '4.2 MB');
      expect(formatFileSize(104857600), '100.0 MB');
    });
  });

  group('showImageQualitySheet', () {
    /// Pumps a button that opens the sheet, taps it, and returns the
    /// completer the sheet's result completes — fully awaited, so the
    /// sheet is open (and the test can assert on it) when this returns.
    Future<Completer<ImageQuality?>> pumpSheet(
      WidgetTester tester, {
      required int fileSizeBytes,
      required ImageQuality defaultQuality,
    }) async {
      final Completer<ImageQuality?> completed = Completer<ImageQuality?>();
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('en'),
          home: Scaffold(
            body: Builder(
              builder: (BuildContext context) {
                return ElevatedButton(
                  onPressed: () async {
                    final ImageQuality? choice =
                        await showImageQualitySheet(
                      context,
                      fileSizeBytes: fileSizeBytes,
                      defaultQuality: defaultQuality,
                    );
                    completed.complete(choice);
                  },
                  child: const Text('pick'),
                );
              },
            ),
          ),
        ),
      );
      await tester.tap(find.text('pick'));
      await tester.pumpAndSettle();
      return completed;
    }

    testWidgets('shows the original size and returns original on tap',
        (WidgetTester tester) async {
      final Completer<ImageQuality?> pending = await pumpSheet(
        tester,
        fileSizeBytes: 4404019,
        defaultQuality: ImageQuality.compressed,
      );

      expect(find.text('Photo quality'), findsOneWidget);
      expect(find.text('Original — 4.2 MB'), findsOneWidget);
      expect(find.text('Compressed'), findsOneWidget);
      // The persisted default (compressed) is marked Default.
      expect(find.text('Default'), findsOneWidget);

      await tester.tap(find.text('Original — 4.2 MB'));
      await tester.pumpAndSettle();

      expect(await pending.future, ImageQuality.original);
    });

    testWidgets('returns compressed on tap and marks original as default '
        'when the persisted default is original',
        (WidgetTester tester) async {
      final Completer<ImageQuality?> pending = await pumpSheet(
        tester,
        fileSizeBytes: 2048,
        defaultQuality: ImageQuality.original,
      );

      expect(find.text('Original — 2.0 KB'), findsOneWidget);
      // The Default chip sits next to the Original option.
      final Finder originalRow = find.ancestor(
        of: find.text('Original — 2.0 KB'),
        matching: find.byType(ListTile),
      );
      expect(
        find.descendant(of: originalRow, matching: find.text('Default')),
        findsOneWidget,
      );

      await tester.tap(find.text('Compressed'));
      await tester.pumpAndSettle();

      expect(await pending.future, ImageQuality.compressed);
    });

    testWidgets('dismissing the sheet returns null (send is cancelled)',
        (WidgetTester tester) async {
      final Completer<ImageQuality?> pending = await pumpSheet(
        tester,
        fileSizeBytes: 1024,
        defaultQuality: ImageQuality.compressed,
      );

      // Tap the barrier above the sheet.
      await tester.tapAt(const Offset(200, 100));
      await tester.pumpAndSettle();

      expect(await pending.future, isNull);
    });
  });
}
